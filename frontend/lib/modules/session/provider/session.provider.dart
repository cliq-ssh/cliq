import 'dart:async';
import 'dart:ui';

import 'package:cliq/modules/connections/model/connection_full.model.dart';
import 'package:cliq/modules/credentials/data/credential.service.dart';
import 'package:cliq/modules/credentials/provider/credential_service.provider.dart';
import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/session/model/session.state.dart';
import 'package:cliq/modules/session/worker/local_fs_handle.dart';
import 'package:cliq/modules/session/worker/local_pty_handle.dart';
import 'package:cliq/modules/session/worker/sftp_worker.dart';
import 'package:cliq/modules/session/worker/ssh_worker.dart';
import 'package:cliq/modules/session/worker/worker_core.dart';
import 'package:cliq/modules/settings/model/known_host_error.model.dart';
import 'package:cliq/modules/settings/provider/known_host_service.provider.dart';
import 'package:cliq/shared/data/database.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/model/app_feature.model.dart';
import 'package:cliq/shared/utils/build_metadata.dart';
import 'package:flterm/flterm.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:uuid/v7.dart';

final sessionProvider = NotifierProvider(SessionNotifier.new);

class SessionNotifier extends Notifier<SessionState> {
  static final Logger _log = Logger('SessionNotifier');
  static const UuidV7 v7 = UuidV7();

  /// The id of the session shown in each window, by window id.
  final _shownSessionIds = <int, String>{};

  /// Sessions that are connecting, so a remounted page doesn't connect twice
  final _connectingIds = <String>{};

  @override
  SessionState build() => const .initial();

  static String getSshIdent() => 'SSH-2.0-cliq_${BuildMetadata.version}';

  /// Finds the [SshSession] with the given [sessionId] across all tabs, or null if not found.
  SshSession? findById(String sessionId) =>
      state.sessions.where((s) => s.id == sessionId).firstOrNull;

  /// Creates a new SSH session for the given [connection] and adds it to the state.
  SshSession create(ConnectionFull connection, {bool sftp = false}) {
    final session = SshSession(
      id: v7.generate(),
      type: sftp ? .sftp : .ssh,
      connection: connection,
    );
    state = state.copyWith(sessions: [...state.sessions, session]);
    return session;
  }

  /// Creates a new local terminal session and adds it to the state.
  /// If [files] is true, the session browses the files of this machine instead.
  SshSession createLocal({bool files = false}) {
    final session = SshSession(
      id: v7.generate(),
      type: files ? .localFiles : .localTerminal,
      connection: null,
    );
    state = state.copyWith(sessions: [...state.sessions, session]);
    return session;
  }

  /// Starts the configured shell for the local [session], see [StoreKey.localShell].
  LocalPtyHandle? connectLocalTerminal(
    SshSession session,
    TerminalController terminal, {
    required VoidCallback onExit,
  }) {
    // macOS App Sandbox can't spawn a shell
    if (!AppFeature.localTerminal.isEnabled) {
      setError(session.id, 'Local terminals are not supported in this build');
      return null;
    }

    final shell = StoreKey.localShell.readSync();
    final pty = LocalPtyHandle(
      terminal,
      onOutput: () => markUnread(session.id),
    );
    try {
      pty.start(
        shell == null || shell.trim().isEmpty
            ? LocalPtyHandle.defaultShell
            : shell.trim(),
        onExit: onExit,
      );
    } catch (e) {
      pty.dispose();
      setError(session.id, e.toString());
      return null;
    }

    _modify(
      session.id,
      (s) => s.copyWith(
        status: SessionConnected(
          .now(),
          .new(
            ssh: null,
            sftp: null,
            localPty: pty,
            terminalController: terminal,
          ),
        ),
      ),
    );
    return pty;
  }

  /// Opens the files of this machine for the local [session].
  LocalFsHandle? connectLocalFiles(SshSession session) {
    // macOS App Sandbox only sees its own container
    if (!AppFeature.localFiles.isEnabled) {
      setError(session.id, 'Local files are not supported in this build');
      return null;
    }

    final fs = LocalFsHandle();
    _modify(
      session.id,
      (s) => s.copyWith(
        status: SessionConnected(
          .now(),
          .new(ssh: null, sftp: null, localFs: fs, terminalController: null),
        ),
      ),
    );
    return fs;
  }

