import 'dart:convert';

import 'package:cliq/modules/session/worker/local_pty_handle.dart';
import 'package:cliq/modules/settings/extension/custom_terminal_theme.extension.dart';
import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/modules/settings/provider/custom_terminal_theme.provider.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/hook/use_feature.dart';
import 'package:cliq/shared/provider/file_transfer.provider.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/ui/custom_toggle_tile.dart';
import 'package:cliq/shared/ui/terminal_font_family_select.dart';
import 'package:cliq/shared/ui/terminal_font_size_slider.dart';
import 'package:cliq/shared/utils/constants.dart';
import 'package:cliq/shared/utils/platform_utils.dart';
import 'package:cliq/shared/utils/text_utils.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flterm/flterm.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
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
    final localTerminal = useFeature(.localTerminal);

    final terminalThemes = ref.watch(terminalThemeProvider);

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
                enabled: localTerminal,
                title: Text('settings.terminal.local_shell.title'.tr()),
                subtitle: Text(
                  localTerminal
                      ? 'settings.terminal.local_shell.subtitle'.tr()
                      : 'settings.terminal.local_shell.sandboxed'.tr(),
                  overflow: .visible,
                ),
                prefix: const Icon(LucideIcons.squareTerminal),
                suffix: SizedBox(
                  width: 200,
                  child: FTextField(
                    control: .managed(controller: localShellController),
                    enabled: localTerminal,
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
