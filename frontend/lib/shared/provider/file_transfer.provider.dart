import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:cliq/modules/credentials/data/credential.service.dart';
import 'package:cliq/modules/credentials/provider/credential_service.provider.dart';
import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/session/model/sftp_transfer.model.dart';
import 'package:cliq/modules/session/model/sftp_transfer_params.model.dart';
import 'package:cliq/modules/session/page/sftp_session.page.dart';
import 'package:cliq/modules/session/worker/local_fs_handle.dart';
import 'package:cliq/modules/settings/provider/known_host_service.provider.dart';
import 'package:cliq/shared/model/file_transfer.state.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:logging/logging.dart';

final fileTransferProvider = NotifierProvider(FileTransferNotifier.new);

class FileTransferNotifier extends Notifier<FileTransferState> {
  static final Logger _log = Logger('FileTransferNotifier');

  @override
  FileTransferState build() => .initial();

  /// Transfers data between remote and local, remote and remote or local and local via SFTP.
  /// A [SessionType.localFiles] session is read and written directly, like [localPath].
  /// This runs in a separate isolate to avoid overloading the main thread
  ///
  /// Returns a stream of [FileProgressData] objects, which can be used to track the progress of the transfer.
  Stream<FileProgressData> transferSftp(
    String id, {
    SshSession? source,
    SshSession? destination,
    String? sourcePath,
    String? destinationPath,
    String? localPath,
  }) {
    assert(source != null || localPath != null);
    assert(destination != null || localPath != null);

    _log.fine(
      'Starting SFTP transfer for item $id: '
      'sourcePath=$sourcePath, '
      'destinationPath=$destinationPath, '
      'localPath=$localPath',
    );

    final controller = StreamController<FileProgressData>();

    // the paths of local sessions are in their own format, see [LocalFsHandle]
    String? resolvePath(SshSession? session, String? path) =>
        session?.type == .localFiles ? LocalFsHandle.toOsPath(path!) : path;

    resolveParams(SshSession? session) async {
      if (session == null || session.type == .localFiles) return null;
      final conn = session.connection!;
      final creds = await ref
          .read(credentialServiceProvider)
          .findByIds(conn.identity?.credentialIds ?? conn.credentialIds);
      final (password, keys) =
          await CredentialService.collectAuthenticationMethods(creds);

      // find hostKey for the source/destination host
      final hostKey = await ref
          .read(knownHostServiceProvider)
          .findKeyForHost(conn.addressAndPort);

      return SftpConnectParams(
        host: conn.address,
        port: conn.port,
        username: conn.effectiveUsername!,
        hostKey: hostKey!, // must exist since we're already connected
        password: password,
        keyPems: keys.map((k) => (k as dynamic).toPem() as String).toList(),
      );
    }

    Future<void> run() async {
      final port = ReceivePort();

      final isolate = await Isolate.spawn(
        sftpTransferIsolate,
        SftpTransferParams(
          sendPort: port.sendPort,
          source: await resolveParams(source),
          sourcePath: resolvePath(source, sourcePath) ?? localPath!,
          destination: await resolveParams(destination),
          destinationPath:
              resolvePath(destination, destinationPath) ?? localPath!,
        ),
      );

      _modify(id, (item) => item.isolateHandle = isolate);

      await for (final msg in port) {
        final data = msg as FileProgressData;

        // should never happen
        if (data.error != null || data.progress < 0) {
          port.close();
          controller.addError(Exception(data.error ?? 'Unknown error'));
          break;
        }

        controller.add(data);

        if (data.progress >= 1.0) {
          port.close();
          break;
        }
      }
      await controller.close();
    }

    run().catchError(controller.addError);
    return controller.stream;
  }

  void add(String id, QueuedFileData file, {File? tempFile}) {
    final item = FileTransferItem(file: file, progressData: const .zero())
      ..tempFile = tempFile;

    state = state.copyWith(pending: {...state.pending, id: item});
    _log.fine('Added file transfer item: $id');
  }

  Future<void> remove(String id) async {
    await _cleanup(id);
    state = state.copyWith(pending: .from(state.pending)..remove(id));
    _log.fine('Removed file transfer item: $id');
  }

  void setProgress(String id, FileProgressData? data) {
    if (data == null || data.progress < 0) {
      state = state.copyWith(pending: .from(state.pending)..remove(id));
      return;
    }

    if (data.progress >= 1) {
      complete(id);
      return;
    }

    if (!state.pending.containsKey(id)) return;
    _modify(id, (item) => item.progressData = data);
  }

  void complete(String id) {
    _modify(id, (item) => item.endTime = DateTime.now().millisecondsSinceEpoch);
    _log.fine('Completed file transfer item: $id');
  }

  void cancel(BuildContext context, String id) {
    _modify(id, (item) => item.error = 'Cancelled');
    _cleanup(id);
    _log.fine('Cancelled file transfer item: $id');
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
    for (final id in state.pending.keys.toList()) {
      await _cleanup(id);
    }
    state = state.copyWith(pending: {});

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

  /// Kills the isolate & cleans up any temporary files, if applicable.
  Future<void> _cleanup(String id) async {
    if (!state.pending.containsKey(id)) return;
    final item = state.pending[id]!;

    if (item.isolateHandle != null) {
      item.isolateHandle?.kill(priority: Isolate.immediate);
      _modify(id, (item) => item.isolateHandle = null);
      _log.fine('Killed isolate for file transfer item: $id');
    }

    if (item.tempFile != null) {
      try {
        if (item.tempFile!.existsSync()) {
          await item.tempFile!.delete(recursive: true);
          _log.fine(
            'Deleted temporary file for transfer item $id: ${item.tempFile!.path}',
          );
        }
      } catch (e) {
        _log.warning(
          'Failed to delete temporary file for transfer item $id: $e',
        );
      }
      _modify(id, (item) => item.tempFile = null);
    }
  }

  void _modify(String id, void Function(FileTransferItem) modify) {
    if (!state.pending.containsKey(id)) return;
    final item = state.pending[id]!;
    modify(item);
    state = state.copyWith(pending: {...state.pending, id: item});
  }
}