  /// Connects a new SSH session for the given [connection] and adds it to the state
  Future<SshWorkerHandle?> connectSsh(
    SshSession session,
    ConnectionFull connection,
    TerminalController terminal, {
    required VoidCallback onExit,
  }) async {
    if (!_connectingIds.add(session.id)) return null;
    try {
      final worker = SshWorkerHandle(
        terminal,
        onOutput: () => markUnread(session.id),
      );
      if (!await _startWorker(worker, session, connection, onExit: onExit)) {
        return null;
      }

      _modify(
        session.id,
        (s) => s.copyWith(
          status: SessionConnected(
            .now(),
            .new(ssh: worker, sftp: null, terminalController: terminal),
          ),
        ),
      );
      return worker;
    } finally {
      _connectingIds.remove(session.id);
    }
  }

  /// Connects a new SFTP session for the given [connection] and adds it to the state
  Future<SftpWorkerHandle?> connectSftp(
    SshSession session,
    ConnectionFull connection,
  ) async {
    if (!_connectingIds.add(session.id)) return null;
    try {
      final worker = SftpWorkerHandle();
      if (!await _startWorker(worker, session, connection)) return null;

      _modify(
        session.id,
        (s) => s.copyWith(
          status: SessionConnected(
            .now(),
            .new(ssh: null, sftp: worker, terminalController: null),
          ),
        ),
      );
      return worker;
    } finally {
      _connectingIds.remove(session.id);
    }
  }

  /// Opens another SFTP connection to the host of [session], which the caller disposes
  Future<SftpWorkerHandle> openSftpWorker(SshSession session) async {
    final connection = session.connection!;
    final worker = SftpWorkerHandle();
    String? error;
    final ok = await worker.start(
      await _buildParams(session, connection),
      // only the known key, the user can't be asked here
      onHostKey: (r) async {
        final (_, isKeyMatch) = await ref
            .read(knownHostServiceProvider)
            .isHostKnown(connection.addressAndPort, r.fingerprint);
        return isKeyMatch;
      },
      onClosed: (e) => error = e,
    );
    if (!ok) throw Exception(error ?? 'Connection closed');
    return worker;
  }

  /// Accepts the host key for the given [sessionId] and [vaultId], updating the known hosts database accordingly.
  /// This should be called after the user has accepted the fingerprint presented in a [KnownHostError].
  Future<void> acceptFingerprint(
    DbId vaultId,
    String sessionId,
    KnownHostError error,
  ) async {
    if (error.knownHost != null) {
      await ref
          .read(knownHostServiceProvider)
          .update(
            error.knownHost!.id.value,
            vaultId: vaultId,
            fingerprint: error.fingerprint,
            compareTo: error.knownHost,
          );
      return;
    }
    await ref
        .read(knownHostServiceProvider)
        .createKnownHost(
          vaultId: vaultId,
          host: error.host,
          fingerprint: error.fingerprint,
        );
  }

  /// Resets a session with the given [sessionId], disposing of any existing resources and clearing the connection state.
  /// Optionally, [skipHostKeyVerification] can be set to true to skip host key verification for the next connection attempt.
  void reset(String sessionId, {bool? skipHostKeyVerification}) {
    _modify(sessionId, (session) {
      session.resources?.dispose();
      return session.copyWith(
        status: const SessionConnecting(),
        skipHostKeyVerification: skipHostKeyVerification,
      );
    });
  }

  /// Closes the session with the given [sessionId], disposing of any existing resources and setting the connection error state.
  void setError(String sessionId, String? error) {
    if (error != null) {
      _log.warning('Session $sessionId failed: $error');
    } else {
      _log.info('Session $sessionId closed');
    }
    _modify(sessionId, (session) {
      session.resources?.dispose();
      if (session.status is SessionNeedsHostTrust) return session;
      return session.copyWith(
        status: SessionFailed(error ?? 'Connection closed'),
      );
    });
  }

  /// Removes the session with the given [sessionId] from the state, disposing of any existing resources.
  void remove(String sessionId) {
    findById(sessionId)?.resources?.dispose();
    state = state.copyWith(
      sessions: state.sessions
          .where((s) => s.id != sessionId)
          .toList(growable: false),
    );
  }

