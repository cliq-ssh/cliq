import 'dart:io';

import 'package:cliq/modules/settings/model/keyboard_shortcut.model.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

class _KeyDisplayInfo {
  final String? label;
  final IconData? icon;
  final double widthModifier;

  new({this.label, this.icon, this.widthModifier = 1})
    : assert(
        label != null || icon != null,
        'Either label or icon must be provided',
      );
}

class ShortcutInfo extends StatelessWidget {
  final KeyboardShortcut shortcut;
  final double size;

  const new({super.key, required this.shortcut, this.size = 20});

  static final Map<LogicalKeyboardKey, _KeyDisplayInfo> _defaultKeyMap = {
    .shift: _KeyDisplayInfo(icon: LucideIcons.arrowBigUp),
    .control: _KeyDisplayInfo(icon: LucideIcons.chevronUp),
    .alt: _KeyDisplayInfo(label: 'ALT', widthModifier: 1.6),
    .tab: _KeyDisplayInfo(label: 'TAB', widthModifier: 1.6),
    .enter: _KeyDisplayInfo(icon: LucideIcons.cornerDownLeft),
    .backspace: _KeyDisplayInfo(icon: LucideIcons.delete),
    .delete: _KeyDisplayInfo(icon: LucideIcons.delete),
    .arrowLeft: _KeyDisplayInfo(icon: LucideIcons.arrowLeft),
    .arrowRight: _KeyDisplayInfo(icon: LucideIcons.arrowRight),
    .arrowUp: _KeyDisplayInfo(icon: LucideIcons.arrowUp),
    .arrowDown: _KeyDisplayInfo(icon: LucideIcons.arrowDown),
  };

  static final Map<LogicalKeyboardKey, _KeyDisplayInfo> _macOSKeyMap = {
    .alt: _KeyDisplayInfo(icon: LucideIcons.option),
    .meta: _KeyDisplayInfo(icon: LucideIcons.command),
  };

  static final Map<LogicalKeyboardKey, _KeyDisplayInfo> _windowsKeyMap = {
    .control: _KeyDisplayInfo(label: 'CTRL', widthModifier: 2),
    .meta: _KeyDisplayInfo(label: 'WIN', widthModifier: 1.6),
  };

  static final Map<LogicalKeyboardKey, _KeyDisplayInfo> _linuxKeyMap = {
    .meta: _KeyDisplayInfo(label: 'SUPER', widthModifier: 2.4),
  };

  @override
  Widget build(BuildContext context) {
    // no keyboard shortcuts on mobile
    if (PlatformUtils.isMobile) return const SizedBox.shrink();

    const double padding = 4;

    _KeyDisplayInfo getKeyDisplayInfo(LogicalKeyboardKey? key) {
      _KeyDisplayInfo? info;
      if (Platform.isMacOS) {
        info = _macOSKeyMap[key];
      } else if (Platform.isWindows) {
        info = _windowsKeyMap[key];
      } else if (Platform.isLinux) {
        info = _linuxKeyMap[key];
      }
      return info ??
          _defaultKeyMap[key] ??
          _KeyDisplayInfo(label: key!.keyLabel.toUpperCase());
    }

    buildKey(LogicalKeyboardKey? key) {
      final info = getKeyDisplayInfo(key);

      return Container(
        width: size * info.widthModifier,
        height: size,
        padding: const .all(padding),
        decoration: BoxDecoration(
          color: context.theme.colors.border,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Builder(
          builder: (_) {
            if (info.icon != null) {
              return Icon(
                info.icon,
                size: size - padding * 2,
                color: DefaultTextStyle.of(context).style.color,
              );
            }
            return Text(
              info.label!,
              textAlign: TextAlign.center,
              style: .new(
                fontSize: (size - 2) - padding * 2,
                fontWeight: .bold,
              ),
            );
          },
        ),
      );
    }

    return Row(
      mainAxisSize: .min,
      spacing: 2,
      children: [
        for (final mod in shortcut.modifiers) buildKey(mod),
        buildKey(shortcut.logicalKey),
      ],
    );
  }
}

class const TextWithShortcutInfo(
  final String text, {
  super.key,
  required final KeyboardShortcut shortcut,
  final bool spaceBetween = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: 20,
      mainAxisSize: spaceBetween ? .max : .min,
      mainAxisAlignment: spaceBetween ? .spaceBetween : .start,
      children: [
        Text(text),
        ShortcutInfo(shortcut: shortcut),
      ],
    );
  }
}
