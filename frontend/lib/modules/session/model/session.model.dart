import 'package:cliq/modules/connections/model/connection_full.model.dart';
import 'package:cliq/modules/session/model/session_resources.model.dart';
import 'package:cliq/modules/settings/model/custom_terminal_theme.state.dart';
import 'package:cliq/modules/settings/model/known_host_error.model.dart';
import 'package:cliq/shared/data/database.dart';

enum SessionType {
  ssh,
  sftp,

  /// A shell on this machine.
  localTerminal,

  /// The files of this machine, shown in the SFTP view.
  localFiles;

  /// Whether this session runs on this machine instead of a server.
  bool get isLocal => this == .localTerminal || this == .localFiles;

  /// Whether this session is shown in the SFTP view.
  bool get isFiles => this == .sftp || this == .localFiles;
}

/// A model representing the status of a session.
sealed class const SessionStatus();

class const SessionConnecting() extends SessionStatus;
class const SessionNeedsHostTrust(final KnownHostError error)
    extends SessionStatus;
class const SessionFailed(final String message) extends SessionStatus;
class SessionConnected(
  final DateTime connectedAt,
  final SessionResources resources,
) extends SessionStatus;

/// A model representing a ssh session, which can be either SSH or SFTP.
/// This class encapsulates the connection details, terminal controller, and state of the session.
class const SshSession({
  /// A unique identifier for this session, used for state management and UI tracking.
  required final String id,
  required final SessionType type,

  /// The connection details associated with this session, including host, port, username, and authentication method.
  /// Null for a [SessionType.isLocal] session, which runs on this machine.
  required final ConnectionFull? connection,

  /// The sessions current status. Can either be of type [SessionConnecting], [SessionNeedsHostTrust], [SessionFailed], or [SessionConnected].
  final SessionStatus status = const SessionConnecting(),

  /// Whether to skip host key verification for this session.
  final bool skipHostKeyVerification = false,

  /// Whether this session received output while it was not shown.
  final bool unread = false,

  /// The label given by the user, e.g. to its pane in a split view.
  final String? customLabel,
}) {
  /// The terminal theme of the [connection], or the default theme for local sessions.
  CustomTerminalTheme getEffectiveTerminalTheme(
    CustomTerminalThemeState themes,
    DbId defaultTerminalThemeId,
  ) {
    return connection?.getEffectiveTerminalTheme(
          themes,
          defaultTerminalThemeId,
        ) ??
        themes.findById(defaultTerminalThemeId, isDefaultTheme: true)!;
  }

  SessionResources? get resources => switch (status) {
    SessionConnected(:final resources) => resources,
    _ => null,
  };

  SshSession copyWith({
    SessionStatus? status,
    bool? skipHostKeyVerification,
    bool? unread,
    String? customLabel,
  }) {
    return SshSession(
      id: id,
      type: type,
      connection: connection,
      status: status ?? this.status,
      skipHostKeyVerification:
          skipHostKeyVerification ?? this.skipHostKeyVerification,
      unread: unread ?? this.unread,
      customLabel: customLabel ?? this.customLabel,
    );
  }
}
