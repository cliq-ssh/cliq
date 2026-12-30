import 'package:cliq/modules/connections/ui/connection_icon.dart';
import 'package:cliq/modules/session/hook/use_ssh_session.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/shared/hook/use_navigation_theme.dart';
import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/provider/tab.provider.dart';
import 'package:cliq/shared/ui/navigation/navigation_shell.dart';
import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:forui_hooks/forui_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// The header of a session in a split view, the pane is dragged by it.
/// Right click opens the same kind of menu as a tab has.
class const SessionPaneHeader({
  super.key,
  required final Tab tab,
  required final String sessionId,
  required final bool isFocused,
}) extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = useSshSession(ref, sessionId);
    final popoverController = useFPopoverController();
    final contextMenuController = useFPopoverController();
    final renameFocusNode = useFocusNode();
    final renameController = useTextEditingController();
    final isRenaming = useState(false);
    // colored like the navigation header, e.g. with the terminal theme
    final (headerColor, headerTheme) = useNavigationTheme(ref, session);

    if (session == null) return const SizedBox.shrink();

    final colors = headerTheme.colors;
    final textStyle = headerTheme.typography.body.sm.copyWith(
      color: isFocused ? colors.foreground : colors.mutedForeground,
    );
    final label = (session.customLabel?.isNotEmpty ?? false)
        ? session.customLabel!
        : session.connection?.label ??
              (session.type == .localFiles
                      ? 'tabs.local_files'
                      : 'tabs.local_terminal')
                  .tr(context: context);

    close() {
      popoverController.hide();
      contextMenuController.hide();
      ref.read(tabProvider.notifier).closeSession(sessionId);
    }

    rename() {
      popoverController.hide();
      contextMenuController.hide();
      renameController.text = label;
      isRenaming.value = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        renameFocusNode.requestFocus();
      });
    }

    renameComplete() {
      ref
          .read(sessionProvider.notifier)
          .rename(sessionId, renameController.text.trim());
      isRenaming.value = false;
    }

    openInNewTab() {
      popoverController.hide();
      contextMenuController.hide();
      ref
          .read(tabProvider.notifier)
          .openPaneInNewTab(
            NavigationShell.of(context),
            SplitPaneDragData(tab.split!, sessionId),
          );
    }

    buildEditableText() {
      final textFieldStyle = headerTheme.textFieldStyles.sm;
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(.enter): renameComplete,
          const SingleActivator(.numpadEnter): renameComplete,
          const SingleActivator(.escape): () => isRenaming.value = false,
        },
        child: EditableText(
          inputFormatters: [LengthLimitingTextInputFormatter(32)],
          controller: renameController,
          focusNode: renameFocusNode,
          style: textStyle,
          cursorColor: textFieldStyle.cursorColor,
          backgroundCursorColor: colors.background,
          selectionColor: DefaultSelectionStyle.of(context).selectionColor,
          selectAllOnFocus: true,
          // the Done key of soft keyboards, Enter is handled above
          onSubmitted: (_) => renameComplete(),
          keyboardAppearance: colors.brightness,
          onTapOutside: (_) => isRenaming.value = false,
        ),
      );
    }

    // shown on right click and by the dot menu, grouped like the tab menu
    final menu = <FItemGroupMixin>[
      .group(
        children: [
          .item(title: Text('tabs.rename_pane'.tr()), onPress: rename),
          .item(
            title: Text('tabs.open_in_new_tab'.tr()),
            onPress: openInNewTab,
          ),
        ],
      ),
      .group(
        children: [.item(title: Text('tabs.close_pane'.tr()), onPress: close)],
      ),
    ];

    buildDotMenu() {
      return FPopoverMenu(
        control: .managed(controller: popoverController),
        menu: menu,
        builder: (_, controller, _) => FButton.icon(
          size: .xs,
          variant: .ghost,
          onPress: controller.toggle,
          child: const Icon(LucideIcons.ellipsis),
        ),
      );
    }

    return FTheme(
      data: headerTheme,
      child: FContextMenu(
        control: .managed(controller: contextMenuController),
        menu: menu,
        builder: (context, _, _) => GestureDetector(
          onTertiaryTapUp: (_) => close(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: headerColor ?? colors.background,
              border: Border(bottom: BorderSide(color: colors.border)),
            ),
            child: Padding(
              padding: const .only(left: 8, right: 2),
              child: Row(
                spacing: 8,
                children: [
                  if (session.connection case final connection?)
                    ConnectionIcon.fromConnection(connection, size: 12)
                  else
                    ConnectionIcon.local(
                      icon: session.type == .localFiles
                          ? LucideIcons.folder
                          : LucideIcons.terminal,
                      size: 12,
                    ),
                  Expanded(
                    child: isRenaming.value
                        ? buildEditableText()
                        : Text(
                            label,
                            maxLines: 1,
                            softWrap: false,
                            overflow: .ellipsis,
                            style: textStyle,
                          ),
                  ),
                  buildDotMenu(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
