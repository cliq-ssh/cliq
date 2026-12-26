import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/settings/provider/custom_terminal_theme.provider.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/utils/color_utils.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The background color and theme of the navigation header, which takes the
/// terminal theme of a connected terminal [session] (if enabled)
(Color?, FThemeData) useNavigationTheme(WidgetRef ref, SshSession? session) {
  final themes = ref.watch(terminalThemeProvider);
  final defaultTerminalThemeId = useStore(.defaultTerminalThemeId);
  final applyTerminalThemeColorToNavigation = useStore(
    .applyTerminalThemeColorToNavigation,
  );
  final appearanceBaseColors = useStore(.appearanceBaseColors);
  final appearancePrimaryColor = useStore(.appearancePrimaryColor);
  final themeMode = useStore(.themeMode);

  Color? backgroundColor;
  ThemeMode mode = themeMode.value;

  if (applyTerminalThemeColorToNavigation.value &&
      session != null &&
      !session.type.isFiles &&
      session.status is SessionConnected) {
    backgroundColor = session
        .getEffectiveTerminalTheme(themes, defaultTerminalThemeId.value)
        .background;

    final isBright =
        ColorUtils.contrastRatio(Colors.black, backgroundColor) >
        ColorUtils.contrastRatio(Colors.white, backgroundColor);

    mode = isBright ? ThemeMode.light : ThemeMode.dark;
    backgroundColor = backgroundColor.withValues(alpha: isBright ? 0.96 : 0.8);
  }

  final theme = appearanceBaseColors.value.withPrimaryAndMode(
    primaryColor: appearancePrimaryColor.value,
    mode: mode,
    isTouch: PlatformUtils.isMobile,
  );
  return (backgroundColor, theme);
}
