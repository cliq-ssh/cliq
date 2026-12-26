import 'dart:convert';

import 'package:cliq/modules/connections/provider/connection.provider.dart';
import 'package:cliq/modules/connections/ui/connection_icon.dart';
import 'package:cliq/modules/session/worker/local_pty_handle.dart';
import 'package:cliq/modules/settings/extension/custom_terminal_theme.extension.dart';
import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/modules/settings/provider/custom_terminal_theme.provider.dart';
import 'package:cliq/modules/settings/provider/custom_terminal_theme_service.provider.dart';
import 'package:cliq/modules/settings/ui/color_scheme_browser_dialog.dart';
import 'package:cliq/modules/settings/ui/create_or_edit_terminal_theme_sheet.dart';
import 'package:cliq/modules/settings/ui/terminal_theme_card.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/model/localized_exception.dart';
import 'package:cliq/shared/provider/file_transfer.provider.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/ui/cliq_tooltip.dart';
import 'package:cliq/shared/ui/custom_toggle_tile.dart';
import 'package:cliq/shared/ui/terminal_font_family_select.dart';
import 'package:cliq/shared/ui/terminal_font_size_slider.dart';
import 'package:cliq/shared/utils/build_metadata.dart';
import 'package:cliq/shared/utils/commons.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:cliq/shared/utils/text_utils.dart';
import 'package:cliq_grid/cliq_grid.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flterm/flterm.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:forui_hooks/forui_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart' hide Router;

class const TerminalSettingsPage({super.key}) extends AbstractSettingsPage {
  static const String sampleInput =
      // git status
      '\x1b[1m\x1b[32muser@cliq\x1b[0m:\x1b[1m\x1b[34m~/projects/cliq\x1b[0m\$ git status\r\n'
      'On branch \x1b[36mmain\x1b[0m\r\n'
      'Changes not staged for commit:\r\n'
      '\t\x1b[31mmodified:   lib/main.dart\x1b[0m\r\n'
      '\t\x1b[31mdeleted:    lib/old_page.dart\x1b[0m\r\n'
      'Untracked files:\r\n'
      '\t\x1b[32mlib/new_page.dart\x1b[0m\r\n'
      // ls
      '\x1b[1m\x1b[32muser@cliq\x1b[0m:\x1b[1m\x1b[34m~/projects/cliq\x1b[0m\$ ls\r\n'
      '\x1b[1m\x1b[34massets\x1b[0m  \x1b[1m\x1b[34mlib\x1b[0m  '
      '\x1b[1m\x1b[32mbuild.sh\x1b[0m  \x1b[1m\x1b[36mlink\x1b[0m  '
      'README.md  \x1b[31mdump.tar.gz\x1b[0m\r\n'
      // log lines
      '\x1b[90m12:04:11\x1b[0m \x1b[32mINFO \x1b[0m Connected to 10.0.0.5\r\n'
      '\x1b[90m12:04:12\x1b[0m \x1b[33mWARN \x1b[0m Slow response (812ms)\r\n'
      '\x1b[90m12:04:13\x1b[0m \x1b[31mERROR\x1b[0m Connection reset by peer\r\n'
      // palette
      '\x1b[40m   \x1b[41m   \x1b[42m   \x1b[43m   '
      '\x1b[44m   \x1b[45m   \x1b[46m   \x1b[47m   \x1b[0m\r\n'
      '\x1b[100m   \x1b[101m   \x1b[102m   \x1b[103m   '
      '\x1b[104m   \x1b[105m   \x1b[106m   \x1b[107m   \x1b[0m\r\n'
      // trailing prompt so the cursor is visible
      '\x1b[1m\x1b[32muser@cliq\x1b[0m:\x1b[1m\x1b[34m~/projects/cliq\x1b[0m\$ ';

  @override
  String get title => 'settings.ssh_sftp.title'.tr();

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
    final terminalBellSound = useStore(.terminalBellSound);
    final terminalScrollbackSize = useStore(.sshScrollbackSize);
    final localShell = useStore(.localShell);

