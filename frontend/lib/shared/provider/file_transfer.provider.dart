import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/session/page/sftp_session.page.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/modules/session/worker/file_copy.dart';
import 'package:cliq/modules/session/worker/file_system_backend.dart';
import 'package:cliq/modules/session/worker/local_fs_handle.dart';
import 'package:cliq/modules/session/worker/sftp_worker.dart';
import 'package:cliq/shared/model/file_transfer.state.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:logging/logging.dart';

final fileTransferProvider = NotifierProvider(FileTransferNotifier.new);

class FileTransferNotifier extends Notifier<FileTransferState> {
  static final Logger _log = Logger('FileTransferNotifier');

  /// Servers refuse too many connections at once
  static const _maxRunning = 4;
  var _running = 0;
  final _waiting = <Completer<void>>[];

  @override
  FileTransferState build() => .initial();

  /// Whether [a] and [b] are the same user on the same server, so files can be renamed between them
  static bool isSameServer(SshSession a, SshSession b) =>
      a.connection != null &&
      b.connection != null &&
      a.connection!.addressAndPort == b.connection!.addressAndPort &&
      a.connection!.effectiveUsername == b.connection!.effectiveUsername;

  /// Transfers a file or folder between remote and local, remote and remote or local and local.
  /// A [SessionType.localFiles] session is read and written directly, like [localPath].
  /// With [move] the source is removed afterwards, or renamed if both are on the same server.
  ///
  /// Returns a stream of [FileProgressData] to track the progress of the transfer.
  Stream<FileProgressData> transferSftp(
    String id, {
    SshSession? source,
    SshSession? destination,
    String? sourcePath,
    String? destinationPath,
    String? localPath,
    bool move = false,
  }) {
    assert(source != null || localPath != null);
    assert(destination != null || localPath != null);

    _log.fine(
      'Starting SFTP transfer for item $id: '
      'sourcePath=$sourcePath, '
      'destinationPath=$destinationPath, '
      'localPath=$localPath',
    );

    final tracker = _TransferTracker();
    late final StreamController<FileProgressData> controller;

    bool isRemote(SshSession? session) =>
        session != null && session.type != .localFiles;

    // the paths of local sessions are in their own format, see [LocalFsHandle]
    String localOf(SshSession? session, String? path) =>
        session == null ? localPath! : LocalFsHandle.toOsPath(path!);

    void report((int, int) progress) {
      final (done, total) = progress;
      if (total == 0) return;
      final (speed, shouldEmit) = tracker.record(done);
      if (!shouldEmit) return;
      controller.add(
        FileProgressData(
          currentBytes: done,
          // file can grow while copying
          totalBytes: max(total, done),
          bytesPerSecond: speed,
        ),
      );
    }

    Stream<(int, int)> copyLocal(String from, String to) {
      final progress = StreamController<(int, int)>();
      var cancelled = false;
      // wait until a cut off file is removed
      late final Future<void> copying;
      progress.onCancel = () {
        cancelled = true;
        return copying.catchError((Object _) {});
      };
      copying = copyLocalFiles(
        from,
        to,
        onProgress: (done, total) => progress.add((done, total)),
        isCancelled: () => cancelled,
      );
      // not part of [copying], close() waits for onCancel
      unawaited(
        copying.then(
          (_) => progress.close(),
          onError: (Object e) {
            progress.addError(e);
            return progress.close();
          },
        ),
      );
      return progress.stream;
    }

    Stream<(int, int)> copyBetween() => _queued(
      () => _withWorker(
        source!,
        (from) => _withWorker(
          destination!,
          (to) => from.copyTo(sourcePath!, to, destinationPath!),
        ),
      ),
    );

    Stream<(int, int)> copy() => switch ((
      isRemote(source),
      isRemote(destination),
    )) {
      (true, false) => _queued(
        () => _withWorker(
          source!,
          (from) =>
              from.download(sourcePath!, localOf(destination, destinationPath)),
        ),
      ),
      (false, true) => _queued(
        () => _withWorker(
          destination!,
          (to) => to.upload(localOf(source, sourcePath), destinationPath!),
        ),
      ),
      (false, false) => copyLocal(
        localOf(source, sourcePath),
        localOf(destination, destinationPath),
      ),
      (true, true) => copyBetween(),
    };

    // the browsing connection of the source, for renaming and removing
    FileSystemBackend sourceFiles() {
      final files = ref
          .read(sessionProvider.notifier)
          .findById(source!.id)
          ?.resources
          ?.files;
      if (files == null) throw StateError('Session closed');
      return files;
    }

    Stream<(int, int)> copyAndRemove() async* {
      final copied = await _listCopied(sourceFiles(), sourcePath!);
      yield* copy();
      await _removeCopied(sourceFiles(), copied);
    }

    Stream<(int, int)> rename() async* {
      try {
        await sourceFiles().rename(sourcePath!, destinationPath!);
      } on SftpStatusError catch (_) {
        // e.g. another disk
        yield* copyAndRemove();
      }
    }

    final canRename =
        source != null &&
        destination != null &&
        (isSameServer(source, destination) ||
            (!isRemote(source) && !isRemote(destination)));
    final transfer = !move
        ? copy()
        : canRename
        ? rename()
        : copyAndRemove();

    final subscription = transfer.listen(
      report,
      onError: (Object e) {
        _log.warning('File transfer $id failed: $e');
        _modify(id, (item) => item.error = '$e');
        controller.addError(e);
        return controller.close();
      },
      onDone: () async {
        complete(id);
        controller.add(const FileProgressData.completed());
        await controller.close();
      },
      cancelOnError: true,
    );
    controller = StreamController(onCancel: subscription.cancel);
    _modify(id, (item) => item.cancel = subscription.cancel);
    return controller.stream;
  }