  /// Verifies the host key for the given [session] and [connection] against the provided [request].
  /// If the host key is not known or does not match, the session will be updated with a [KnownHostError] and the user
  /// will need to accept the fingerprint before retrying.
  Future<bool> _verifyHostKey(
    SshSession session,
    ConnectionFull connection,
    HostKeyRequestEvent request,
  ) async {
    final (knownHost, isKeyMatch) = await ref
        .read(knownHostServiceProvider)
        .isHostKnown(connection.addressAndPort, request.fingerprint);

    if (knownHost != null && isKeyMatch) return true;
    if (knownHost != null) {
      _log.warning(
        'Host key of ${connection.addressAndPort} changed (${request.algorithm})',
      );
    } else {
      _log.info(
        'Unknown host key of ${connection.addressAndPort} (${request.algorithm})',
      );
    }

    _modify(
      session.id,
      (s) => s.copyWith(
        status: SessionNeedsHostTrust(
          KnownHostError(
            host: connection.addressAndPort,
            algorithm: request.algorithm,
            fingerprint: request.fingerprint,
            knownHost: knownHost,
          ),
        ),
      ),
    );

    // fail for now, the user can accept the key and retry
    return false;
  }

  /// Returns true if the worker is connected and ready
  Future<bool> _startWorker(
    WorkerHandle worker,
    SshSession session,
    ConnectionFull connection, {
    VoidCallback? onExit,
  }) async {
    _log.info(
      'Connecting ${session.type.name} session ${session.id} to ${connection.addressAndPort}',
    );
    final SshConnectParams params;
    try {
      params = await _buildParams(session, connection);
    } catch (e) {
      setError(session.id, e.toString());
      return false;
    }

    final ok = await worker.start(
      params,
      onHostKey: (r) => _verifyHostKey(session, connection, r),
      // clean exit
      onClosed: (e) =>
          e == null && onExit != null ? onExit() : setError(session.id, e),
    );
    if (!ok) return false; // onClosed already reported the error

    // the session was closed or reset while we were connecting
    if (findById(session.id) == null) {
      worker.dispose();
      return false;
    }
    _log.info('Connected session ${session.id}');
    return true;
  }

  /// Builds the plain-data params every worker connects with
  Future<SshConnectParams> _buildParams(
    SshSession session,
    ConnectionFull connection,
  ) async {
    final ids = await ref
        .read(credentialServiceProvider)
        .findByIds(
          connection.identity?.credentialIds ?? connection.credentialIds,
        );
    final (password, keys) =
        await CredentialService.collectAuthenticationMethods(ids);

    return .new(
      host: connection.address,
      port: connection.port,
      username: connection.effectiveUsername!,
      password: password,
      keys: keys.map((k) => (k.toPem(), null)).toList(),
      skipHostKeyVerification: session.skipHostKeyVerification,
    );
  }

  /// Sets the session shown in the window with [windowId], and marks it as read.
  void setShown(int windowId, String? sessionId) {
    if (sessionId == null) {
      _shownSessionIds.remove(windowId);
      return;
    }

    _shownSessionIds[windowId] = sessionId;
    if (findById(sessionId)?.unread ?? false) {
      _modify(sessionId, (s) => s.copyWith(unread: false));
    }
  }

  /// Marks the session with the given [sessionId] as unread, unless it is shown.
  void markUnread(String sessionId) {
    if (_shownSessionIds.containsValue(sessionId)) return;
    if (findById(sessionId)?.unread ?? true) return;
    _modify(sessionId, (s) => s.copyWith(unread: true));
  }

  /// Renames the session with the given id, an empty [label] removes it.
  void rename(String sessionId, String label) {
    _modify(sessionId, (s) => s.copyWith(customLabel: label));
  }

  /// Modifies the session with the given [sessionId] using the provided [modify] function,
  /// and updates the state accordingly.
  void _modify(String sessionId, SshSession Function(SshSession) modify) {
    final newSessions = List.of(state.sessions, growable: false)
        .map<SshSession>((s) => s.id == sessionId ? modify(s) : s)
        .toList(growable: false);
    state = state.copyWith(sessions: newSessions);
  }
}
