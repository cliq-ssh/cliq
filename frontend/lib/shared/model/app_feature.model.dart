import 'dart:convert';

import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

bool _desktop() => PlatformUtils.isDesktop;
bool _unsandboxedDesktop() => _desktop() && appFlavor != 'sandboxed';

enum AppFeature(
  final bool Function() allowed, {

  /// Whether this feature is experimental and the user can switch this on and off.
  final bool experimental = false,

  /// Whether a [toggleable] feature is on until the user switches it.
  final bool defaultEnabled = true,
  final IconData? icon,
}) {
  /// A shell on this machine.
  localTerminal(_unsandboxedDesktop),

  /// Browsing the files of this machine.
  localFiles(_unsandboxedDesktop),

  /// More than one window, each with its own tabs, and dragging tabs and panes
  /// between them.
  multiWindow(
    _desktop,
    experimental: true,
    defaultEnabled: false,
    icon: LucideIcons.appWindow,
  ),

  /// Configurable keyboard shortcuts, which need a hardware keyboard.
  keyboardShortcuts(_desktop),

  /// Sessions next to each other in one tab, which needs a large screen.
  splitView(_desktop);

  /// The features the user can switch here.
  static List<AppFeature> get experimentals => values
      .where((feature) => feature.allowed() && feature.experimental)
      .toList();

  static Map<AppFeature, bool> fromJson(String value) {
    final json = jsonDecode(value);
    if (json is! Map) return {};
    return {
      for (final feature in values)
        if (feature.experimental)
          if (json[feature.name] case final bool enabled) feature: enabled,
    };
  }

  /// The states of the toggleable features as stored, by name.
  static String toJson(Map<AppFeature, bool> states) {
    return jsonEncode({
      for (final MapEntry(:key, :value) in states.entries)
        if (key.experimental) key.name: value,
    });
  }

  String get title => 'features.$name.title'.tr();
  String get description => 'features.$name.description'.tr();

  /// Whether the feature is on, given the [states] of the toggleable features.
  bool isEnabledIn(Map<AppFeature, bool> states) =>
      allowed() && (!experimental || (states[this] ?? defaultEnabled));

  /// Whether the feature is on now. Outside of widgets only, as nothing is
  /// rebuilt when it is toggled.
  bool get isEnabled => isEnabledIn(StoreKey.features.readSync() ?? const {});

  /// Switches a [experimental] feature on or off.
  Future<void> setEnabled(bool enabled) {
    assert(experimental, '$name cannot be toggled');
    return StoreKey.features.writeAsync({
      ...?StoreKey.features.readSync(),
      this: enabled,
    });
  }
}
