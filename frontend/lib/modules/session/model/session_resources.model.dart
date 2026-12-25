import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/session/worker/local_pty_handle.dart';
import 'package:cliq/modules/session/worker/sftp_worker.dart';
import 'package:cliq/modules/session/worker/ssh_worker.dart';
import 'package:cliq/modules/session/worker/terminal_backend.dart';
import 'package:cliq/modules/session/worker/worker_core.dart';
import 'package:flterm/flterm.dart';

/// Disposable resources used by a [SshSession].
class const SessionResources({
  required final SshWorkerHandle? ssh,
  required final SftpWorkerHandle? sftp,
  final LocalPtyHandle? local,
  required final TerminalController? terminalController,
}) {
  WorkerHandle get worker => (ssh ?? sftp)!;

  /// The process behind the terminal, for SSH and local sessions.
  TerminalBackend? get terminal => ssh ?? local;

  /// Disposes any resources associated with this session.
  void dispose() {
    ssh?.dispose();
    sftp?.dispose();
    local?.dispose();
    terminalController?.dispose();
  }
}
