import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cliq/main.dart';
import 'package:cliq/shared/ui/tab_drag.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:multiview_desktop/multiview_desktop.dart';

final tabDragProvider = Provider((_) => TabDragController());

/// Drags a tab or pane between windows, or out into a new one.
///
/// On Linux this is a native drag, see linux/runner/tab_drag.cc. Elsewhere the
/// pointer is followed from here, with the preview in a window of its own.
class TabDragController {
  static const _channel = MethodChannel('sh.cliq.cliq/tab_drag');

  _TabDrag? _drag;

  new() {
    if (Platform.isLinux) _channel.setMethodCallHandler(_onNativeEvent);
  }

  /// Starts to drag [data] out of the given window, shown as [image] and held
  /// at [hotspot].
  Future<void> start({
    required int windowId,
    required Object data,
    required ui.Image image,
    required double scale,
    required Offset hotspot,
  }) async {
    if (_drag != null) return;
    final drag = _drag = _TabDrag(windowId, data, hotspot);

    if (!Platform.isLinux) {
      GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointerEvent);
      HardwareKeyboard.instance.addHandler(_onKeyEvent);
      drag.preview = _openAt(MultiViewDesktop.screen.cursorPoint() - hotspot, (
        windowId,
      ) {
        drag.previewId = windowId;
        return RawImage(image: image, scale: scale, fit: .none);
      }, size: Size(image.width / scale, image.height / scale));
      return;
    }

    final pixels = await image.toByteData(format: .rawStraightRgba);
    final started = await _channel.invokeMethod<bool>('start', {
      'pixels': pixels!.buffer.asUint8List(),
      'width': image.width,
      'height': image.height,
      'x': (hotspot.dx * scale).round(),
      'y': (hotspot.dy * scale).round(),
    });
    if (started != true) _drag = null;
  }

  Future<void> _onNativeEvent(MethodCall call) async {
    if (_drag == null) return;
    switch (call.method) {
      case 'move' || 'drop':
        final args = call.arguments as Map;
        _hover(args['view'] as int, Offset(args['x'], args['y']));
        if (call.method == 'drop') await _end();
      case 'leave':
        _hover(null, .zero);
      case 'end':
        await _end(cancelled: call.arguments as bool);
    }
  }

  void _onPointerEvent(PointerEvent event) {
    if (event is PointerMoveEvent) _followPointer();
    if (event is PointerUpEvent) unawaited(_end());
    if (event is PointerCancelEvent) unawaited(_end(cancelled: true));
  }

  bool _onKeyEvent(KeyEvent event) {
    if (event.logicalKey != .escape) return false;
    unawaited(_end(cancelled: true));
    return true;
  }

  /// Moves the preview to the pointer and finds the window below it.
  void _followPointer() {
    final drag = _drag!;
    final pointer = MultiViewDesktop.screen.cursorPoint();
    if (drag.previewId case final id?) {
      MultiViewDesktop.fromId(id).setPosition(pointer - drag.hotspot);
    }

    // the window it was dragged out of is in front of the others
    for (final id in {drag.windowId, ...MultiViewDesktop.allWindowViewIds}) {
      if (id == drag.previewId) continue;
      final window = MultiViewDesktop.fromId(id);
      final bounds = window.getBounds();
      if (!window.isMinimized() && bounds.contains(pointer)) {
        return _hover(window.internalViewId, pointer - bounds.topLeft);
      }
    }
    _hover(null, .zero);
  }

  void _hover(int? viewId, Offset position) {
    final drag = _drag!;
    final region = viewId == null
        ? null
        : TabDropRegionState.at(viewId, position);
    if (drag.region != region) drag.leave();
    drag.region = region;
    drag.canDrop = region?.widget.onMove(drag.data, position) ?? false;
  }

  Future<void> _end({bool cancelled = false}) async {
    final drag = _drag!;
    _drag = null;
    if (!Platform.isLinux) {
      GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointerEvent);
      HardwareKeyboard.instance.removeHandler(_onKeyEvent);
      unawaited(
        drag.preview?.then((id) => MultiViewDesktop.fromId(id).closeWindow()),
      );
    }

    final region = drag.region;
    if (!cancelled && drag.canDrop && region!.mounted) {
      region.widget.onDrop(drag.data);
      return MultiViewDesktop.of(region.context).focus();
    }
    drag.leave();
    if (!cancelled) await _openWindow(drag);
  }

  /// Opens a window at the pointer and drops the tab into its tab bar.
  Future<void> _openWindow(_TabDrag drag) async {
    final position = MultiViewDesktop.screen.cursorPoint() - drag.hotspot;
    final windowId = await _openAt(position, windowRoot);

    final viewId = MultiViewDesktop.fromId(windowId).internalViewId;
    TabDropRegionState.at(viewId, const Offset(1, 1))?.widget
      ?..onMove(drag.data, .zero)
      ..onDrop(drag.data);
  }

  Future<int> _openAt(
    Offset position,
    Widget Function(int windowId) root, {
    Size? size,
  }) {
    var isPositioned = false;
    return openWindow(
      (_, windowId) {
        if (!isPositioned) {
          isPositioned = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            MultiViewDesktop.fromId(windowId)
              ..setPosition(position)
              ..completeShow();
          });
        }
        return root(windowId);
      },
      options: WindowOptions(size: size, minimumSize: size, showOnInit: false),
    );
  }
}

class _TabDrag(final int windowId, final Object data, final Offset hotspot) {
  /// The region below the pointer.
  TabDropRegionState? region;
  bool canDrop = false;

  /// The window of the preview, completes once it is shown.
  Future<int>? preview;
  int? previewId;

  void leave() {
    if (region?.mounted ?? false) region!.widget.onLeave();
  }
}
