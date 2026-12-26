import 'package:cliq/main.dart';
import 'package:cliq_drag/cliq_drag.dart';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:multiview_desktop/multiview_desktop.dart';

/// Drags a tab or pane between windows, or out into a new one.
final tabDragProvider = Provider((ref) {
  final controller = DragController(
    onDropOutside: (_, hotspot) =>
        _openWindowAt(MultiViewDesktop.screen.cursorPoint() - hotspot),
    onDropped: (context) => MultiViewDesktop.of(context).focus(),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

/// Opens a window with its top left at [position], and returns its view.
Future<int> _openWindowAt(Offset position) async {
  var isPositioned = false;
  final windowId = await openWindow((_, windowId) {
    if (!isPositioned) {
      isPositioned = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        MultiViewDesktop.fromId(windowId)
          ..setPosition(position)
          ..completeShow();
      });
    }
    return windowRoot(windowId);
  }, options: const WindowOptions(showOnInit: false));
  return MultiViewDesktop.fromId(windowId).internalViewId;
}