  /// Runs [copy] once a slot is free, cancelling while queued returns immediately
  Stream<(int, int)> _queued(Stream<(int, int)> Function() copy) {
    final turn = Completer<void>();
    StreamSubscription<(int, int)>? running;
    var cancelled = false;
    var released = false;

    void release() {
      if (released) return;
      released = true;
      _running--;
      _startWaiting();
    }

    late final StreamController<(int, int)> controller;
    controller = StreamController(
      onListen: () {
        _waiting.add(turn);
        _startWaiting();
        turn.future.then((_) {
          if (cancelled) return release();
          running = copy().listen(
            controller.add,
            onError: controller.addError,
            onDone: () {
              release();
              controller.close();
            },
          );
        });
      },
      onCancel: () async {
        cancelled = true;
        if (_waiting.remove(turn)) return;
        await running?.cancel();
        if (running != null) release();
      },
    );
    return controller.stream;
  }

  void _startWaiting() {
    while (_running < _maxRunning && _waiting.isNotEmpty) {
      _running++;
      _waiting.removeAt(0).complete();
    }
  }

  /// Runs [copy] on a new connection to the host of [session], so browsing stays responsive
  /// and parallel transfers don't share a core
  Stream<(int, int)> _withWorker(
    SshSession session,
    Stream<(int, int)> Function(SftpWorkerHandle worker) copy,
  ) async* {
    final worker = await ref
        .read(sessionProvider.notifier)
        .openSftpWorker(session);
    try {
      yield* copy(worker);
    } finally {
      worker.dispose();
    }
  }

  void add(String id, QueuedFileData file, {File? tempFile}) {
    final item = FileTransferItem(file: file, progressData: const .zero())
      ..tempFile = tempFile;

    state = state.copyWith(pending: {...state.pending, id: item});
    _log.fine('Added file transfer item: $id');
  }

  Future<void> remove(String id) async {
    final item = state.pending[id];
    if (item == null) return;
    // cancelling can take a moment
    state = state.copyWith(pending: .from(state.pending)..remove(id));
    _log.fine('Removed file transfer item: $id');
    await _cleanup(id, item);
  }

  void setProgress(String id, FileProgressData? data) {
    if (data == null || data.progress < 0) {
      state = state.copyWith(pending: .from(state.pending)..remove(id));
      return;
    }

    // completed in [transferSftp]
    if (!state.pending.containsKey(id)) return;
    _modify(id, (item) => item.progressData = data);
  }

  void complete(String id) {
    _modify(id, (item) => item.endTime = DateTime.now().millisecondsSinceEpoch);
    _log.fine('Completed file transfer item: $id');
  }

  Future<void> cancel(String id) async {
    final item = state.pending[id];
    if (item == null || !item.isInProgress) return;
    _modify(id, (item) => item.error = 'Cancelled');
    _log.fine('Cancelled file transfer item: $id');
    await _cleanup(id, item);
  }

  /// Cancels the running transfers that write to the file with [destinationId]
  Future<void> cancelIncoming(String destinationId) async {
    final ids = [
      for (final MapEntry(key: id, value: item) in state.pending.entries)
        if (item.isInProgress && item.file.destinationId == destinationId) id,
    ];
    await Future.wait(ids.map(cancel));
  }