    final sftpShowHiddenFiles = useStore(.sftpShowHiddenFiles);
    final sftpLargeDownloadsWarning = useStore(.sftpLargeDownloadWarning);
    final sftpDirectoryNotEmptyWarning = useStore(
      .sftpDirectoryNotEmptyWarning,
    );

    final cursorBlinkIntervalController = useTextEditingController(
      text: terminalCursorBlinkInterval.value.toString(),
    );
    final localShellController = useTextEditingController(
      text: localShell.value ?? '',
    );
    final scrollbackSizeController = useTextEditingController(
      text: terminalScrollbackSize.value.toString(),
    );

    final subtitleStyle = context.theme.typography.body.xs.copyWith(
      color: context.theme.colors.mutedForeground,
      fontWeight: .normal,
    );

    final refreshTrigger = useState(0);
    final tempDirSizeFuture = useMemoized(
      () => ref.read(fileTransferProvider.notifier).readTempDirectorySize(),
      [refreshTrigger.value],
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
      terminalController.write(utf8.encode(sampleInput));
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

    onCursorBlinkIntervalSubmit(String value) {
      int amount = int.tryParse(value) ?? terminalCursorBlinkInterval.value;
      if (amount < Constants.cursorMinBlinkInterval) {
        amount = Constants.cursorMinBlinkInterval;
      }
      if (amount > Constants.cursorMaxBlinkInterval) {
        amount = Constants.cursorMaxBlinkInterval;
      }
      StoreKey.terminalCursorBlinkInterval.write(amount);
      cursorBlinkIntervalController.text = amount.toString();
    }

    onScrollbackSubmit(String value) {
      int amount = int.tryParse(value) ?? terminalScrollbackSize.value;

      if (amount < Constants.minScrollbackLines) {
        amount = Constants.minScrollbackLines;
      }
      if (amount > Constants.maxScrollbackLines) {
        amount = Constants.maxScrollbackLines;
      }
      StoreKey.sshScrollbackSize.write(amount);
      scrollbackSizeController.text = amount.toString();
    }

    onLocalShellSubmit(String value) {
      final shell = value.trim();
      // an empty value falls back to the system default shell
      if (shell.isEmpty) {
        StoreKey.localShell.delete();
      } else {
        StoreKey.localShell.write(shell);
      }
      localShellController.text = shell;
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
        TerminalFontSizeSlider(
          selectedFontSize: defaultTerminalTypography.value.fontSize,
          onEnd: (value) {
            StoreKey.defaultTerminalTypography.write(
              defaultTerminalTypography.value.copyWith(fontSize: value),
            );
          },
          isDefault: true,
        ),
        TerminalFontFamilySelect(
          selectedFontFamily: defaultTerminalTypography.value.fontFamily,
          onChange: (selected) {
            StoreKey.defaultTerminalTypography.write(
              defaultTerminalTypography.value.copyWith(fontFamily: selected),
            );
          },
          isDefault: true,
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

        FTileGroup(
          children: [
            .tile(
              title: Text('settings.terminal.scrollback.title'.tr()),
              subtitle: Text(
                'settings.terminal.scrollback.subtitle'.tr(),
                overflow: .visible,
              ),
              prefix: const Icon(LucideIcons.history),
              suffix: SizedBox(
                width: 150,
                child: FTextField(
                  control: .managed(controller: scrollbackSizeController),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onSubmit: onScrollbackSubmit,
                ),
              ),
            ),

            if (PlatformUtils.isDesktop)
              .tile(
                enabled: BuildMetadata.has(.localTerminal),
                title: Text('settings.terminal.local_shell.title'.tr()),
                subtitle: Text(
                  BuildMetadata.has(.localTerminal)
                      ? 'settings.terminal.local_shell.subtitle'.tr()
                      : 'settings.terminal.local_shell.sandboxed'.tr(),
                  overflow: .visible,
                ),
                prefix: const Icon(LucideIcons.squareTerminal),
                suffix: SizedBox(
                  width: 200,
                  child: FTextField(
                    control: .managed(controller: localShellController),
                    enabled: BuildMetadata.has(.localTerminal),
                    hint: LocalPtyHandle.defaultShell,
                    onSubmit: onLocalShellSubmit,
                  ),
                ),
              ),

            CustomToggleTile(
              title: 'settings.terminal.bell_sound.title',
              subtitle: 'settings.terminal.bell_sound.subtitle',
              prefix: const Icon(LucideIcons.bellRing),
              storeKey: .terminalBellSound,
              value: terminalBellSound.value,
            ),
          ],
        ),

        FTileGroup(
          children: [
            .selectMenu<CursorStyle>(
              title: Text('settings.terminal.cursor_shape.title'.tr()),
              prefix: const Icon(LucideIcons.textCursorInput),
              subtitle: Text('settings.terminal.cursor_shape.subtitle'.tr()),
              selectControl: .managedRadio(
                initial: terminalCursorShape.value,
                onChange: (value) =>
                    StoreKey.terminalCursorShape.write(value.first),
              ),
              detailsBuilder: (context, value, _) {
                if (value.isEmpty) return const SizedBox.shrink();
                return Text(
                  'settings.terminal.cursor_shapes.${value.first.name}'.tr(),
                );
              },
              menu: [
                for (CursorStyle t in CursorStyle.values) ...[
                  .tile(
                    title: Text(
                      'settings.terminal.cursor_shapes.${t.name}'.tr(),
                    ),
                    value: t,
                  ),
                ],
              ],
            ),

            .tile(
              title: Text('settings.terminal.cursor_blink_interval.title'.tr()),
              subtitle: Text(
                'settings.terminal.cursor_blink_interval.subtitle'.tr(),
                overflow: .visible,
              ),
              prefix: const Icon(LucideIcons.timer),
              suffix: SizedBox(
                width: 150,
                child: FTextField(
                  control: .managed(controller: cursorBlinkIntervalController),
                  onSubmit: onCursorBlinkIntervalSubmit,
                  keyboardType: .number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
              ),
            ),
          ],
        ),

        FTileGroup(
          label: Text('sftp.title'.tr()),
          children: [
            CustomToggleTile(
              title: 'settings.ssh_sftp.show_hidden_files.title',
              subtitle: 'settings.ssh_sftp.show_hidden_files.subtitle',
              prefix: const Icon(LucideIcons.fileSearchCorner),
              storeKey: .sftpShowHiddenFiles,
              value: sftpShowHiddenFiles.value,
            ),

            CustomToggleTile(
              title: 'settings.ssh_sftp.large_download_warning.title',
              subtitle: 'settings.ssh_sftp.large_download_warning.subtitle',
              subtitleArgs: [
                TextUtils.formatBytes(
                  Constants.largeFileSizeThreshold,
                  decimals: 0,
                )!,
              ],
              prefix: const Icon(LucideIcons.fileExclamationPoint),
              storeKey: .sftpLargeDownloadWarning,
              value: sftpLargeDownloadsWarning.value,
            ),

            CustomToggleTile(
              title: 'settings.ssh_sftp.directory_not_empty_warning.title',
              subtitle:
                  'settings.ssh_sftp.directory_not_empty_warning.subtitle',
              prefix: const Icon(LucideIcons.folders),
              storeKey: .sftpDirectoryNotEmptyWarning,
              value: sftpDirectoryNotEmptyWarning.value,
            ),

            .tile(
              title: Row(
                children: [
                  Row(
                    children: [
                      Text(
                        'settings.ssh_sftp.clear_temporary_files.title'.tr(),
                      ),
                      FutureBuilder(
                        future: tempDirSizeFuture,
                        builder: (context, snap) {
                          if (snap.hasData) {
                            final formatted = TextUtils.formatBytes(snap.data);
                            if (formatted != null) {
                              return Text(' ($formatted)');
                            }
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    ],
                  ),
                ],
              ),
              subtitle: Text(
                'settings.ssh_sftp.clear_temporary_files.subtitle'.tr(),
              ),
              prefix: const Icon(LucideIcons.brushCleaning),
              variant: .destructive,
              onPress: () async {
                await ref
                    .read(fileTransferProvider.notifier)
                    .clearTempDirectory();
                refreshTrigger.value++;
              },
            ),
          ],
        ),
      ],
    );
  }
}
