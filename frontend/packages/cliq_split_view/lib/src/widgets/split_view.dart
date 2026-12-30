import 'package:cliq_split_view/src/model/split_controller.dart';
import 'package:cliq_split_view/src/model/split_drop_zone.dart';
import 'package:cliq_split_view/src/model/split_layout.dart';
import 'package:cliq_split_view/src/model/split_pane_drag_data.dart';
import 'package:cliq_split_view/src/widgets/split_divider.dart';
import 'package:cliq_split_view/src/widgets/split_pane.dart';
import 'package:cliq_split_view/src/widgets/split_view_style.dart';
import 'package:flutter/widgets.dart';

/// Shows the items of a [SplitController] in resizable panes.
///
/// Drop an item onto a pane to split it, or onto its center to replace it.
/// Panes are dragged by their header, which is only shown once the view is split.
class const SplitView<T>({
  super.key,
  required final SplitController<T> controller,
  required final Widget Function(BuildContext context, T item) itemBuilder,
  required final Widget Function(BuildContext context, T item, bool isFocused)
  headerBuilder,
  final SplitViewStyle style = const SplitViewStyle(),

  /// Turns the data of a drag from outside the view into an item, or null to
  /// refuse it. Drags of pane headers are always accepted.
  /// Use [pointerDragAnchorStrategy] for those drags, the drop zone is found
  /// by the drag's position.
  final T? Function(Object data)? itemFromDragData,

  /// Makes the header of a pane draggable, by a [Draggable] if null. Other drags
  /// are passed to [SplitViewState.dragOver] and [SplitViewState.drop].
  final Widget Function(SplitPaneDragData<T> data, Widget header)? dragBuilder,

  /// Whether [item] may be dropped onto [target] in [zone], in addition to the
  /// minimum sizes.
  final bool Function(T target, T item, SplitDropZone zone)? canDrop,
}) extends StatefulWidget {
  @override
  State<SplitView<T>> createState() => SplitViewState<T>();
}

class SplitViewState<T> extends State<SplitView<T>> {
  /// The built content of each pane, so resizing doesn't rebuild it.
  final Map<T, Widget> _children = {};
  final Map<T, FocusScopeNode> _focusScopes = {};

  /// The pane and zone a drag is over.
  (T target, SplitDropZone zone)? _hover;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(SplitView<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
    // the builder may show something new
    _children.clear();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    for (final scope in _focusScopes.values) {
      scope.dispose();
    }
    super.dispose();
  }

