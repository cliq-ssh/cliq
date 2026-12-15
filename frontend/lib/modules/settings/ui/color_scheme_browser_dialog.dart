import 'dart:convert';

import 'package:cliq/modules/settings/extension/color_scheme.extension.dart';
import 'package:cliq/modules/settings/extension/custom_terminal_theme.extension.dart';
import 'package:cliq/shared/data/database.dart';
import 'package:cliq/shared/extension/async_snapshot.extension.dart';
import 'package:cliq/shared/hook/use_memoized_future.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/ui/horizontal_dialog.dart';
import 'package:cliq/shared/utils/text_utils.dart';
import 'package:cliq_grid/cliq_grid.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flterm/flterm.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:iterm2_color_schemes_dart/iterm2_color_schemes_dart.dart';
import 'package:iterm2_color_schemes_dart/iterm2_color_schemes_dart_values.dart'
    deferred as cs;
import 'package:lucide_flutter/lucide_flutter.dart';

class ColorSchemeBrowserDialog extends HookConsumerWidget {
  final FDialogStyle style;
  final Animation<double> animation;
  final Function(CustomTerminalThemesCompanion)? onImport;

  const new({
    super.key,
    required this.style,
    required this.animation,
    this.onImport,
  });

  static const String sampleInput =
      '\x1b[1;32muser@cliq\x1b[0m:\x1b[1;34m~/projects/cliq\x1b[0m\$ git diff\r\n'
      '\x1b[1mdiff --git a/lib/main.dart b/lib/main.dart\x1b[0m\r\n'
      '\x1b[1m--- a/lib/main.dart\x1b[0m\r\n'
      '\x1b[1m+++ b/lib/main.dart\x1b[0m\r\n'
      '\x1b[36m@@ -12,7 +12,7 @@\x1b[0m void main() {\r\n'
      '   runApp(const App());\r\n'
      '\x1b[31m-  final timeout = Duration(seconds: 5);\x1b[0m\r\n'
      '\x1b[32m+  final timeout = Duration(seconds: 30);\x1b[0m\r\n'
      '   connect(host, timeout: timeout);\r\n'
      '\x1b[1;32muser@cliq\x1b[0m:\x1b[1;34m~/projects/cliq\x1b[0m\$ ls -la\r\n'
      'drwxr-xr-x  5 user user 4096 Dec  2 12:04 \x1b[1;34m.\x1b[0m\r\n'
      'drwxr-xr-x 12 user user 4096 Dec  1 09:41 \x1b[1;34m..\x1b[0m\r\n'
      'drwxr-xr-x  8 user user 4096 Dec  2 12:03 \x1b[1;34m.git\x1b[0m\r\n'
      'drwxr-xr-x  3 user user 4096 Nov 28 17:20 \x1b[1;34massets\x1b[0m\r\n'
      '-rwxr-xr-x  1 user user  212 Nov 28 17:20 \x1b[1;32mbuild.sh\x1b[0m\r\n'
      'lrwxrwxrwx  1 user user   11 Nov 29 08:15 \x1b[1;36mcurrent\x1b[0m -> \x1b[1;34mbuilds/v1.2\x1b[0m\r\n'
      '-rw-r--r--  1 user user 1.2M Dec  1 22:10 \x1b[1;31mdump.tar.gz\x1b[0m\r\n'
      '-rw-r--r--  1 user user 3.4K Nov 28 17:20 README.md\r\n'
      '\x1b[1;32muser@cliq\x1b[0m:\x1b[1;34m~/projects/cliq\x1b[0m\$ tail -n 4 app.log\r\n'
      '\x1b[90m12:04:10\x1b[0m \x1b[34mDEBUG\x1b[0m Resolving host example.com\r\n'
      '\x1b[90m12:04:11\x1b[0m \x1b[32mINFO \x1b[0m Connected to 10.0.0.5\r\n'
      '\x1b[90m12:04:12\x1b[0m \x1b[33mWARN \x1b[0m Slow response (812ms)\r\n'
      '\x1b[90m12:04:13\x1b[0m \x1b[31mERROR\x1b[0m Connection reset by peer\r\n'
      '\x1b[1;32muser@cliq\x1b[0m:\x1b[1;34m~/projects/cliq\x1b[0m\$ echo styles\r\n'
      '\x1b[1mbold\x1b[0m \x1b[2mdim\x1b[0m \x1b[3mitalic\x1b[0m \x1b[4munderline\x1b[0m \x1b[7minverse\x1b[0m \x1b[9mstrikethrough\x1b[0m\r\n'
      '\x1b[31mred\x1b[0m \x1b[32mgreen\x1b[0m \x1b[33myellow\x1b[0m \x1b[34mblue\x1b[0m \x1b[35mmagenta\x1b[0m \x1b[36mcyan\x1b[0m \x1b[37mwhite\x1b[0m\r\n'
      '\x1b[90mbrblack\x1b[0m \x1b[91mbrred\x1b[0m \x1b[92mbrgreen\x1b[0m \x1b[93mbryellow\x1b[0m \x1b[94mbrblue\x1b[0m \x1b[95mbrmagenta\x1b[0m \x1b[96mbrcyan\x1b[0m \x1b[97mbrwhite\x1b[0m\r\n'
      '\x1b[40m   \x1b[41m   \x1b[42m   \x1b[43m   \x1b[44m   \x1b[45m   \x1b[46m   \x1b[47m   \x1b[0m\r\n'
      '\x1b[100m   \x1b[101m   \x1b[102m   \x1b[103m   \x1b[104m   \x1b[105m   \x1b[106m   \x1b[107m   \x1b[0m\r\n'
      '\x1b[1;32muser@cliq\x1b[0m:\x1b[1;34m~/projects/cliq\x1b[0m\$ ';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final breakpoint = useBreakpoint();

