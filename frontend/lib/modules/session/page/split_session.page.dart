import 'package:cliq/modules/session/page/sftp_session.page.dart';
import 'package:cliq/modules/session/page/ssh_session.page.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/modules/session/ui/session_pane_header.dart';
import 'package:cliq/shared/hook/use_feature.dart';
import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/ui/tab_drag.dart';
import 'package:cliq_drag/cliq_drag.dart';
import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The sessions of a [Tab], next to each other once another tab was dropped in.
class const SplitSessionPage({super.key, required final Tab tab})
    extends HookConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final splitKey = useMemoized(GlobalKey<SplitViewState<String>>.new);
    final controller = tab.split;
    if (controller == null) return const SizedBox.shrink();

    final colors = context.theme.colors;
    // panes are dragged natively, between windows
    final multiWindow = useFeature(.multiWindow);

    final splitView = SplitView<String>(
      key: splitKey,
      controller: controller,
      style: SplitViewStyle(
        headerHeight: 30,
        dividerColor: colors.border,
        activeDividerColor: colors.primary,
        focusedBorderColor: colors.primary.withValues(alpha: 0.5),
        dropOverlayColor: colors.primary.withValues(alpha: 0.15),
      ),
      itemBuilder: (context, sessionId) {
        final session = ref.read(sessionProvider.notifier).findById(sessionId);
        return session?.type.isFiles ?? false
            ? SftpSessionPage(tab: tab, sessionId: sessionId)
            : SshSessionPage(tab: tab, sessionId: sessionId);
      },
      headerBuilder: (context, sessionId, isFocused) => SessionPaneHeader(
        tab: tab,
        sessionId: sessionId,
        isFocused: isFocused,
      ),
      itemFromDragData: (data) => switch (data) {
        Tab(:final id, :final sessionId?, isSplit: false) when id != tab.id =>
          sessionId,
        // a pane of another tab
        SplitPaneDragData<String>(:final item) => item,
        _ => null,
      },
      // a Draggable of this window otherwise
      dragBuilder: multiWindow
          ? (data, header) => TabDragSource(data: data, child: header)
          : null,
      // replacing a session would close it, only swapping is fine
      canDrop: (target, item, zone) =>
          zone != .center || controller.contains(item),
    );

    // the split view takes the drags of this window itself
    if (!multiWindow) return splitView;

    return DropRegion(
      onMove: (data, position) =>
          splitKey.currentState?.dragOver(data, position) ?? false,
      onLeave: () => splitKey.currentState?.dragLeave(),
      onDrop: (data) => splitKey.currentState?.drop(data),
      builder: (_) => splitView,
    );
  }
}
