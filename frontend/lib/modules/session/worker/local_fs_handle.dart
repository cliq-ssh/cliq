import 'dart:io';

import 'package:cliq/modules/session/worker/file_system_backend.dart';
import 'package:dartssh2/dartssh2.dart';

/// Browses the file system of this machine like an SFTP server would.
///
/// Paths look the same on every platform: on Windows, the drives are the
/// folders of the root like on Windows' OpenSSH server, e.g. `/C:/Users`.
class LocalFsHandle implements FileSystemBackend {
  /// The type bits of [SftpFileMode] for each [FileSystemEntityType]
  static const _typeBits = {
    FileSystemEntityType.directory: 0x4000,
    FileSystemEntityType.file: 0x8000,
    FileSystemEntityType.link: 0xA000,
    FileSystemEntityType.pipe: 0x1000,
    FileSystemEntityType.unixDomainSock: 0xC000,
  };

  /// Converts a [path] of this handle into a path of this machine.
  static String toOsPath(String path) {
    if (!Platform.isWindows) return path;
    // '/C:/Users' -> 'C:\Users', '/C:' -> 'C:\'
    final osPath = path.substring(1).replaceAll('/', r'\');
    return osPath.endsWith(':') ? '$osPath\\' : osPath;
  }

  /// Converts a path of this machine into a path of this handle.
  static String fromOsPath(String osPath) {
    if (!Platform.isWindows) return osPath;
    final path = '/${osPath.replaceAll(r'\', '/')}';
    return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  }

  /// Whether [path] is the root on Windows, which lists the drives.
  static bool _isDrives(String path) => Platform.isWindows && path == '/';

  @override
  Future<String> absolute(String path) async {
    var absolutePath = path;
    if (!path.startsWith('/')) {
      final home =
          Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ??
          Directory.current.path;
      absolutePath = '${fromOsPath(home)}/$path';
    }

    // resolve '.' and '..' like an SFTP server does
    final parts = <String>[];
    for (final part in absolutePath.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else {
        parts.add(part);
      }
    }
    final normalized = '/${parts.join('/')}';
    if (_isDrives(normalized)) return normalized;

    // follows links (like realpath)
    try {
      return fromOsPath(
        await File(toOsPath(normalized)).resolveSymbolicLinks(),
      );
    } on FileSystemException catch (_) {
      return normalized;
    }
  }

  @override
  Future<List<SftpName>> listdir(String path) => _guard(() async {
    if (_isDrives(path)) {
      return [
        for (final letter in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''))
          if (Directory('$letter:\\').existsSync())
            _name('$letter:', _directoryAttrs()),
      ];
    }

    final names = [if (path != '/') _name('..', _directoryAttrs())];
    await for (final entity in Directory(
      toOsPath(path),
    ).list(followLinks: false)) {
      try {
        names.add(
          _name(
            entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
            await _attrs(entity.path, isLink: entity is Link),
          ),
        );
      } on SftpStatusError catch (_) {
        // files in use like C:\pagefile.sys can't be read, skip them
      }
    }
    return names;
  });

  @override
  Future<SftpFileAttrs> stat(String path) => _guard(() async {
    if (_isDrives(path)) return _directoryAttrs();
    return _attrs(toOsPath(path));
  });

  @override
  Future<void> mkdir(String path) => _guard(() async {
    await _ensureMissing(path);
    await Directory(toOsPath(path)).create();
  });

  @override
  Future<void> createFile(String path) => _guard(() async {
    await _ensureMissing(path);
    await File(toOsPath(path)).create(exclusive: true);
  });

  @override
  Future<void> rename(String from, String to) => _guard(() async {
    // a case-only rename is the same file on macOS and Windows
    final toOs = toOsPath(to);
    final isCaseOnly =
        from.toLowerCase() == to.toLowerCase() &&
        FileSystemEntity.typeSync(toOs, followLinks: false) != .notFound &&
        FileSystemEntity.identicalSync(toOsPath(from), toOs);
    if (!isCaseOnly) await _ensureMissing(to);
    await _entity(from).rename(toOsPath(to));
  });

  @override
  Future<void> remove(String path) => _guard(() => _entity(path).delete());

  @override
  Future<void> rmdir(String path) =>
      _guard(() => Directory(toOsPath(path)).delete());

  @override
  Future<void> removeRecursive(String path) =>
      _guard(() => _entity(path).delete(recursive: true));

  @override
  void dispose() {}

  /// The entity at [path], without following links.
  FileSystemEntity _entity(String path) {
    final osPath = toOsPath(path);
    return switch (FileSystemEntity.typeSync(osPath, followLinks: false)) {
      .directory => Directory(osPath),
      .link => Link(osPath),
      _ => File(osPath),
    };
  }

  /// Throws like an SFTP server if something exists at [path].
  Future<void> _ensureMissing(String path) async {
    if (FileSystemEntity.typeSync(toOsPath(path), followLinks: false) !=
        .notFound) {
      _fail(SftpStatusCode.failure, 'File already exists');
    }
  }

  /// The attributes of [osPath], or of the link itself if [isLink] is set
  static Future<SftpFileAttrs> _attrs(
    String osPath, {
    bool isLink = false,
  }) async {
    final stat = await FileStat.stat(osPath);
    if (stat.type == .notFound && !isLink) {
      _fail(SftpStatusCode.noSuchFile, 'No such file');
    }
    final type = isLink ? FileSystemEntityType.link : stat.type;
    return SftpFileAttrs(
      size: stat.size < 0 ? null : stat.size,
      mode: .value((_typeBits[type] ?? 0) | (stat.mode & 0x1FF)),
      accessTime: stat.accessed.millisecondsSinceEpoch ~/ 1000,
      modifyTime: stat.modified.millisecondsSinceEpoch ~/ 1000,
    );
  }

  static SftpFileAttrs _directoryAttrs() =>
      SftpFileAttrs(mode: .value(_typeBits[FileSystemEntityType.directory]!));

  static SftpName _name(String filename, SftpFileAttrs attr) =>
      SftpName(filename: filename, longname: filename, attr: attr);

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PathNotFoundException catch (e) {
      _fail(SftpStatusCode.noSuchFile, e.message);
    } on PathAccessException catch (e) {
      _fail(SftpStatusCode.permissionDenied, e.message);
    } on FileSystemException catch (e) {
      _fail(SftpStatusCode.failure, e.osError?.message ?? e.message);
    }
  }

  /// Throws a [SftpStatusError], which the SFTP view expects from every backend.
  static Never _fail(int code, String message) {
    // ignore: only_throw_errors
    throw SftpStatusError(code, message);
  }
}
