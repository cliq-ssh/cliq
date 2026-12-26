import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/provider/tab_drag.provider.dart';
import 'package:cliq/shared/ui/tab_pill.dart';
import 'package:cliq/shared/utils/build_metadata.dart';
import 'package:cliq_drag/cliq_drag.dart';
import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Lets a [Tab] or a pane ([SplitPaneDragData]) be dragged by its [child] into
/// a [DropRegion] of any window, or out into a new one.
///
/// The preview has the background of the app and the corners of a [TabPill].
class const TabDragSource({
  super.key,
  required final Object data,
  required final Widget child,
}) extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!BuildMetadata.has(.multiWindow)) return child;
    final cardDecoration =
        context.theme.cardStyle.decoration as ShapeDecoration;

    return DragSource(
      controller: ref.watch(tabDragProvider),
      data: data,
      previewBackground: context.theme.colors.background,
      previewBorderRadius:
          cardDecoration.borderRadius?.subtract(const .all(.circular(4))) ??
          BorderRadius.zero,
      child: child,
    );
  }
}
