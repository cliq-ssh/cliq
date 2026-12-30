import 'package:cliq/modules/settings/model/keyboard_shortcut.model.dart';
import 'package:cliq/modules/settings/model/keyboard_shortcuts.model.dart';
import 'package:cliq/modules/settings/page/abstract_settings_page.dart';
import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/hook/use_feature.dart';
import 'package:cliq/shared/provider/store.provider.dart';
import 'package:cliq/shared/ui/cliq_tooltip.dart';
import 'package:cliq/shared/ui/shortcut_info.dart';
import 'package:cliq_grid/cliq_grid.dart';
import 'package:cupertino_ui/cupertino_ui.dart' hide Router;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:forui_hooks/forui_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

class const ShortcutsSettingsPage({super.key}) extends AbstractSettingsPage {
  @override
  String get title => 'shortcuts.title'.tr();

  @override
  Widget buildBodyWrapper(BuildContext context, WidgetRef ref, Widget body) {
    return SingleChildScrollView(
      child: CliqGridContainer(
        children: [Padding(padding: const .only(bottom: 32), child: body)],
      ),
    );
  }

  @override
  Widget buildBody(BuildContext context, WidgetRef ref) {
    final shortcuts = useStore(.shortcuts);
    final multiWindow = useFeature(.multiWindow);
    final splitView = useFeature(.splitView);

    final filterController = useTextEditingController();
    final filterText = useValueListenable(filterController).text
        .trim()
        .toLowerCase();
    final popoverController = useFPopoverController();

    // the type of shortcut currently being recorded, or null if not recording
    final recording = useState<KeyboardShortcutType?>(null);
    // the current reported value of the recording
    final currentRecording = useState<(KeyboardShortcut, String?)?>(null);

    useEffect(() {
      if (recording.value == null) return null;

      bool handler(KeyEvent event) {
        if (event is! KeyDownEvent || event.character?.length != 1) {
          return false;
        }

        final modifiers = <LogicalKeyboardKey>{
          if (HardwareKeyboard.instance.isControlPressed) .control,
          if (HardwareKeyboard.instance.isShiftPressed) .shift,
          if (HardwareKeyboard.instance.isAltPressed) .alt,
          if (HardwareKeyboard.instance.isMetaPressed) .meta,
        };

        if (modifiers.isEmpty) return false; // require at least one modifier

        final shortcut = KeyboardShortcut(
          event.logicalKey,
          modifiers: modifiers,
        );
        currentRecording.value = (shortcut, event.character);
        return true;
      }

      HardwareKeyboard.instance.addHandler(handler);
      return () => HardwareKeyboard.instance.removeHandler(handler);
    }, [recording.value]);

    applyKeyboardShortcutsSet(KeyboardShortcuts shortcuts) async {
      await popoverController.hide();
      StoreKey.shortcuts.write(shortcuts);
      recording.value = null;
      currentRecording.value = null;
    }

    // shortcuts missing in the store fall back to the platform defaults
    final effectiveShortcuts = KeyboardShortcuts.merge(
      .platformDefaults,
      shortcuts.value,
    ).shortcuts;

    buildShortcutTile({required KeyboardShortcutType type}) {
      final shortcut = effectiveShortcuts[type];

      record() {
        recording.value = type;
        currentRecording.value = null;
      }

      save() {
        if (recording.value == null || currentRecording.value == null) {
          recording.value = null;
          currentRecording.value = null;
          return;
        }

        // save to store
        StoreKey.shortcuts.write(
          shortcuts.value.copyWith(
            shortcuts: {
              ...shortcuts.value.shortcuts,
              recording.value!: currentRecording.value!.$1,
            },
          ),
        );

        recording.value = null;
        currentRecording.value = null;
      }

      delete() {
        final copy = {...shortcuts.value.shortcuts, type: null};
        StoreKey.shortcuts.write(shortcuts.value.copyWith(shortcuts: copy));
        recording.value = null;
        currentRecording.value = null;
      }

      buildShortcutPreview() {
        if (recording.value == type && currentRecording.value != null) {
          return ShortcutInfo(shortcut: currentRecording.value!.$1, size: 24);
        }

        if (shortcut == null) {
          return FButton(
            size: .xs,
            variant: .outline,
            onPress: record,
            child: Text('shortcuts.not_set'.tr()),
          );
        }

        return CliqTooltip(
          text: Text('shortcuts.right_click_to_unset'.tr()),
          child: FTappable(
            onPress: record,
            onSecondaryPress: delete,
            child: ShortcutInfo(shortcut: shortcut, size: 24),
          ),
        );
      }

      final duplicates = effectiveShortcuts.entries
          .where(
            (e) =>
                shortcut != null &&
                e.key != type &&
                e.value == shortcut &&
                type.canConflictWith(e.key),
          )
          .toList();

      return FTile(
        title: Text(type.getDisplayName()),
        subtitle: duplicates.isNotEmpty
            ? Text(
                'shortcuts.conflicts'.plural(
                  duplicates.length,
                  namedArgs: {
                    'count': duplicates.length.toString(),
                    'shortcuts': duplicates
                        .map((e) => e.key.getDisplayName())
                        .join(', '),
                  },
                  name: 'amount',
                ),
                style: context.theme.typography.body.xs.copyWith(
                  color: context.theme.colors.error,
                ),
              )
            : null,
        suffix: Row(
          spacing: 8,
          mainAxisSize: .min,
          children: [
            buildShortcutPreview(),
            if (recording.value == type)
              FButton.icon(
                variant: .primary,
                onPress: save,
                size: .xs,
                child: const Icon(LucideIcons.check),
              ),
          ],
        ),
      );
    }

    bool matchesFilter(KeyboardShortcutType type) {
      // there's no window to act on without multiple windows
      if (!multiWindow && (type == .newWindow || type == .closeWindow)) {
        return false;
      }
      if (!splitView && type.group == .panes) return false;
      if (filterText.isEmpty) return true;

      return type.getDisplayName().toLowerCase().contains(filterText) ||
          type.group.getDisplayName().toLowerCase().contains(filterText);
    }

    final filteredGroups = [
      for (final group in KeyboardShortcutTypeGroup.values)
        (group, group.children.where(matchesFilter).toList()),
    ].where((entry) => entry.$2.isNotEmpty).toList();

    return CliqGridRow(
      children: [
        CliqGridColumn(
          sizes: const {.sm: 8, .md: 6, .lg: 4},
          child: Padding(
            padding: const .only(bottom: 16),
            child: FTextField(
              control: .managed(controller: filterController),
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
          ),
        ),
        CliqGridColumn(
          sizes: const {.sm: 4, .md: 6, .lg: 8},
          child: Row(
            mainAxisAlignment: .end,
            children: [
              FPopoverMenu(
                arrow: .childCenter,
                control: .managed(controller: popoverController),
                menu: [
                  .group(
                    children: [
                      .item(
                        prefix: const Icon(LucideIcons.listRestart),
                        title: Text('shortcuts.presets_apply.macos'.tr()),
                        onPress: () =>
                            applyKeyboardShortcutsSet(defaultMacShortcuts),
                      ),
                      .item(
                        prefix: const Icon(LucideIcons.listRestart),
                        title: Text('shortcuts.presets_apply.pc'.tr()),
                        onPress: () =>
                            applyKeyboardShortcutsSet(defaultShortcuts),
                      ),
                    ],
                  ),
                ],
                builder: (_, controller, _) => FButton.icon(
                  variant: .outline,
                  onPress: controller.toggle,
                  child: const Icon(LucideIcons.ellipsis),
                ),
              ),
            ],
          ),
        ),
        CliqGridColumn(
          child: Column(
            spacing: 16,
            children: [
              if (filteredGroups.isEmpty)
                Text(
                  'common.filters.no_match'.tr(),
                  textAlign: TextAlign.center,
                  style: context.theme.typography.body.md.copyWith(
                    color: context.theme.colors.mutedForeground,
                  ),
                ),
              for (final (group, types) in filteredGroups)
                FTileGroup(
                  label: Text(group.getDisplayName()),
                  children: [
                    for (final type in types) buildShortcutTile(type: type),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
