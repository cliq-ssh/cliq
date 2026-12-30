import 'dart:async';

import 'package:cliq_api/cliq_api.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

class const SyncState({
  /// The api instance used to communicate with the server
  required final CliqClient? api,

  /// The [ServerConfigurationResponse] received from the server upon initialization
  required final ServerConfigurationResponse? config,
  required final Timer? refreshTimer,
  required final Timer? pullTimer,

  /// An optional error message if the sync state is in an error state
  required final String? error,

  /// Whether a saved session is being restored, see [SyncProviderNotifier.attemptRecovery]
  final bool isRecovering = false,
}) {
  const new initial()
    : this(
        api: null,
        config: null,
        refreshTimer: null,
        pullTimer: null,
        error: null,
      );

  /// Whether the sync state is in an error state
  bool get isError => error != null;

  /// Whether the sync state is likely loading (i.e., no error and a saved session is still being restored)
  bool get isLikelyLoading => error == null && isRecovering && api == null;

  /// Whether the sync state is connected
  bool get isConnected => error == null && api != null && config != null;

  SyncState copyWith({
    CliqClient? api,
    ServerConfigurationResponse? config,
    Timer? refreshTimer,
    Timer? pullTimer,
    ValueGetter<String?>? error,
    bool? isRecovering,
  }) {
    return SyncState(
      api: api ?? this.api,
      config: config ?? this.config,
      refreshTimer: refreshTimer ?? this.refreshTimer,
      pullTimer: pullTimer ?? this.pullTimer,
      error: error != null ? error() : this.error,
      isRecovering: isRecovering ?? this.isRecovering,
    );
  }
}
