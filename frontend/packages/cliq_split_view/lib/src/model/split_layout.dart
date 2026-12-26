import 'dart:math';

import 'package:cliq_split_view/src/model/split_node.dart';
import 'package:flutter/widgets.dart';

/// Where the pane of [item] is drawn.
class const SplitPaneLayout<T>(final T item, final Rect rect);

/// Where the divider before child [index] + 1 of [group] is drawn.
class const SplitDividerLayout<T>(
  final SplitGroup<T> group,
  final int index,
  final Rect rect, {

  /// The pixels the children of [group] share along its axis.
  required final double extent,

  /// The smallest the children before and after this divider may get, in pixels.
  required final double minBefore,
  required final double minAfter,
});

/// The rectangles of all panes and dividers of a split layout.
///
/// The tree is only walked here; the view draws the result as a flat list, so
/// moving a pane in the tree never re-creates its widget.
class const SplitLayout<T>(
  final List<SplitPaneLayout<T>> panes,
  final List<SplitDividerLayout<T>> dividers,
) {
  /// Lays out [root] in [size], with [dividerThickness] between nodes and every
  /// pane at least [minPaneSize] when resizing.
  static SplitLayout<T> compute<T>(
    SplitNode<T> root,
    Size size, {
    required double dividerThickness,
    required Size minPaneSize,
  }) {
    final panes = <SplitPaneLayout<T>>[];
    final dividers = <SplitDividerLayout<T>>[];

    void place(SplitNode<T> node, Rect rect) {
      switch (node) {
        case SplitLeaf<T>(:final item):
          panes.add(SplitPaneLayout(item, rect));
        case SplitGroup<T>(:final axis, :final children, :final sizes):
          final isHorizontal = axis == .horizontal;
          final extent = max(
            0.0,
            (isHorizontal ? rect.width : rect.height) -
                dividerThickness * (children.length - 1),
          );

          var offset = isHorizontal ? rect.left : rect.top;
          for (var i = 0; i < children.length; i++) {
            final childExtent = extent * sizes[i];
            place(
              children[i],
              isHorizontal
                  ? .fromLTWH(offset, rect.top, childExtent, rect.height)
                  : .fromLTWH(rect.left, offset, rect.width, childExtent),
            );
            offset += childExtent;
            if (i == children.length - 1) break;

            dividers.add(
              SplitDividerLayout(
                node,
                i,
                isHorizontal
                    ? .fromLTWH(offset, rect.top, dividerThickness, rect.height)
                    : .fromLTWH(
                        rect.left,
                        offset,
                        rect.width,
                        dividerThickness,
                      ),
                extent: extent,
                minBefore: minExtent(
                  children[i],
                  axis,
                  dividerThickness: dividerThickness,
                  minPaneSize: minPaneSize,
                ),
                minAfter: minExtent(
                  children[i + 1],
                  axis,
                  dividerThickness: dividerThickness,
                  minPaneSize: minPaneSize,
                ),
              ),
            );
            offset += dividerThickness;
          }
      }
    }

    place(root, Offset.zero & size);
    return SplitLayout(panes, dividers);
  }

  /// The smallest [node] may get along [axis], so that every pane in it is at
  /// least [minPaneSize]
  static double minExtent<T>(
    SplitNode<T> node,
    Axis axis, {
    required double dividerThickness,
    required Size minPaneSize,
  }) {
    double of(SplitNode<T> child) => minExtent(
      child,
      axis,
      dividerThickness: dividerThickness,
      minPaneSize: minPaneSize,
    );

    return switch (node) {
      SplitLeaf<T>() =>
        axis == .horizontal ? minPaneSize.width : minPaneSize.height,
      // side by side, so their minimums add up
      SplitGroup<T>(axis: final a, :final children) when a == axis =>
        children.map(of).reduce((a, b) => a + b) +
            dividerThickness * (children.length - 1),
      // stacked across, so the largest minimum counts
      SplitGroup<T>(:final children) => children.map(of).reduce(max),
    };
  }

  /// The layout of the pane showing [item], if any.
  SplitPaneLayout<T>? paneOf(T item) {
    for (final pane in panes) {
      if (pane.item == item) return pane;
    }
    return null;
  }
}
