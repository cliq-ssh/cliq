import 'dart:async';
import 'dart:io';

import 'package:cliq/modules/session/worker/terminal_backend.dart';
import 'package:flterm/flterm.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_pty_new/flutter_pty_new.dart';

/// Runs a shell on this machine in a pseudo-terminal
class LocalPtyHandle(
  @override final TerminalController controller, {

  final VoidCallback? onOutput,
}) with TerminalOutputQueue implements TerminalBackend {
  Pty? _pty;
  StreamSubscription<Uint8List>? _output;
  var _disposed = false;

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
    if (!_exists(shell)) throw ArgumentError('Shell not found: $shell');

    final pty = _pty = Pty.start(
      shell,
      // start a login shell, so the user's profile sets up PATH
      arguments: Platform.isWindows ? const [] : const ['-l'],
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
    );

    _output = pty.output.listen((data) {
      onOutput?.call();
      queueOutput(data);
    });
    pty.exitCode.then((_) {
      if (!_disposed) onExit();
    });
  }

  @override
  void write(List<int> input) {
    _pty?.write(input is Uint8List ? input : Uint8List.fromList(input));
  }

  @override
  void resize(int cols, int rows) => _pty?.resize(rows, cols);

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _output?.cancel();
    // interactive shells ignore the default SIGTERM
    _pty?.kill(ProcessSignal.sighup);
  }

  /// Whether [shell] is an existing file, or found on the PATH.
  static bool _exists(String shell) {
    final file = File(shell);
    if (file.isAbsolute) return file.existsSync();
    // Windows also resolves executables with other extensions, let it decide
    if (Platform.isWindows) return true;

    final path = Platform.environment['PATH'] ?? '';
    return path
        .split(':')
        .any((dir) => dir.isNotEmpty && File('$dir/$shell').existsSync());
  }
}
