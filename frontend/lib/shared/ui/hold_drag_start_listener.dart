import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Calls [onHold] once an item is held still and starts reordering it only if
/// the pointer moves after that
class const HoldDragStartListener({
  super.key,
  required super.index,
  required final VoidCallback onHold,
  required super.child,
}) extends ReorderableDragStartListener {
  @override
  MultiDragGestureRecognizer createRecognizer() =>
      _HoldDragGestureRecognizer(onHold, debugOwner: this);
}

class _HoldDragGestureRecognizer extends MultiDragGestureRecognizer {
  final VoidCallback onHold;

  new(this.onHold, {super.debugOwner});

  @override
  MultiDragPointerState createNewPointerState(PointerDownEvent event) =>
      _HoldPointerState(event.position, event.kind, gestureSettings, onHold);

  @override
  String get debugDescription => 'hold drag';
}

class _HoldPointerState extends MultiDragPointerState {
  final VoidCallback onHold;
  Timer? _timer;
  GestureMultiDragStartCallback? _starter;

  new(super.initialPosition, super.kind, super.gestureSettings, this.onHold) {
    _timer = Timer(kLongPressTimeout, () {
      _timer = null;
      onHold();
      // claim the pointer, so it does not scroll the list
      resolve(GestureDisposition.accepted);
    });
  }

  bool get _moved =>
      pendingDelta!.distance > computeHitSlop(kind, gestureSettings);

  @override
  void accepted(GestureMultiDragStartCallback starter) => _starter = starter;

  @override
  void checkForResolutionAfterMove() {
    if (_timer != null) {
      // moved before the hold, a scroll
      if (_moved) {
        resolve(GestureDisposition.rejected);
        _timer?.cancel();
        _timer = null;
      }
    } else if (_starter != null && _moved) {
      _starter!(initialPosition);
      _starter = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
