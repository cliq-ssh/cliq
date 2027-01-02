import 'dart:convert';

import 'package:cliq/modules/connections/provider/connection.provider.dart';
import 'package:cliq/modules/connections/ui/connection_icon.dart';
import 'package:cliq/modules/settings/extension/custom_terminal_theme.extension.dart';
import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/modules/settings/page/terminal_settings.page.dart';
import 'package:cliq/modules/settings/provider/custom_terminal_theme.provider.dart';
import 'package:cliq/modules/settings/provider/custom_terminal_theme_service.provider.dart';
import 'package:cliq/modules/settings/ui/color_scheme_browser_dialog.dart';
import 'package:cliq/modules/settings/ui/create_or_edit_terminal_theme_sheet.dart';
import 'package:cliq/modules/settings/ui/terminal_theme_card.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/model/localized_exception.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/ui/cliq_tooltip.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:cliq/shared/utils/text_utils.dart';
import 'package:cliq_grid/cliq_grid.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flterm/flterm.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:forui_hooks/forui_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart' hide Router;

class const ColorSchemesSettingsPage({super.key}) extends AbstractSettingsPage {
  @override
  String get title => 'settings.color_schemes.title'.tr();

  @override
  Widget buildBody(BuildContext context, WidgetRef ref) {
    final breakpoint = useBreakpoint();
    final popoverController = useFPopoverController();

    final terminalThemes = ref.watch(terminalThemeProvider);
    final connections = ref.watch(connectionProvider);

    final terminalController = useMemoized(() => TerminalController());

    final defaultTerminalTypography = useStore(.defaultTerminalTypography);
    final defaultTerminalThemeId = useStore(.defaultTerminalThemeId);
    final terminalCursorShape = useStore(.terminalCursorShape);
    final terminalCursorBlinkInterval = useStore(.terminalCursorBlinkInterval);

    final subtitleStyle = context.theme.typography.body.xs.copyWith(
      color: context.theme.colors.mutedForeground,
      fontWeight: .normal,
    );

    getSelectedTheme() =>
        terminalThemes.findById(defaultTerminalThemeId.value)!;

    final terminalTheme = useMemoized(
      () {
        return getSelectedTheme()
            .toTerminalTheme(
              shape: terminalCursorShape.value,
              blinkInterval: Duration(
                milliseconds: terminalCursorBlinkInterval.value,
              ),
            )
            .copyWith(
              fontFamily: defaultTerminalTypography.value.fontFamily,
              fontSize: defaultTerminalTypography.value.fontSize.toDouble(),
            );
      },
      [
        terminalThemes,
        defaultTerminalThemeId.value,
        defaultTerminalTypography.value,
        terminalCursorShape.value,
        terminalCursorBlinkInterval.value,
      ],
    );

    useEffect(() {
      terminalController.write(utf8.encode(TerminalSettingsPage.sampleInput));
      return terminalController.dispose;
    }, [terminalController]);

    create() => Commons.showResponsiveSheet(
      (_) => const CreateOrEditTerminalThemeSheet.create(),
    );

    openBrowser() async {
      await showFDialog(
        context: context,
        builder: (_, style, animation) => ColorSchemeBrowserDialog(
          style: style,
          animation: animation,
          onImport: (colorScheme) async {
            final terminalThemeService = ref.read(terminalThemeServiceProvider);

            final doesExist = await terminalThemeService.doesExist(
              colorScheme: colorScheme,
            );

            if (doesExist) {
              await Commons.showToast(
                'settings.terminal.theme.already_exists'.tr(),
                prefix: const Icon(LucideIcons.messageCircleWarning),
              );
              return;
            }

            await terminalThemeService.createCustomTerminalTheme(colorScheme);
            await Commons.showToast(
              'settings.terminal.theme.import_success'.tr(),
              prefix: const Icon(LucideIcons.circleCheck),
            );
          },
        ),
      );
    }

    importFile() async {
      final opened = await openFile(
        acceptedTypeGroups: [Commons.getCustomTerminalThemeGroup(context)],
      );
      if (opened == null) return;

      try {
        await ref
            .read(terminalThemeProvider.notifier)
            .tryImportCustomTerminalTheme(opened);
      } on LocalizedException catch (e) {
        await Commons.showLocalizedException(e);
        return;
      }
      if (!context.mounted) return;

      showFToast(
        context: context,
        icon: const Icon(LucideIcons.circleCheck),
        title: Text('settings.terminal.theme.import_success'.tr()),
      );
    }

    getConnectionsWithOverrides() {
      hasThemeOverride(c) => c.terminalThemeOverride != null;
      hasTypographyOverride(c) => c.terminalTypographyOverride != null;

      final withOverrides = connections.entities
          .where((c) => hasThemeOverride(c) || hasTypographyOverride(c))
          .toList();
      return [
        for (final connection in withOverrides)
          FTile(
            prefix: ConnectionIcon.fromConnection(
              connection,
              borderRadius: 10,
              size: 16,
              padding: 8,
            ),
            suffix: CliqTooltip(
              text: Text('settings.terminal.theme.overrides_revert'.tr()),
              child: FButton.icon(
                onPress: () async {
                  await ref
                      .read(connectionProvider.notifier)
                      .resetOverrides(connection.id);
                },
                child: const Icon(LucideIcons.undo2),
              ),
            ),
            title: Text(connection.label),
            subtitle: Column(
              children: [
                if (hasThemeOverride(connection))
                  Row(
                    spacing: 4,
                    children: [
                      Icon(
                        LucideIcons.swatchBook,
                        size: subtitleStyle.fontSize,
                        color: subtitleStyle.color,
                      ),
                      Text(
                        connection.terminalThemeOverride!.name,
                        style: subtitleStyle,
                      ),
                    ],
                  ),
                if (hasTypographyOverride(connection))
                  Row(
                    spacing: 4,
                    children: [
                      Icon(
                        LucideIcons.baseline,
                        size: subtitleStyle.fontSize,
                        color: subtitleStyle.color,
                      ),
                      Text(
                        '${connection.terminalTypographyOverride!.fontFamily}, ${connection.terminalTypographyOverride!.fontSize}px',
                        style: subtitleStyle,
                      ),
                    ],
                  ),
              ],
            ),
          ),
      ];
    }

    return Column(
      spacing: 20,
      children: [
        Container(
          width: double.infinity,
          height: 200,
          padding: const .all(8),
          color: terminalTheme.background,
          child: IgnorePointer(
            child: TerminalView(
              controller: terminalController,
              theme: terminalTheme,
            ),
          ),
        ),
        FLabel(
          label: Row(
            mainAxisAlignment: .spaceBetween,
            crossAxisAlignment: .end,
            children: [
              Text('settings.terminal.default_color_scheme'.tr()),
              if (breakpoint > .md)
                Row(
                  children: [
                    FButton(
                      variant: .ghost,
                      prefix: const Icon(LucideIcons.plus),
                      onPress: create,
                      child: Text('settings.terminal.theme.add'.tr()),
                    ),
                    FButton(
                      variant: .ghost,
                      prefix: const Icon(LucideIcons.swatchBook),
                      onPress: openBrowser,
                      child: Text('settings.terminal.theme.browser'.tr()),
                    ),
                    FButton(
                      variant: .ghost,
                      prefix: const Icon(LucideIcons.folderOpen),
                      onPress: importFile,
                      child: Text('settings.terminal.theme.import'.tr()),
                    ),
                  ],
                )
              else
                FPopoverMenu.tiles(
                  arrow: .childCenter,
                  control: .managed(controller: popoverController),
                  menu: [
                    .group(
                      children: [
                        .tile(
                          title: Text('settings.terminal.theme.add'.tr()),
                          prefix: const Icon(LucideIcons.plus),
                          onPress: () async {
                            await popoverController.hide();
                            await create();
                          },
                        ),
                        .tile(
                          title: Text('settings.terminal.theme.browser'.tr()),
                          prefix: const Icon(LucideIcons.swatchBook),
                          onPress: () async {
                            await popoverController.hide();
                            await openBrowser();
                          },
                        ),
                        .tile(
                          title: Text('settings.terminal.theme.import'.tr()),
                          prefix: const Icon(LucideIcons.folderOpen),
                          onPress: () async {
                            await popoverController.hide();
                            await importFile();
                          },
                        ),
                      ],
                    ),
                  ],
                  builder: (_, controller, _) {
                    return FButton.icon(
                      variant: .ghost,
                      onPress: controller.toggle,
                      child: const Icon(LucideIcons.ellipsis),
                    );
                  },
                ),
            ],
          ),
          layout: .vertical,
          child: Column(
            spacing: 12,
            children: [
              for (final theme in [
                defaultTerminalColorTheme,
                ...terminalThemes.entities,
              ])
                TerminalThemeCard(
                  onTap: () => StoreKey.defaultTerminalThemeId.write(theme.id),
                  isSelected: defaultTerminalThemeId.value == theme.id,
                  theme: theme,
                  onEdit: () {
                    if (defaultTerminalThemeId.value == theme.id) {
                      defaultTerminalThemeId.value = theme.id;
                    }
                  },
                  onDelete: () {
                    if (defaultTerminalThemeId.value == theme.id) {
                      StoreKey.defaultTerminalThemeId.write(
                        defaultTerminalColorTheme.id,
                      );
                    }
                  },
                ),
            ],
          ),
        ),

        Builder(
          builder: (context) {
            final children = getConnectionsWithOverrides();
            if (children.isEmpty) {
              return const SizedBox.shrink();
            }

            return FTileGroup(
              label: Text('settings.terminal.theme.overrides'.tr()),
              description: Text.rich(
                TextSpan(
                  children: TextUtils.renderText(
                    context,
                    'settings.terminal.theme.overrides_description'.tr(),
                    style: subtitleStyle,
                  ),
                ),
              ),
              children: children,
            );
          },
        ),
      ],
    );
  }
}
