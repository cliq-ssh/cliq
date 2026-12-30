import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

// keep about 2MB in flight, the SSH window of dartssh2, so the round trip time is not the limit
const _downloadChunkSize = 64 * 1024;
const _downloadPendingRequests = 32;
const _uploadPendingRequests = 128;

/// Bytes [PortFiles] sends before it waits for the receiver to write them
const _portWindow = 4 * 1024 * 1024;

/// Called with the bytes copied so far and the bytes to copy in total
typedef CopyProgress = void Function(int done, int total);

/// Thrown into a copy once it was cancelled
class CopyCancelled implements Exception {
  @override
  String toString() => 'Cancelled';
}

/// A file or folder to copy. [relativePath] is '' when a single file is copied.
/// [mode] holds the permission bits, if known
class const FileEntry(
  final String relativePath,
  final int size, {
  final bool isDirectory = false,
  final int? mode,
});

/// [mode] without the umask of the target, like OpenSSH gives a new file.
/// [createdMode] is the mode a new file got, 0666 without the umask
int _withoutUmask(int mode, int createdMode) {
  var umask = ~createdMode & 0x1B6; // 0666
  // a umask without read hides execute as well
  umask |= (umask & 0x124) >> 2;
  return mode & 0x1FF & ~umask;
}

/// Files that can be copied from
abstract interface class FileSource {
  /// The files below [path], or a single entry if it is a file
  Future<List<FileEntry>> list(String path);
  Stream<Uint8List> read(String path);
  String join(String root, String relativePath);
}

/// Files that can be copied to
abstract interface class FileTarget {
  /// Creates [root] and the folders of [entries] below it
  Future<void> createDirs(String root, List<FileEntry> entries);

  /// [mode] is the source's mode, used if [path] doesn't exist yet
  Future<void> write(String path, Stream<Uint8List> data, {int? mode});
  String join(String root, String relativePath);
}

/// Copies the file or folder at [from] in [source] to [to] in [target]
Future<void> copyFiles(
  FileSource source,
  String from,
  FileTarget target,
  String to, {
  required CopyProgress onProgress,
  bool Function()? isCancelled,
}) async {
  final entries = await source.list(from);
  final isFile = entries.length == 1 && entries.single.relativePath.isEmpty;
  if (!isFile) await target.createDirs(to, entries);

  final counter = _Counter(entries, onProgress, isCancelled);
  for (final e in entries) {
    // created by createDirs
    if (e.isDirectory) continue;
    await target.write(
      target.join(to, e.relativePath),
      source.read(source.join(from, e.relativePath)).map(counter.count),
      mode: e.mode,
    );
  }
  counter.done();
}

/// Copies the file or folder at [source] to [destination], both on this machine
Future<void> copyLocalFiles(
  String source,
  String destination, {
  required CopyProgress onProgress,
  bool Function()? isCancelled,
}) async {
  // nothing to copy
  if (FileSystemEntity.typeSync(destination) != .notFound &&
      FileSystemEntity.identicalSync(source, destination)) {
    onProgress(1, 1);
    return;
  }

  if (FileSystemEntity.isDirectorySync(source)) {
    var ancestor = Directory(destination).parent;
    while (true) {
      if (ancestor.existsSync() &&
          FileSystemEntity.identicalSync(source, ancestor.path)) {
        throw Exception('Cannot copy a folder into itself');
      }
      final next = ancestor.parent;
      if (next.path == ancestor.path) break;
      ancestor = next;
    }
  }

  const files = LocalFiles();
  await copyFiles(
    files,
    source,
    files,
    destination,
    onProgress: onProgress,
    isCancelled: isCancelled,
  );
}

/// The files of this machine
class LocalFiles implements FileSource, FileTarget {
  const new();

  @override
  Future<List<FileEntry>> list(String path) async {
    if (!FileSystemEntity.isDirectorySync(path)) {
      final stat = File(path).statSync();
      return [FileEntry('', stat.size, mode: _modeOf(stat))];
    }
    final entries = <FileEntry>[];
    // a drive root like D:\ already ends with the separator
    final prefix = path.endsWith(Platform.pathSeparator)
        ? path.length
        : path.length + 1;
    await for (final entity in Directory(
      path,
    ).list(recursive: true, followLinks: false)) {
      final relative = entity.path
          .substring(prefix)
          .replaceAll(Platform.pathSeparator, '/');
      if (entity is File) {
        // sockets and pipes are listed as files too
        if (FileSystemEntity.typeSync(entity.path, followLinks: false) !=
            .file) {
          continue;
        }
        final stat = entity.statSync();
        entries.add(FileEntry(relative, stat.size, mode: _modeOf(stat)));
      } else if (entity is Link) {
        // like SFTP, only links to files are copied, as files
        if (FileSystemEntity.isFileSync(entity.path)) {
          final stat = File(entity.path).statSync();
          entries.add(FileEntry(relative, stat.size, mode: _modeOf(stat)));
        }
      } else if (entity is Directory) {
        entries.add(FileEntry(relative, 0, isDirectory: true));
      }
    }
    return entries;
  }

