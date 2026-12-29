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

/// A file to copy. [relativePath] is '' when a single file is copied
class const FileEntry(final String relativePath, final int size);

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
  Future<void> write(String path, Stream<Uint8List> data);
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
    await target.write(
      target.join(to, e.relativePath),
      source.read(source.join(from, e.relativePath)).map(counter.count),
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
      return [FileEntry('', await File(path).length())];
    }
    final entries = <FileEntry>[];
    await for (final entity in Directory(
      path,
    ).list(recursive: true, followLinks: false)) {
      if (entity is File) {
        final relative = entity.path
            .substring(path.length + 1)
            .replaceAll(Platform.pathSeparator, '/');
        entries.add(FileEntry(relative, await entity.length()));
      }
    }
    return entries;
  }

  @override
  Stream<Uint8List> read(String path) => File(path)
      .openRead()
      .map((chunk) => chunk is Uint8List ? chunk : Uint8List.fromList(chunk));

  @override
  Future<void> createDirs(String root, List<FileEntry> entries) async =>
      Directory(root).createSync(recursive: true);

  @override
  Future<void> write(String path, Stream<Uint8List> data) async {
    final part = File(_partOf(path, Platform.pathSeparator))
      ..parent.createSync(recursive: true);
    try {
      await data.cast<List<int>>().pipe(part.openWrite());
      await part.rename(path);
    } catch (_) {
      if (part.existsSync()) await part.delete();
      rethrow;
    }
  }

  @override
  String join(String root, String relativePath) => relativePath.isEmpty
      ? root
      : '$root${Platform.pathSeparator}${relativePath.replaceAll('/', Platform.pathSeparator)}';
}

/// The files of an SFTP server
class SftpFiles(final SftpClient _sftp) implements FileSource, FileTarget {
  @override
  Future<List<FileEntry>> list(String path) async {
    final stat = await _sftp.stat(path);
    if (!stat.isDirectory) return [FileEntry('', stat.size ?? 0)];

    final entries = <FileEntry>[];
    Future<void> walk(String relative) async {
      for (final e in await _sftp.listdir(join(path, relative))) {
        if (e.filename == '.' || e.filename == '..') continue;
        final child = relative.isEmpty ? e.filename : '$relative/${e.filename}';
        if (e.attr.isDirectory) {
          await walk(child);
        } else {
          entries.add(FileEntry(child, e.attr.size ?? 0));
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
      for (var i = 1; i < parts.length; i++) {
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
  Future<void> write(String path, Stream<Uint8List> data) async {
    final part = _partOf(path, '/');
    try {
      final file = await _sftp.open(
        part,
        mode:
            SftpFileOpenMode.create |
            SftpFileOpenMode.write |
            SftpFileOpenMode.truncate,
      );
      try {
        await file.write(data, maxPendingRequests: _uploadPendingRequests);
      } finally {
        await file.close();
      }
      await _replace(part, path);
    } catch (_) {
      await _sftp.remove(part).catchError((_) {});
      rethrow;
    }
  }

  /// Renames [from] over [to], which posix-rename does in one step
  Future<void> _replace(String from, String to) async {
    try {
      await _sftp.rename(from, to);
    } on SftpStatusError catch (_) {
      // plain SFTP rename fails if [to] exists
      await _sftp.remove(to);
      await _sftp.rename(from, to);
    }
  }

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
  Future<void> write(String path, Stream<Uint8List> data) async {
    _receiver.send(_FileStart(path));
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
        case _FileStart(:final path):
          file = StreamController();
          final write = writing = target.write(
            target.join(root, path),
            file!.stream.map((chunk) {
              acks?.send(chunk.length);
              return chunk;
            }),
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

/// The hidden file next to [path] that is written until it is complete
String _partOf(String path, String separator) {
  final i = path.lastIndexOf(separator) + 1;
  return '${path.substring(0, i)}.${path.substring(i)}.cliq-part';
}

class const _Dirs(final List<FileEntry> entries);

class const _FileStart(final String path);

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
