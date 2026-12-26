import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A place a [DragSource] can be dropped, in any window.
class const DropRegion({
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
  State<DropRegion> createState() => DropRegionState();
}

class DropRegionState extends State<DropRegion> {
  /// The innermost region at [position] in the given view, if any.
  static DropRegionState? at(int viewId, Offset position) {
    final result = HitTestResult();
    RendererBinding.instance.hitTestInView(result, position, viewId);
    return result.path
        .map((entry) => entry.target)
        .whereType<RenderMetaData>()
        .map((target) => target.metaData)
        .whereType<DropRegionState>()
        .firstOrNull;
  }

  @override
  Widget build(BuildContext context) => MetaData(
    metaData: this,
    behavior: .translucent,
    child: Builder(builder: widget.builder),
  );
}
