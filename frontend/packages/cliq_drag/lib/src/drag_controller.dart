import 'dart:async';
import 'dart:ui' as ui;

import 'package:cliq_drag/src/drop_region.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Drags data between windows as a native drag, into a [DropRegion] of any
/// window, or out into a new one.
class DragController {
  static const defaultChannel = MethodChannel('sh.cliq.cliq_drag');

  final MethodChannel channel;

  /// Called when the data was dropped outside of any window, or into one but
  /// not onto a region that accepts it. Opens a window at the pointer, which is
  /// at [hotspot] of the preview, and returns the id of its view.
  final Future<int?> Function(Object data, Offset hotspot) onDropOutside;

  /// Called after the data was dropped into a region, with its context.
  final void Function(BuildContext context)? onDropped;

  _Drag? _drag;

  DragController({
    required this.onDropOutside,
    this.onDropped,
    this.channel = defaultChannel,
  }) {
    channel.setMethodCallHandler(_onNativeEvent);
  }

  /// Whether the platform supports native drags.
  static bool get isSupported =>
      !kIsWeb &&
      const {
        TargetPlatform.linux,
        TargetPlatform.macOS,
        TargetPlatform.windows,
      }.contains(defaultTargetPlatform);

  bool get isDragging => _drag != null;

  void dispose() => channel.setMethodCallHandler(null);

  /// Starts to drag [data] out of the given view while the pointer is held,
  /// shown as [image] with the given [scale] and held at [hotspot].
  Future<void> start({
    required int viewId,
    required Object data,
    required ui.Image image,
    required double scale,
    required Offset hotspot,
  }) async {
    if (_drag != null || !isSupported) return;
    _drag = _Drag(data, hotspot);

    final pixels = await image.toByteData(format: .rawStraightRgba);
    final started = await channel.invokeMethod<bool>('start', {
      'view': viewId,
      'pixels': pixels!.buffer.asUint8List(),
      'width': image.width,
      'height': image.height,
      'x': (hotspot.dx * scale).round(),
      'y': (hotspot.dy * scale).round(),
      // the platforms that cannot list the views of the app themselves
      'views': [
        for (final view in WidgetsBinding.instance.platformDispatcher.views)
          view.viewId,
      ],
    });
    if (started != true) _drag = null;
  }

  Future<void> _onNativeEvent(MethodCall call) async {
    if (_drag == null) return;
    switch (call.method) {
      case 'move' || 'drop':
        final args = call.arguments as Map;
        _hover(
          args['view'] as int,
          Offset((args['x'] as num).toDouble(), (args['y'] as num).toDouble()),
        );
        if (call.method == 'drop') await _end();
      case 'leave':
        _hover(null, .zero);
      case 'end':
        await _end(cancelled: call.arguments as bool);
    }
  }

  void _hover(int? viewId, Offset position) {
    final drag = _drag!;
    final region = viewId == null ? null : DropRegionState.at(viewId, position);
    if (drag.region != region) drag.leave();
    drag.region = region;
    drag.canDrop = region?.widget.onMove(drag.data, position) ?? false;
  }

  Future<void> _end({bool cancelled = false}) async {
    final drag = _drag!;
    _drag = null;

    final region = drag.region;
    if (!cancelled && drag.canDrop && region!.mounted) {
      region.widget.onDrop(drag.data);
      return onDropped?.call(region.context);
    }
    drag.leave();
    if (!cancelled) await _dropOutside(drag);
  }

  /// Opens a window and drops the data into the region at its top left.
  Future<void> _dropOutside(_Drag drag) async {
    final viewId = await onDropOutside(drag.data, drag.hotspot);
    if (viewId == null) return;
    DropRegionState.at(viewId, const Offset(1, 1))?.widget
      ?..onMove(drag.data, .zero)
      ..onDrop(drag.data);
  }
}

class _Drag(final Object data, final Offset hotspot) {
  /// The region below the pointer.
  DropRegionState? region;
  bool canDrop = false;

  void leave() {
    if (region?.mounted ?? false) region!.widget.onLeave();
  }
}