  @override
  Stream<Uint8List> read(String path) => File(path)
      .openRead()
      .map((chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk));

  @override
  Future<void> createDirs(String root, List<FileEntry> entries) async {
    Directory(root).createSync(recursive: true);
    for (final e in entries) {
      if (e.isDirectory) {
        Directory(join(root, e.relativePath)).createSync(recursive: true);
      }
    }
  }

  @override
  Future<void> write(String path, Stream<Uint8List> data, {int? mode}) async {
    // like OpenSSH, an existing file is overwritten in place and keeps its mode
    final file = File(path);
    final created = _createNew(file);
    // shortened after all is written, so a failed copy doesn't empty it
    final out = await file.open(mode: .writeOnlyAppend);
    try {
      try {
        // with write access for the owner, like OpenSSH downloads
        if (created && mode != null && !Platform.isWindows) {
          final newMode = _withoutUmask(mode | 0x80, file.statSync().mode);
          await Process.run('chmod', [newMode.toRadixString(8), path]);
        }
        await out.setPosition(0);
        await for (final chunk in data) {
          await out.writeFrom(chunk);
        }
        await out.truncate(await out.position());
      } finally {
        await out.close();
      }
    } catch (_) {
      // a new file isn't left half written
      if (created) await file.delete();
      rethrow;
    }
  }

  /// Creates [file], false if it already exists
  static bool _createNew(File file) {
    try {
      file.createSync(exclusive: true);
      return true;
    } on FileSystemException catch (_) {
      return false;
    }
  }

  /// The permission bits of [stat], none on Windows
  static int? _modeOf(FileStat stat) =>
      Platform.isWindows ? null : stat.mode & 0x1FF;

  @override
  String join(String root, String relativePath) {
    if (relativePath.isEmpty) return root;
    final separator = root.endsWith(Platform.pathSeparator)
        ? ''
        : Platform.pathSeparator;
    return '$root$separator${relativePath.replaceAll('/', Platform.pathSeparator)}';
  }
}

/// The files of an SFTP server
class SftpFiles(final SftpClient _sftp) implements FileSource, FileTarget {
  @override
  Future<List<FileEntry>> list(String path) async {
    final stat = await _sftp.stat(path);
    if (!stat.isDirectory) {
      return [FileEntry('', stat.size ?? 0, mode: stat.mode?.value)];
    }

    final entries = <FileEntry>[];
    Future<void> walk(String relative) async {
      for (final e in await _sftp.listdir(join(path, relative))) {
        if (e.filename == '.' || e.filename == '..') continue;
        final child = relative.isEmpty ? e.filename : '$relative/${e.filename}';
        if (e.attr.isDirectory) {
          entries.add(FileEntry(child, 0, isDirectory: true));
          await walk(child);
        } else if (e.attr.isSymbolicLink) {
          // only links to regular files, a pipe would block the copy
          final target = await _statOrNull(join(path, child));
          if (target != null && target.isFile) {
            entries.add(
              FileEntry(child, target.size ?? 0, mode: target.mode?.value),
            );
          }
        } else if (!_isSpecial(e.attr)) {
          entries.add(
            FileEntry(child, e.attr.size ?? 0, mode: e.attr.mode?.value),
          );
        }
      }
    }

    await walk('');
    return entries;
  }

  @override
  Stream<Uint8List> read(String path) async* {
    final file = await _sftp.open(path);
    try {
      yield* file.read(
        chunkSize: _downloadChunkSize,
        maxPendingRequests: _downloadPendingRequests,
      );
    } finally {
      await file.close();
    }
  }

  @override
  Future<void> createDirs(String root, List<FileEntry> entries) async {
    final dirs = <String>{};
    for (final e in entries) {
      final parts = e.relativePath.split('/');
      final end = e.isDirectory ? parts.length : parts.length - 1;
      for (var i = 1; i <= end; i++) {
        dirs.add(parts.sublist(0, i).join('/'));
      }
    }
    final sorted = dirs.toList()
      ..sort((a, b) => a.split('/').length.compareTo(b.split('/').length));

    for (final dir in [root, ...sorted.map((d) => join(root, d))]) {
      try {
        await _sftp.mkdir(dir);
      } on SftpStatusError catch (_) {
        // already exists
      }
    }
  }

  @override
  Future<void> write(String path, Stream<Uint8List> data, {int? mode}) async {
    // like OpenSSH, an existing file is overwritten in place and keeps its mode
    final (file, created) = await _open(path);
    try {
      try {
        if (created && mode != null) {
          final createdMode = (await file.stat()).mode?.value;
          if (createdMode != null) {
            await file
                .setStat(
                  SftpFileAttrs(mode: .value(_withoutUmask(mode, createdMode))),
                )
                .catchError((Object _) {});
          }
        }
        var written = 0;
        await file.write(
          data.map((chunk) {
            written += chunk.length;
            return chunk;
          }),
          maxPendingRequests: _uploadPendingRequests,
        );
        // shortened after all is written, so a failed copy doesn't empty it
        if (!created) await file.setStat(SftpFileAttrs(size: written));
      } finally {
        await file.close();
      }
    } catch (_) {
      // a new file isn't left half written
      if (created) await _sftp.remove(path).catchError((Object _) {});
      rethrow;
    }
  }

