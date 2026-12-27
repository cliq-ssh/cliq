import 'dart:math';

import 'package:cliq/modules/connections/model/connection_full.model.dart';
import 'package:cliq/modules/connections/provider/connection.provider.dart';
import 'package:cliq/modules/connections/ui/connection_icon.dart';
import 'package:cliq/modules/session/model/session.model.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/modules/settings/model/keyboard_shortcut.model.dart';
import 'package:cliq/shared/hook/use_feature.dart';
import 'package:cliq/shared/provider/tab.provider.dart';
import 'package:cliq/shared/provider/window_scope.provider.dart';
import 'package:cliq/shared/ui/cliq_tooltip.dart';
import 'package:cliq/shared/ui/session_type_switch.dart';
import 'package:cliq/shared/ui/shortcut_info.dart';
import 'package:cliq/shared/utils/text_utils.dart';
import 'package:cliq_grid/cliq_grid.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

class const NewTabPage({super.key, required final String tabId})
    extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connections = ref.watch(connectionProvider);
    final filterController = useTextEditingController();
    final filterFocusNode = useFocusNode();
    final filterText = useListenableSelector(
      filterController,
      () => filterController.text,
    );
    final selectedIndex = useValueNotifier(0, [filterText]);
    useListenable(selectedIndex);

    // focus the filter whenever this tab is shown
    final windowId = ref.watch(currentWindowIdProvider);
    final isSelected =
        ref.watch(tabProvider).getSelectedTabIdByWindowId(windowId) == tabId;
    useEffect(() {
      if (!isSelected) return null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        filterFocusNode.requestFocus();
      });
      return null;
    }, [isSelected]);

    final sftp = useState(false);

    final localFiles = useFeature(.localFiles);
    final localTerminal = useFeature(.localTerminal);
    final keyboardShortcuts = useFeature(.keyboardShortcuts);
    final canOpenLocal = sftp.value ? localFiles : localTerminal;

    filter(String text) =>
        connections.entities.where((c) => TextUtils.matches(c, text)).toList();

    final localSubtitle = sftp.value
        ? 'tabs.local_files'
        : 'tabs.local_terminal';

    // matched like a connection, by its title and subtitle
    showLocal(String text) {
      return canOpenLocal &&
          [
            'tabs.local'.tr(),
            localSubtitle.tr(),
          ].any((f) => f.toLowerCase().contains(text.trim().toLowerCase()));
    }

    open(SshSession session) {
      ref.read(tabProvider.notifier).goSsh(tabId, session);
    }

    openLocal() {
      open(ref.read(sessionProvider.notifier).createLocal(files: sftp.value));
    }

    openConnection(ConnectionFull connection) => open(
      ref.read(sessionProvider.notifier).create(connection, sftp: sftp.value),
    );

    itemActions(String text) {
      return [
        if (showLocal(text)) openLocal,
        for (final connection in filter(text)) () => openConnection(connection),
      ];
    }

    // switching the session type can hide the last selected item
    selectedOf(int count) => min(selectedIndex.value, count - 1);

    moveSelection(int offset) {
      final count = itemActions(filterController.text).length;
      if (count == 0) return;
      selectedIndex.value = (selectedOf(count) + offset) % count;
    }

    toggleSessionType() => sftp.value = !sftp.value;

    buildNoMatch() {
      return Column(
        spacing: 8,
        children: [
          Text(
            'common.filters.no_match'.tr(),
            textAlign: TextAlign.center,
            style: context.theme.typography.body.md.copyWith(
              color: context.theme.colors.mutedForeground,
            ),
          ),
          Row(
            mainAxisSize: .min,
            children: [
              FButton(
                variant: .outline,
                onPress: filterController.clear,
                child: Text('common.filters.reset'.tr()),
              ),
            ],
          ),
        ],
      );
    }

    return CliqGridContainer(
      alignment: .topCenter,
      children: [
        CliqGridRow(
          children: [
            CliqGridColumn(
              child: Column(
                spacing: 20,
                children: [
                  Padding(
                    padding: const .only(top: 20),
                    child: IntrinsicHeight(
                      child: Row(
                        spacing: 8,
                        crossAxisAlignment: .stretch,
                        children: [
                          Expanded(
                            // switches the session type
                            child: CallbackShortcuts(
                              bindings: {
                                const SingleActivator(LogicalKeyboardKey.tab):
                                    toggleSessionType,
                                if (keyboardShortcuts) ...{
                                  const SingleActivator(.arrowUp): () =>
                                      moveSelection(-1),
                                  const SingleActivator(.arrowDown): () =>
                                      moveSelection(1),
                                },
                              },
                              child: FTextField(
                                control: .managed(controller: filterController),
                                focusNode: filterFocusNode,
                                hint: 'common.filter'.tr(),
                                autofocus: true,
                                onSubmit: (text) {
                                  final actions = itemActions(text);
                                  if (actions.isNotEmpty) {
                                    actions[selectedOf(actions.length)]();
                                  }
                                },
                                prefixBuilder: (_, _, _) => IconTheme(
                                  data: context
                                      .theme
                                      .textFieldStyles
                                      .md
                                      .iconStyle
                                      .base,
                                  child: const Padding(
                                    padding: .only(left: 8, right: 4),
                                    child: Icon(LucideIcons.search),
                                  ),
                                ),
                                clearable: (value) => value.text.isNotEmpty,
                              ),
                            ),
                          ),
                          CliqTooltip(
                            text: TextWithShortcutInfo(
                              'tabs.switch_session_type'.tr(),
                              shortcut: KeyboardShortcut(.tab),
                            ),
                            child: SessionTypeSwitch(
                              sftp: sftp.value,
                              onChanged: (value) => sftp.value = value,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: filterController,
                    builder: (context, value, _) {
                      final filtered = filter(value.text);
                      final isLocalShown = showLocal(value.text);
                      final firstConnection = isLocalShown ? 1 : 0;
                      final selected = selectedOf(
                        firstConnection + filtered.length,
                      );
                      isItemSelected(int index) =>
                          keyboardShortcuts && index == selected;

                      final typeIcon = Icon(
                        sftp.value ? LucideIcons.folder : LucideIcons.terminal,
                      );

                      buildSuffix({required bool isSelected}) => Row(
                        mainAxisSize: .min,
                        spacing: 8,
                        children: [
                          if (isSelected)
                            ShortcutInfo(shortcut: KeyboardShortcut(.enter)),
                          typeIcon,
                        ],
                      );

                      return Column(
                        spacing: 20,
                        children: [
                          if (isLocalShown || filtered.isNotEmpty)
                            FTileGroup(
                              style: .delta(
                                tileStyles: .delta([
                                  .all(
                                    .delta(
                                      contentDecoration: .delta([
                                        .exact(
                                          {.selected},
                                          .shapeDelta(
                                            color:
                                                context.theme.colors.secondary,
                                          ),
                                        ),
                                      ]),
                                    ),
                                  ),
                                ]),
                              ),
                              children: [
                                if (isLocalShown)
                                  .tile(
                                    selected: isItemSelected(0),
                                    prefix: ConnectionIcon.local(
                                      icon: sftp.value
                                          ? LucideIcons.folder
                                          : LucideIcons.terminal,
                                      size: 20,
                                      padding: 8,
                                      borderRadius: 12,
                                    ),
                                    suffix: buildSuffix(
                                      isSelected: isItemSelected(0),
                                    ),
                                    title: Text('tabs.local'.tr()),
                                    subtitle: Text(localSubtitle.tr()),
                                    onPress: openLocal,
                                  ),
                                for (final (index, connection)
                                    in filtered.indexed)
                                  .tile(
                                    selected: isItemSelected(
                                      firstConnection + index,
                                    ),
                                    prefix: ConnectionIcon.fromConnection(
                                      connection,
                                      size: 20,
                                      padding: 8,
                                      borderRadius: 12,
                                    ),
                                    suffix: buildSuffix(
                                      isSelected: isItemSelected(
                                        firstConnection + index,
                                      ),
                                    ),
                                    title: Text(connection.label),
                                    subtitle: Text(
                                      connection.effectiveUsername ??
                                          connection.addressAndPort,
                                    ),
                                    onPress: () => openConnection(connection),
                                  ),
                              ],
                            ),
                          if (!isLocalShown &&
                              filtered.isEmpty &&
                              value.text.isNotEmpty)
                            buildNoMatch(),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