  void _onChanged() {
    setState(() {});

    // move the keyboard focus into the focused pane, but only if it is in
    // this view, so a change in the background never steals it
    final hasFocus = _focusScopes.values.any((scope) => scope.hasFocus);
    if (!hasFocus) return;

    final focused = widget.controller.focused;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final scope = _focusScopes[focused];
      if (mounted && scope != null && !scope.hasFocus) scope.requestFocus();
    });
  }

  T? _itemOf(Object? data) => switch (data) {
    SplitPaneDragData<T>(:final controller, :final item)
        when controller == widget.controller =>
      item,
    null => null,
    _ => widget.itemFromDragData?.call(data),
  };

  /// The pane and zone at [position], or null if [item] can't be dropped there.
  (T, SplitDropZone)? _hitTest(SplitLayout<T> layout, Offset position, T item) {
    for (final pane in layout.panes) {
      final rect = pane.rect;
      if (!rect.contains(position)) continue;

      // the outer third towards an edge splits that side
      final x = (position.dx - rect.left) / rect.width;
      final y = (position.dy - rect.top) / rect.height;
      final edges = {
        SplitDropZone.left: x,
        SplitDropZone.right: 1 - x,
        SplitDropZone.top: y,
        SplitDropZone.bottom: 1 - y,
      }.entries.reduce((a, b) => a.value <= b.value ? a : b);
      final zone = edges.value < 1 / 3 ? edges.key : SplitDropZone.center;

      // a pane can't be dropped onto itself
      if (pane.item == item) return null;
      if (!_fits(rect, zone)) return null;
      if (widget.canDrop?.call(pane.item, item, zone) == false) return null;
      return (pane.item, zone);
    }
    return null;
  }

  /// Whether both halves of [rect] stay at the minimum size when split in [zone].
  bool _fits(Rect rect, SplitDropZone zone) {
    final style = widget.style;
    return switch (zone.axis) {
      null => true,
      .horizontal =>
        (rect.width - style.dividerThickness) / 2 >= style.minPaneSize.width,
      .vertical =>
        (rect.height - style.dividerThickness) / 2 >= style.minPaneSize.height,
    };
  }

  void _setHover((T, SplitDropZone)? hover) {
    if (hover != _hover) setState(() => _hover = hover);
  }

  /// The part of the pane a drop into [zone] takes.
  static Rect _zoneRect(Rect rect, SplitDropZone zone) => switch (zone) {
    .left => .fromLTWH(rect.left, rect.top, rect.width / 2, rect.height),
    .right => .fromLTWH(rect.center.dx, rect.top, rect.width / 2, rect.height),
    .top => .fromLTWH(rect.left, rect.top, rect.width, rect.height / 2),
    .bottom => .fromLTWH(
      rect.left,
      rect.center.dy,
      rect.width,
      rect.height / 2,
    ),
    .center => rect,
  };

  /// Shows where [data] would be dropped at the [global] position.
  /// Returns whether it can be dropped there.
  bool dragOver(Object data, Offset global) {
    final layout = widget.controller.layout;
    final item = _itemOf(data);
    final position = (context.findRenderObject() as RenderBox?)?.globalToLocal(
      global,
    );
    _setHover(
      layout == null || item == null || position == null
          ? null
          : _hitTest(layout, position, item),
    );
    return _hover != null;
  }

  void dragLeave() => _setHover(null);

  /// Drops [data] where [dragOver] showed it.
  void drop(Object data) {
    final item = _itemOf(data);
    final target = _hover;
    _setHover(null);
    if (item != null && target != null) {
      widget.controller.split(target.$1, item, target.$2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final style = widget.style;
    final root = controller.root;
    if (root == null) return const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = SplitLayout.compute(
          root,
          constraints.biggest,
          dividerThickness: style.dividerThickness,
          minPaneSize: style.minPaneSize,
        );
        controller.layout = layout;
        final isSplit = layout.panes.length > 1;

        // forget panes that left the view
        final items = layout.panes.map((p) => p.item).toSet();
        _children.removeWhere((item, _) => !items.contains(item));
        _focusScopes.removeWhere((item, scope) {
          if (items.contains(item)) return false;
          // its pane still uses it until this frame is built
          WidgetsBinding.instance.addPostFrameCallback((_) => scope.dispose());
          return true;
        });

        final hover = _hover;
        final hoverRect = hover == null ? null : layout.paneOf(hover.$1)?.rect;

        return DragTarget<Object>(
          onWillAcceptWithDetails: (details) => _itemOf(details.data) != null,
          onMove: (details) => dragOver(details.data, details.offset),
          onLeave: (_) => dragLeave(),
          onAcceptWithDetails: (details) => drop(details.data),
          builder: (context, _, _) => FocusTraversalGroup(
            child: Stack(
              children: [
                for (final pane in layout.panes)
                  Positioned.fromRect(
                    key: ValueKey(pane.item),
                    rect: pane.rect,
                    child: SplitPane<T>(
                      focusNode: _focusScopes.putIfAbsent(
                        pane.item,
                        () => FocusScopeNode(
                          debugLabel: 'SplitPane ${pane.item}',
                        ),
                      ),
                      dragData: SplitPaneDragData(controller, pane.item),
                      dragBuilder: widget.dragBuilder,
                      header: isSplit
                          ? widget.headerBuilder(
                              context,
                              pane.item,
                              controller.focused == pane.item,
                            )
                          : null,
                      isFocused: controller.focused == pane.item,
                      style: style,
                      onFocus: () => controller.focus(pane.item),
                      child: _children.putIfAbsent(
                        pane.item,
                        () => widget.itemBuilder(context, pane.item),
                      ),
                    ),
                  ),
                for (final (i, divider) in layout.dividers.indexed)
                  Positioned.fromRect(
                    // a divider never turns into one of the other axis
                    key: ValueKey((divider.group.axis, i)),
                    rect: divider.group.axis == .horizontal
                        ? Rect.fromCenter(
                            center: divider.rect.center,
                            width: style.dividerHitSize,
                            height: divider.rect.height,
                          )
                        : Rect.fromCenter(
                            center: divider.rect.center,
                            width: divider.rect.width,
                            height: style.dividerHitSize,
                          ),
                    child: SplitDivider(
                      axis: divider.group.axis,
                      style: style,
                      onResize: (delta) => controller.resize(divider, delta),
                    ),
                  ),
                if (hover != null && hoverRect != null)
                  AnimatedPositioned.fromRect(
                    rect: _zoneRect(hoverRect, hover.$2),
                    duration: style.animationDuration,
                    curve: Curves.easeOutCubic,
                    child: IgnorePointer(
                      child: ColoredBox(color: style.dropOverlayColor),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