  /// Opens [path] for writing, and whether it was created
  Future<(SftpFile, bool)> _open(String path) async {
    try {
      final file = await _sftp.open(
        path,
        mode:
            SftpFileOpenMode.create |
            SftpFileOpenMode.write |
            SftpFileOpenMode.exclusive,
      );
      return (file, true);
    } on SftpStatusError catch (_) {
      return (await _sftp.open(path, mode: SftpFileOpenMode.write), false);
    }
  }

  Future<SftpFileAttrs?> _statOrNull(String path) => _sftp
      .stat(path)
      .then<SftpFileAttrs?>((a) => a, onError: (Object _) => null);

  /// Sockets, pipes and devices, which can't be copied
  static bool _isSpecial(SftpFileAttrs a) =>
      a.isSocket || a.isPipe || a.isCharacterDevice || a.isBlockDevice;

  @override
  String join(String root, String relativePath) =>
      relativePath.isEmpty ? root : '$root/$relativePath';
}

/// Sends files to [receiveFiles] in another isolate, so they are copied between two
/// servers without a detour through the disk. Paths are relative to the receiver's root
class PortFiles implements FileTarget {
  final SendPort _receiver;
  final _acks = ReceivePort();
  var _inFlight = 0;
  String? _error;
  Completer<void>? _waiting;

  new(this._receiver) {
    _receiver.send(_acks.sendPort);
    _acks.listen((message) {
      switch (message) {
        case final int bytes:
          _inFlight -= bytes;
        // the receiver failed
        case final String error:
          _error = error;
      }
      _waiting?.complete();
      _waiting = null;
    });
  }

  @override
  Future<void> createDirs(String root, List<FileEntry> entries) async =>
      _receiver.send(_Dirs(entries));

  @override
  Future<void> write(String path, Stream<Uint8List> data, {int? mode}) async {
    _receiver.send(_FileStart(path, mode));
    await for (final chunk in data) {
      while (_inFlight >= _portWindow && _error == null) {
        await (_waiting ??= Completer()).future;
      }
      if (_error case final error?) throw Exception(error);
      _inFlight += chunk.length;
      _receiver.send(TransferableTypedData.fromList([chunk]));
    }
    _receiver.send(const _FileEnd());
  }

  @override
  String join(String root, String relativePath) => relativePath;

  /// Fails a [write] waiting for the receiver
  void stop() {
    _error ??= 'Cancelled';
    _waiting?.complete();
    _waiting = null;
  }

  /// Tells the receiver that all files were sent, or that the copy [failed]
  void close({bool failed = false}) {
    _receiver.send(failed ? const _Abort() : const _Done());
    _acks.close();
  }
}

/// Writes the files [PortFiles] sends to [port] to [root] in [target]
Future<void> receiveFiles(
  FileTarget target,
  String root,
  ReceivePort port,
) async {
  SendPort? acks;
  StreamController<Uint8List>? file;
  Future<void>? writing;
  var done = false;

  // fails a file cut off by a cancel, so it isn't kept
  void dropCutOff() {
    if (file case final cutOff?) {
      cutOff.addError(CopyCancelled());
      unawaited(cutOff.close());
      file = null;
    }
  }

  try {
    await for (final message in port) {
      switch (message) {
        case final SendPort sendPort:
          acks = sendPort;
        case _Dirs(:final entries):
          await target.createDirs(root, entries);
        case _FileStart(:final path, :final mode):
          file = StreamController();
          final write = writing = target.write(
            target.join(root, path),
            file!.stream.map((chunk) {
              acks?.send(chunk.length);
              return chunk;
            }),
            mode: mode,
          );
          // stop receiving, the sender waits for acks that won't come
          unawaited(
            write.then<void>((_) {}, onError: (Object _) => port.close()),
          );
        case final TransferableTypedData chunk:
          file?.add(chunk.materialize().asUint8List());
        case _FileEnd():
          unawaited(file?.close());
          file = null;
          await writing;
        case _Done():
          done = true;
          port.close();
        case _Abort():
          port.close();
      }
    }
    dropCutOff();
    await writing;
    if (!done) throw CopyCancelled();
  } catch (e) {
    acks?.send('$e');
    rethrow;
  } finally {
    port.close();
    dropCutOff();
  }
}

class const _Dirs(final List<FileEntry> entries);

class const _FileStart(final String path, final int? mode);

class const _FileEnd();

class const _Done();

class const _Abort();

/// Counts the bytes of all [FileEntry]s that were copied
class _Counter {
  final CopyProgress onProgress;
  final bool Function()? isCancelled;
  final int total;
  int _done = 0;

  new(List<FileEntry> entries, this.onProgress, this.isCancelled)
    : total = entries.fold(0, (sum, e) => sum + e.size);

  Uint8List count(Uint8List chunk) {
    if (isCancelled?.call() ?? false) throw CopyCancelled();
    _done += chunk.length;
    onProgress(_done, total);
    return chunk;
  }

  void done() => onProgress(total, total);
}
