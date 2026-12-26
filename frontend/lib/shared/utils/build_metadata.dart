import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:flutter/services.dart';

enum ReleaseChannel {
  dev,
  edge,
  beta,
  prod;

  static ReleaseChannel parse(String value) {
    return switch (value) {
      'edge' => .edge,
      'beta' => .beta,
      'prod' => .prod,
      _ => .dev,
    };
  }
}

/// Features that only some builds have, see [BuildMetadata.has].
enum AppFeatures {
  /// A shell on this machine, which needs a desktop platform and no App Sandbox.
  localTerminal,

  /// Browsing the files of this machine, which needs a desktop platform and no App Sandbox.
  localFiles,

  /// More than one window, each with its own tabs.
  multiWindow,

  /// Configurable keyboard shortcuts, which need a hardware keyboard.
  keyboardShortcuts,

  /// Sessions next to each other in one tab, which needs a large screen.
  splitView,
}

class BuildMetadata {
  // The private constructor keeps this compile-time metadata namespace static.
  new _();

  static const version = String.fromEnvironment(
    'CLIQ_VERSION',
    defaultValue: '0.0.0',
  );

  static const buildNumber = int.fromEnvironment(
    'CLIQ_BUILD_NUMBER',
    defaultValue: 0,
  );

  static const gitSha = String.fromEnvironment(
    'CLIQ_GIT_SHA',
    defaultValue: 'dev',
  );

  static const gitShaShort = String.fromEnvironment(
    'CLIQ_GIT_SHA_SHORT',
    defaultValue: 'dev',
  );

  static const _releaseChannelValue = String.fromEnvironment(
    'CLIQ_RELEASE_CHANNEL',
    defaultValue: 'dev',
  );

  static const releaseChannelValue = _releaseChannelValue;
  static final releaseChannel = ReleaseChannel.parse(_releaseChannelValue);

  /// Whether this build has the given [feature].
  static bool has(AppFeatures feature) => switch (feature) {
    .localTerminal => PlatformUtils.isDesktop && appFlavor != 'sandboxed',
    .localFiles => PlatformUtils.isDesktop && appFlavor != 'sandboxed',
    .multiWindow => PlatformUtils.isDesktop,
    .keyboardShortcuts => PlatformUtils.isDesktop,
    .splitView => PlatformUtils.isDesktop,
  };
}
