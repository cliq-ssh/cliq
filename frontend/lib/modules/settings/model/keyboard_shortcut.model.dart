import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class KeyboardShortcut {
  final LogicalKeyboardKey logicalKey;
  final Set<LogicalKeyboardKey> modifiers;

  new(this.logicalKey, {this.modifiers = const {}})
    : assert(
        modifiers.every(
          (mod) =>
              mod == .shift || mod == .control || mod == .alt || mod == .meta,
        ),
        'Modifiers can only be shift, control, alt, or meta',
      );

  new fromSingleActivator(SingleActivator activator)
    : logicalKey = activator.trigger,
      modifiers = {
        if (activator.alt) .alt,
        if (activator.control) .control,
        if (activator.meta) .meta,
        if (activator.shift) .shift,
      };

  static KeyboardShortcut? tryFromJson(Map<String, dynamic> json) {
    if (!json.containsKey('k') || !json.containsKey('m')) {
      return null;
    }

    return KeyboardShortcut(
      LogicalKeyboardKey(json['k']),
      modifiers: (json['m'] as List).map((m) => LogicalKeyboardKey(m)).toSet(),
    );
  }

  Map<String, dynamic> toJson() {
    return {'k': logicalKey.keyId, 'm': modifiers.map((m) => m.keyId).toList()};
  }

  /// Checks if the given [KeyEvent] matches this shortcut.
  bool isPressed(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey != logicalKey) return false;

    if (modifiers.contains(LogicalKeyboardKey.shift) !=
        HardwareKeyboard.instance.isShiftPressed) {
      return false;
    }
    if (modifiers.contains(LogicalKeyboardKey.control) !=
        HardwareKeyboard.instance.isControlPressed) {
      return false;
    }
    if (modifiers.contains(LogicalKeyboardKey.alt) !=
        HardwareKeyboard.instance.isAltPressed) {
      return false;
    }
    if (modifiers.contains(LogicalKeyboardKey.meta) !=
        HardwareKeyboard.instance.isMetaPressed) {
      return false;
    }

    return true;
  }

  SingleActivator toActivator() {
    return SingleActivator(
      logicalKey,
      shift: modifiers.contains(LogicalKeyboardKey.shift),
      control: modifiers.contains(LogicalKeyboardKey.control),
      alt: modifiers.contains(LogicalKeyboardKey.alt),
      meta: modifiers.contains(LogicalKeyboardKey.meta),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other.runtimeType != runtimeType) return false;
    return other is KeyboardShortcut &&
        other.logicalKey == logicalKey &&
        setEquals(other.modifiers, modifiers);
  }

  @override
  int get hashCode => logicalKey.hashCode ^ modifiers.hashCode;
}
