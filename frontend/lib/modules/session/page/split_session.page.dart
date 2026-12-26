import 'package:cliq/modules/session/page/sftp_session.page.dart';
import 'package:cliq/modules/session/page/ssh_session.page.dart';
import 'package:cliq/modules/session/provider/session.provider.dart';
import 'package:cliq/modules/session/ui/session_pane_header.dart';
import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// The sessions of a [Tab], next to each other once another tab was dropped in.
class const SplitSessionPage({super.key, required final Tab tab})
    extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = tab.split;
    if (controller == null) return const SizedBox.shrink();

    final colors = context.theme.colors;

    return SplitView<String>(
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
        _ => null,
      },
      // replacing a session would close it, only swapping is fine
      canDrop: (target, item, zone) =>
          zone != .center || controller.contains(item),
    );
  }
}
