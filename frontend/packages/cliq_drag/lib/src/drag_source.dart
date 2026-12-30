import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:cliq_drag/src/drag_controller.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lets [data] be dragged by its [child] into a [DropRegion] of any window, or
/// out into a new one.
///
/// The preview is the child as it is shown, at most [maxPreviewWidth] wide, on
/// [previewBackground] and clipped to [previewBorderRadius].
class const DragSource({
  super.key,
  required final DragController controller,
  required final Object data,
  required final Widget child,
  final bool enabled = true,
  final double maxPreviewWidth = 200,
  final Color? previewBackground,
  final BorderRadiusGeometry previewBorderRadius = BorderRadius.zero,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;

    return RepaintBoundary(
      child: GestureDetector(
        // scrolling with a trackpad is no drag
        supportedDevices: const {.mouse, .touch, .stylus},
        dragStartBehavior: .down,
        onPanStart: (details) {
          final view = View.of(context);
          final scale = view.devicePixelRatio;
          final position = details.localPosition;
          unawaited(
            controller.start(
              viewId: view.viewId,
              data: data,
              image: _buildPreview(context, scale),
              scale: scale,
              hotspot: Offset(
                min(position.dx, maxPreviewWidth - 16),
                position.dy,
              ),
            ),
          );
        },
        child: child,
      ),
    );
  }

  ui.Image _buildPreview(BuildContext context, double scale) {
    final boundary = context.findRenderObject()! as RenderRepaintBoundary;
    final size = Size(
      min(boundary.size.width, maxPreviewWidth),
      boundary.size.height,
    );

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(scale)
      ..clipRRect(
        previewBorderRadius
            .resolve(Directionality.maybeOf(context) ?? .ltr)
            .toRRect(Offset.zero & size),
      );
    if (previewBackground case final background?) {
      canvas.drawColor(background, .srcOver);
    }
    canvas
      ..scale(1 / scale)
      ..drawImage(boundary.toImageSync(pixelRatio: scale), .zero, Paint());
    return recorder.endRecording().toImageSync(
      (size.width * scale).ceil(),
      (size.height * scale).ceil(),
    );
  }
}
