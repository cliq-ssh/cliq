import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

// keep about 2MB in flight, the SSH window of dartssh2, so the round trip time is not the limit
const _downloadChunkSize = 64 * 1024;
const _downloadPendingRequests = 32;
const _uploadPendingRequests = 128;

final _createMode =
    SftpFileOpenMode.create |
    SftpFileOpenMode.write |
    SftpFileOpenMode.truncate;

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

int? _newFileMode(int? mode) =>
    mode == null ? null : (mode & 0x1ED) | 0x180; // & 0755 | 0600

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
    // link is written through, an existing file keeps its mode
    final target = File(_resolveLink(path));
    final fileMode = Platform.isWindows
        ? null
        : target.existsSync()
        ? target.statSync().mode & 0xFFF
        : _newFileMode(mode);

    final part = File(_partOf(target.path, Platform.pathSeparator))
      ..parent.createSync(recursive: true);
    final RandomAccessFile out;
    try {
      out = await part.open(mode: FileMode.write);
    } on FileSystemException catch (_) {
      // folder isn't writable, write into the file itself
      if (!target.existsSync()) rethrow;
      await data.cast<List<int>>().pipe(target.openWrite());
      return;
    }

    try {
      try {
        // after opening, so modes like 400 still work, and before writing,
        // so others never see the content.
        if (fileMode != null) {
          await Process.run('chmod', [fileMode.toRadixString(8), part.path]);
        }
        await for (final chunk in data) {
          await out.writeFrom(chunk);
        }
      } finally {
        await out.close();
      }
      await part.rename(target.path);
    } catch (_) {
      if (part.existsSync()) await part.delete();
      rethrow;
    }
  }

  /// The permission bits of [stat], none on Windows
  static int? _modeOf(FileStat stat) =>
      Platform.isWindows ? null : stat.mode & 0x1FF;

  /// The file [path] links to, or [path] itself
  static String _resolveLink(String path) {
    if (!FileSystemEntity.isLinkSync(path)) return path;
    try {
      return File(path).resolveSymbolicLinksSync();
    } on FileSystemException catch (_) {
      // broken link
      return path;
    }
  }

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
    // link is written through, file keeps its mode and owner
    var target = path;
    SftpFileAttrs? old;
    try {
      if ((await _sftp.stat(path, followLink: false)).isSymbolicLink) {
        target = await _sftp.absolute(path);
      }
      old = await _sftp.stat(target);
    } on SftpStatusError catch (_) {
      // new file
    }

    final part = _partOf(target, '/');
    final file = await _openPart(part, old, mode);
    if (file == null) {
      // owner can't be kept or folder isn't writable, write into the file itself
      final direct = await _sftp.open(
        target,
        mode: SftpFileOpenMode.write | SftpFileOpenMode.truncate,
      );
      await _writeAll(direct, data);
      return;
    }

    try {
      await _writeAll(file, data);
      await _replace(part, target);
    } catch (_) {
      await _sftp.remove(part).catchError((_) {});
      rethrow;
    }
  }

  /// Opens [part] with the mode and owner of [old], null if that isn't possible.
  /// A new file gets [mode], the mode of its source
  Future<SftpFile?> _openPart(
    String part,
    SftpFileAttrs? old,
    int? mode,
  ) async {
    final SftpFile file;
    try {
      file = await _sftp.open(part, mode: _createMode);
    } on SftpStatusError catch (_) {
      // folder isn't writable
      if (old == null) rethrow;
      return null;
    }
    if (old == null) {
      if (_newFileMode(mode) case final newMode?) {
        await _sftp
            .setStat(part, SftpFileAttrs(mode: SftpFileMode.value(newMode)))
            .catchError((Object _) {});
      }
      return file;
    }

    try {
      // chown first, it clears setuid and setgid. Only works as root
      await _sftp
          .setStat(
            part,
            SftpFileAttrs(userID: old.userID, groupID: old.groupID),
          )
          .catchError((Object _) {});
      // set while empty, so others never see the content
      await _sftp.setStat(part, SftpFileAttrs(mode: old.mode));
      final now = await _sftp.stat(part);
      if (now.userID == old.userID && now.groupID == old.groupID) return file;
    } on SftpStatusError catch (_) {
      // falls back below
    }
    await file.close();
    await _sftp.remove(part).catchError((Object _) {});
    return null;
  }

  Future<void> _writeAll(SftpFile file, Stream<Uint8List> data) async {
    try {
      await file.write(data, maxPendingRequests: _uploadPendingRequests);
    } finally {
      await file.close();
    }
  }

  /// Renames [from] over [to], which posix-rename does in one step
  Future<void> _replace(String from, String to) async {
    try {
      await _sftp.rename(from, to);
    } on SftpStatusError catch (_) {
      // folder is not replaced by a file
      if ((await _statOrNull(to, followLink: false))?.isDirectory ?? false) {
        rethrow;
      }

      // plain SFTP rename fails if [to] exists, move it aside until [from] is in place
      final aside = '$from.old';
      await _sftp.rename(to, aside);
      try {
        await _sftp.rename(from, to);
      } catch (_) {
        await _sftp.rename(aside, to);
        rethrow;
      }
      await _sftp.remove(aside).catchError((Object _) {});
    }
  }

  Future<SftpFileAttrs?> _statOrNull(String path, {bool followLink = true}) =>
      _sftp
          .stat(path, followLink: followLink)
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

/// The hidden file next to [path] that is written until it is complete
String _partOf(String path, String separator) {
  final i = path.lastIndexOf(separator) + 1;
  return '${path.substring(0, i)}.${path.substring(i)}.cliq-part';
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
