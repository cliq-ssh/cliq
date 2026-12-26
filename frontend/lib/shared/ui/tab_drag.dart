import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cliq/shared/model/tab.model.dart';
import 'package:cliq/shared/provider/tab_drag.provider.dart';
import 'package:cliq/shared/provider/window_scope.provider.dart';
import 'package:cliq/shared/ui/tab_pill.dart';
import 'package:cliq/shared/utils/build_metadata.dart';
import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Lets a [Tab] or a pane ([SplitPaneDragData]) be dragged by its [child] into
/// a [TabDropRegion] of any window, or out into a new one.
class const TabDragSource({
  super.key,
  required final Object data,
  required final Widget child,
}) extends ConsumerWidget {
  static const _maxPreviewWidth = 200.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!BuildMetadata.has(.multiWindow)) return child;

    return RepaintBoundary(
      child: GestureDetector(
        // scrolling with a trackpad is no drag
        supportedDevices: const {.mouse, .touch, .stylus},
        dragStartBehavior: .down,
        onPanStart: (details) {
          final scale = View.of(context).devicePixelRatio;
          final position = details.localPosition;
          unawaited(
            ref
                .read(tabDragProvider)
                .start(
                  windowId: ref.read(currentWindowIdProvider),
                  data: data,
                  image: _buildPreview(context, scale),
                  scale: scale,
                  hotspot: Offset(
                    min(position.dx, _maxPreviewWidth - 16),
                    position.dy,
                  ),
                ),
          );
        },
        child: child,
      ),
    );
  }

  /// The child as it is shown, on the background of the app and with the corners
  /// of a [TabPill].
  ui.Image _buildPreview(BuildContext context, double scale) {
    final boundary = context.findRenderObject()! as RenderRepaintBoundary;
    final size = Size(
      min(boundary.size.width, _maxPreviewWidth),
      boundary.size.height,
    );
    final cardDecoration =
        context.theme.cardStyle.decoration as ShapeDecoration;
    final borderRadius =
        cardDecoration.borderRadius?.subtract(const .all(.circular(4))) ??
        BorderRadius.zero;

    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..scale(scale)
      ..clipRRect(borderRadius.resolve(.ltr).toRRect(Offset.zero & size))
      ..drawColor(context.theme.colors.background, .srcOver)
      ..scale(1 / scale)
      ..drawImage(boundary.toImageSync(pixelRatio: scale), .zero, Paint());
    return recorder.endRecording().toImageSync(
      (size.width * scale).ceil(),
      (size.height * scale).ceil(),
    );
  }
}

/// A place a [TabDragSource] can be dropped, in any window.
class const TabDropRegion({
  super.key,

  /// Called while [data] is over the region, with the position in the window.
  /// Returns whether it can be dropped there.
  required final bool Function(Object data, Offset position) onMove,
  required final VoidCallback onLeave,

  /// Called after [onMove] returned true.
  required final void Function(Object data) onDrop,
  required final WidgetBuilder builder,
}) extends StatefulWidget {
  @override
  State<TabDropRegion> createState() => TabDropRegionState();
}

class TabDropRegionState extends State<TabDropRegion> {
  /// The region at [position] in the given view, if any.
  static TabDropRegionState? at(int viewId, Offset position) {
    final result = HitTestResult();
    RendererBinding.instance.hitTestInView(result, position, viewId);
    return result.path
        .map((entry) => entry.target)
        .whereType<RenderMetaData>()
        .map((target) => target.metaData)
        .whereType<TabDropRegionState>()
        .firstOrNull;
  }

  @override
  Widget build(BuildContext context) => MetaData(
    metaData: this,
    behavior: .translucent,
    child: Builder(builder: widget.builder),
  );
}