    final csFuture = useMemoizedFuture(() => cs.loadLibrary(), []);
    final terminalController = useMemoized(() => TerminalController());

    final selectedSchemeName = useState<String?>(null);
    final filterText = useState<TextEditingValue>(TextEditingValue.empty);

    final terminalCursorShape = useStore(.terminalCursorShape);
    final terminalCursorBlinkInterval = useStore(.terminalCursorBlinkInterval);

    useEffect(() {
      terminalController.write(utf8.encode(sampleInput));
      return terminalController.dispose;
    }, [terminalController]);

    useEffect(() {
      if (csFuture.connectionState != ConnectionState.done ||
          csFuture.hasError) {
        return null;
      }
      if (selectedSchemeName.value != null) return null;

      selectedSchemeName.value = ITerm2ColorSchemes.scheme0x96f.name;
      return null;
    }, [csFuture.connectionState]);

    final subtitleStyle = context.theme.typography.body.xs.copyWith(
      color: context.theme.colors.mutedForeground,
    );

    final touch = context.platformVariant.touch;

    return HorizontalDialog(
      style: .delta(
        insetPadding: touch ? const .value(.zero) : const .add(.zero),
      ),
      animation: animation,
      title: Column(
        spacing: 4,
        crossAxisAlignment: .start,
        children: [
          Text('dialogs.color_scheme_browser_title'.tr()),
          Text.rich(
            style: subtitleStyle,
            TextSpan(
              children: TextUtils.renderText(
                context,
                'dialogs.color_scheme_browser_subtitle'.tr(),
                style: subtitleStyle,
              ),
            ),
          ),
        ],
      ),
      constraints: const .expand(),
      body: Padding(
        padding: const .only(top: 16),
        child: csFuture.on(
          onLoading: () => const Center(child: FCircularProgress()),
          onData: (_) {
            final values =
                cs.iterm2ColorSchemeValues
                    .where(
                      (theme) => theme.name.toLowerCase().contains(
                        filterText.value.text.toLowerCase(),
                      ),
                    )
                    .toList()
                  ..sort(
                    (a, b) =>
                        a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                  );

            final selectedTheme = cs.iterm2ColorSchemeValues
                .where((theme) => theme.name == selectedSchemeName.value)
                .toList()
                .firstOrNull
                ?.toCustomTerminalTheme()
                .toTerminalTheme(
                  shape: terminalCursorShape.value,
                  blinkInterval: Duration(
                    milliseconds: terminalCursorBlinkInterval.value,
                  ),
                );

            final isMobile = breakpoint < .md;

            return Flex(
              direction: isMobile ? .vertical : .horizontal,
              verticalDirection: isMobile ? .up : .down,
              spacing: 8,
              crossAxisAlignment: .start,
              children: [
                SizedBox(
                  width: isMobile ? .infinity : 200,
                  height: isMobile ? 300 : .infinity,
                  child: Column(
                    spacing: 8,
                    children: [
                      FTextField(
                        control: .lifted(
                          value: filterText.value,
                          onChange: (value) {
                            if (filterText.value == value) return;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              filterText.value = value;
                            });
                          },
                        ),
                        hint: 'common.filter'.tr(),
                        prefixBuilder: (_, _, _) => IconTheme(
                          data: context.theme.textFieldStyles.md.iconStyle.base,
                          child: const Padding(
                            padding: .only(left: 8, right: 4),
                            child: Icon(LucideIcons.search),
                          ),
                        ),
                        clearable: (value) => value.text.isNotEmpty,
                      ),
                      if (values.isNotEmpty)
                        Expanded(
                          child: FTileGroup.builder(
                            count: values.length,
                            tileBuilder: (context, index) {
                              final theme = values[index];
                              final isSelected =
                                  selectedSchemeName.value == theme.name;

                              return FTile(
                                title: Text(theme.name),
                                selected: isSelected,
                                prefix: isSelected
                                    ? const Icon(LucideIcons.check)
                                    : null,
                                onPress: () =>
                                    selectedSchemeName.value = theme.name,
                              );
                            },
                          ),
                        )
                      else
                        Expanded(
                          child: Center(
                            child: Column(
                              spacing: 8,
                              crossAxisAlignment: .center,
                              mainAxisAlignment: .center,
                              children: [
                                Text(
                                  'common.filters.no_match'.tr(),
                                  textAlign: TextAlign.center,
                                  style: context.theme.typography.body.sm
                                      .copyWith(
                                        color: context
                                            .theme
                                            .colors
                                            .mutedForeground,
                                      ),
                                ),
                                Row(
                                  mainAxisAlignment: .center,
                                  children: [
                                    FButton(
                                      variant: .outline,
                                      onPress: () => filterText.value =
                                          TextEditingValue.empty,
                                      child: Text('common.filters.reset'.tr()),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (selectedTheme != null)
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const .all(8),
                      color: selectedTheme.background,
                      child: IgnorePointer(
                        child: ExcludeFocus(
                          child: TerminalView(
                            controller: terminalController,
                            theme: selectedTheme,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      actions: [
        FButton(
          variant: .outline,
          child: Text('common.close'.tr()),
          onPress: () => Navigator.of(context).pop(),
        ),
        FButton(
          variant: .primary,
          child: Text('common.import'.tr()),
          onPress: () {
            final selectedColorScheme = cs.iterm2ColorSchemeValues
                .where((theme) => theme.name == selectedSchemeName.value)
                .toList()
                .firstOrNull;
            if (selectedColorScheme == null) return;
            onImport?.call(
              selectedColorScheme.toCustomTerminalThemesCompanion(),
            );
            Navigator.of(context).pop();
          },
        ),
      ],
    );
  }
}
