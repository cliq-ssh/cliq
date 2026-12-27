import 'package:cliq/shared/ui/repeatable_button.dart';
import 'package:flterm/flterm.dart' as flterm;
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// Extra keys for the terminal on mobile, which the soft keyboard lacks.
class const TerminalAccessoryBar({
  super.key,
  required final flterm.TerminalController controller,
  required final FocusNode focusNode,
  required final Color backgroundColor,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;

    // keeps typing going to the terminal after a button was pressed
    void refocus() {
      if (!focusNode.hasFocus) focusNode.requestFocus();
    }

    void sendKey(flterm.Key key) {
      controller.sendKey(key);
      refocus();
    }

    void toggleMod(flterm.Mods mod) {
      controller.toggleMod(mod);
      refocus();
    }

    void toggleKeyboard() {
      if (keyboardVisible) {
        // keeps the focus, so virtual modifiers stay active
        SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      } else if (focusNode.hasFocus) {
        SystemChannels.textInput.invokeMethod<void>('TextInput.show');
      } else {
        focusNode.requestFocus();
      }
    }

    Widget buildButton(
      VoidCallback onPress, {
      String? text,
      IconData? icon,
      FButtonVariant variant = .outline,
      bool repeatable = false,
    }) {
      Widget child = FButton.icon(
        variant: variant,
        // repeated presses are handled by the RepeatableButton
        onPress: repeatable ? () {} : onPress,
        child: text == null
            ? Icon(icon, size: 16)
            : Text(
                text,
                style: const TextStyle(fontSize: 12, fontWeight: .bold),
              ),
      );
      if (repeatable) {
        child = RepeatableButton(onPress: onPress, child: child);
      }
      return child;
    }

    return ColoredBox(
      color: backgroundColor,
      child: Padding(
        padding: const .symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: .horizontal,
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) {
                    final mods = controller.virtualMods;
                    return Row(
                      spacing: 4,
                      children: [
                        buildButton(() => sendKey(.escape), text: 'ESC'),
                        buildButton(() => sendKey(.tab), text: 'TAB'),
                        buildButton(
                          () => toggleMod(const .ctrl()),
                          text: 'CTRL',
                          variant: mods.hasCtrl ? .primary : .outline,
                        ),
                        buildButton(
                          () => toggleMod(const .alt()),
                          text: 'ALT',
                          variant: mods.hasAlt ? .primary : .outline,
                        ),
                        buildButton(
                          () => sendKey(.arrowUp),
                          icon: LucideIcons.arrowUp,
                          repeatable: true,
                        ),
                        buildButton(
                          () => sendKey(.arrowDown),
                          icon: LucideIcons.arrowDown,
                          repeatable: true,
                        ),
                        buildButton(
                          () => sendKey(.arrowLeft),
                          icon: LucideIcons.arrowLeft,
                          repeatable: true,
                        ),
                        buildButton(
                          () => sendKey(.arrowRight),
                          icon: LucideIcons.arrowRight,
                          repeatable: true,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 4),
            buildButton(
              toggleKeyboard,
              icon: keyboardVisible
                  ? LucideIcons.keyboardOff
                  : LucideIcons.keyboard,
            ),
          ],
        ),
      ),
    );
  }
}
