import 'package:dartssh2/dartssh2.dart';

/// A file system the SFTP view browses (e.g. a remote SFTP server or this machine)
/// Paths are absolute and separated by `/`, failures throw a [SftpStatusError].
abstract interface class FileSystemBackend {
  Future<List<SftpName>> listdir(String path);
  Future<SftpFileAttrs> stat(String path);
  Future<String> absolute(String path);
  Future<void> mkdir(String path);

  /// Creates an empty file, fails if [path] exists
  Future<void> createFile(String path);
  Future<void> rename(String from, String to);
  Future<void> remove(String path);
  Future<void> rmdir(String path);
  Future<void> removeRecursive(String path);
  void dispose();
}