  Future<int> readTempDirectorySize() async {
    final dir = Constants.sftpTempDirectory;
    if (!dir.existsSync()) return 0;

    var total = 0;
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          total += await entity.length();
        } catch (_) {
          // file may have been deleted/moved concurrently
        }
      }
    }
    return total;
  }

  Future<void> clearTempDirectory() async {
    // cancel all active transfers first
    final items = state.pending;
    state = state.copyWith(pending: {});
    for (final MapEntry(key: id, value: item) in items.entries) {
      await _cleanup(id, item);
    }

    final dir = Constants.sftpTempDirectory;
    if (dir.existsSync()) {
      try {
        await dir.delete(recursive: true);
      } catch (e) {
        _log.warning('Failed to delete temp directory: $e');
      }
    }
    // recreate so we can keep writing new temp files immediately
    await dir.create(recursive: true);
  }

  /// Cancels the transfer & cleans up any temporary files, if applicable.
  Future<void> _cleanup(String id, FileTransferItem item) async {
    final cancel = item.cancel;
    item.cancel = null;
    await cancel?.call();

    final tempFile = item.tempFile;
    item.tempFile = null;
    if (tempFile == null || !tempFile.existsSync()) return;
    try {
      await tempFile.delete(recursive: true);
      _log.fine('Deleted temporary file of transfer $id: ${tempFile.path}');
    } catch (e) {
      _log.warning('Failed to delete temporary file of transfer $id: $e');
    }
  }

  void _modify(String id, void Function(FileTransferItem) modify) {
    if (!state.pending.containsKey(id)) return;
    final item = state.pending[id]!;
    modify(item);
    state = state.copyWith(pending: {...state.pending, id: item});
  }
}

/// What copying [path] takes along: files, links to files and the folders holding them.
/// Looked at before copying, so a move doesn't remove files added meanwhile
Future<({List<String> files, List<String> folders})> _listCopied(
  FileSystemBackend files,
  String path,
) async {
  final copied = (files: <String>[], folders: <String>[]);

  // a link to a folder is removed as a link, its content stays
  final i = path.lastIndexOf('/');
  final name = path.substring(i + 1);
  final parent = await files.listdir(i <= 0 ? '/' : path.substring(0, i));
  if (!parent.any((e) => e.filename == name && e.attr.isDirectory)) {
    copied.files.add(path);
    return copied;
  }

  Future<void> walk(String folder) async {
    copied.folders.add(folder);
    for (final e in await files.listdir(folder)) {
      if (e.filename == '.' || e.filename == '..') continue;
      final child = '$folder/${e.filename}';
      if (e.attr.isDirectory) {
        await walk(child);
      } else if (e.attr.isFile ||
          (e.attr.isSymbolicLink &&
              await files
                  .stat(child)
                  .then((a) => a.isFile, onError: (_) => false))) {
        copied.files.add(child);
      }
    }
  }

  await walk(path);
  return copied;
}

/// Removes what [_listCopied] found, a move keeps what it couldn't copy:
/// links to folders, broken links, sockets, pipes and the folders holding them
Future<void> _removeCopied(
  FileSystemBackend files,
  ({List<String> files, List<String> folders}) copied,
) async {
  for (final file in copied.files) {
    await files.remove(file);
  }
  for (final folder in copied.folders.reversed) {
    try {
      await files.rmdir(folder);
    } on SftpStatusError catch (_) {
      // keeps what wasn't copied
    }
  }
}

/// Tracks the speed of a transfer over a sliding window of time
class _TransferTracker {
  static const _minEmitIntervalMillis = 500;
  static const _windowMillis = 3000;

  final _stopwatch = Stopwatch()..start();
  final _samples = <(int, int)>[];
  int _lastEmit = -1 << 30;

  /// Records the bytes transferred so far.
  /// Returns the speed in bytes per second and whether to emit an update, at most every 500ms
  (double? speed, bool shouldEmit) record(int bytes) {
    final now = _stopwatch.elapsedMilliseconds;
    if (now - _lastEmit < _minEmitIntervalMillis) return (null, false);
    _lastEmit = now;

    _samples
      ..add((now, bytes))
      ..removeWhere((s) => now - s.$1 > _windowMillis);
    if (_samples.length < 2) return (null, true);
    final seconds = (_samples.last.$1 - _samples.first.$1) / 1000;
    if (seconds <= 0) return (null, true);
    return ((_samples.last.$2 - _samples.first.$2) / seconds, true);
  }
}
