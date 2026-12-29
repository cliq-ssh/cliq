import 'dart:io';

import 'package:cliq/modules/session/worker/terminal_backend.dart';
import 'package:flterm/flterm.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_pty_new/flutter_pty_new.dart';

/// Runs a shell on this machine in a pseudo-terminal
class LocalPtyHandle(
  @override final TerminalController controller, {
  @override final VoidCallback? onOutput,
}) with TerminalOutputQueue, OutputFlowControl implements TerminalBackend {
  Pty? _pty;
  var _disposed = false;

  /// Whether the shell exited, after which the pty must not be acked
  var _exited = false;

  @override
  bool get isDisposed => _disposed;

  static String get defaultShell {
    if (Platform.isWindows) return 'powershell.exe';
    return Platform.environment['SHELL'] ??
        (Platform.isMacOS ? '/bin/zsh' : '/bin/bash');
  }

  /// Starts [shell] in the user's home directory, and calls [onExit] once it exits.
  /// Throws if [shell] cannot be found
  void start(String shell, {required VoidCallback onExit}) {
    final path = _resolve(shell);
    if (path == null) throw ArgumentError('Shell not found: $shell');

    // on macOS, terminals start the shell through the login shell
    final user = Platform.environment['USER'];
    final useLogin =
        Platform.isMacOS && user != null && File(_login).existsSync();

    final pty = _pty = Pty.start(
      useLogin ? _login : path,
      // start a login shell, so the user's profile sets up PATH
      arguments: switch (Platform.operatingSystem) {
        _ when useLogin => ['-fp', user, path],
        'windows' => const [],
        _ => const ['-l'],
      },
      workingDirectory:
          Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'],
      // Windows only passes these variables on, so include all of them
      environment: {
        ...Platform.environment,
        'TERM': 'xterm-256color',
        'COLORTERM': 'truecolor',
      },
      columns: controller.config.cols,
      rows: controller.config.rows,
      // the pty waits for an ack after each chunk, see [OutputFlowControl]
      ackRead: true,
    );

    // not cancelled on dispose, the read thread waits for acks until EOF
    pty.output.listen((data) {
      if (_disposed) return _ack();

      queueOutput(data);
      outputProduced(data.length);
      // while paused, the chunk is acked once the terminal caught up
      if (!isOutputPaused) _ack();
    });
    pty.exitCode.then((_) {
      _exited = true;
      if (!_disposed) onExit();
    });
  }

  @override
  void onConsumed(int bytes) => outputConsumed(bytes);

  @override
  void pauseOutput() {} // by not acking the last chunk

  @override
  void resumeOutput() => _ack();

  /// Lets the pty read the next chunk.
  void _ack() {
    if (!_exited) _pty?.ackRead();
  }

  @override
  void write(Uint8List input) => _pty?.write(input);

  @override
  void resize(int cols, int rows) => _pty?.resize(rows, cols);

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    // release the read thread, it waits for the ack of the last chunk
    if (isOutputPaused) _ack();
    // interactive shells ignore the default SIGTERM
    _pty?.kill(ProcessSignal.sighup);
  }

  static const _login = '/usr/bin/login';

  /// The path of [shell] if it is an existing file or found on the PATH.
  static String? _resolve(String shell) {
    final file = File(shell);
    if (file.isAbsolute) return file.existsSync() ? shell : null;
    // Windows also resolves executables with other extensions, let it decide
    if (Platform.isWindows) return shell;

    final path = Platform.environment['PATH'] ?? '';
    return path
        .split(':')
        .where((dir) => dir.isNotEmpty)
        .map((dir) => '$dir/$shell')
        .where((candidate) => File(candidate).existsSync())
        .firstOrNull;
  }
}
