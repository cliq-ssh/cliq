import 'package:cliq_split_view/src/model/split_drop_zone.dart';
import 'package:cliq_split_view/src/model/split_layout.dart';
import 'package:cliq_split_view/src/model/split_node.dart';
import 'package:flutter/widgets.dart';

/// Owns the layout of a [SplitView] and which of its items is focused
class SplitController<T>(
  T initial, {

  /// Called whenever an item from outside enters the view
  final ValueChanged<T>? onAdded,

  /// Called whenever an item leaves the view
  final ValueChanged<T>? onRemoved,
}) extends ChangeNotifier {
  SplitNode<T>? _root = SplitLeaf(initial);
  T? _focused = initial;

  /// The layout the view drew last, used to find neighbours on screen.
  /// Set by [SplitView] on every build.
  SplitLayout<T>? layout;

  /// The root of the layout, or null once every item was removed
  SplitNode<T>? get root => _root;

  /// The focused item, which receives keyboard input
  T? get focused => _focused;

  List<T> get items => [
    if (_root case final root?) ..._leaves(root).map((l) => l.item),
  ];

  bool get isEmpty => _root == null;

  bool contains(T item) => _leafOf(item) != null;

  /// Puts [item] next to [target] in the given [zone], or in place of [target]
  /// for [SplitDropZone.center]. An [item] already in the view is moved, or for
  /// [SplitDropZone.center] swapped with [target].
  void split(T target, T item, SplitDropZone zone) {
    if (item == target) return;
    final targetLeaf = _leafOf(target);
    if (targetLeaf == null) {
      throw ArgumentError.value(target, 'target', 'Not in the view');
    }
    final existing = _leafOf(item);
    final isNew = existing == null;

    if (zone == .center) {
      targetLeaf.item = item;
      if (existing != null) {
        existing.item = target;
      } else {
        onRemoved?.call(target);
      }
    } else {
      if (existing != null) _detach(existing);
      _insert(targetLeaf, SplitLeaf(item), zone);
    }

    if (isNew) onAdded?.call(item);
    _focused = item;
    notifyListeners();
  }

  /// Removes [item] from the view
  void remove(T item) {
    final leaf = _leafOf(item);
    if (leaf == null) return;

    _detach(leaf);
    if (_focused == item) _focused = items.firstOrNull;
    onRemoved?.call(item);
    notifyListeners();
  }

  /// Moves [divider] by [delta] pixels, keeping the panes next to it at their
  /// minimum size
  void resize(SplitDividerLayout<T> divider, double delta) {
    final sizes = divider.group.sizes;
    final i = divider.index;
    if (divider.extent <= 0) return;

    final before = sizes[i] * divider.extent;
    final after = sizes[i + 1] * divider.extent;
    // never grow a pane that is already below its minimum
    final clamped = delta.clamp(
      (divider.minBefore - before).clamp(double.negativeInfinity, 0),
      (after - divider.minAfter).clamp(0, double.infinity),
    );
    if (clamped == 0) return;

    sizes[i] = (before + clamped) / divider.extent;
    sizes[i + 1] = (after - clamped) / divider.extent;
    notifyListeners();
  }

  /// Grows the focused pane towards [direction] by [step] pixels, if it has a
  /// neighbour on that side.
  void resizeFocused(AxisDirection direction, double step) {
    final leaf = _focused == null ? null : _leafOf(_focused as T);
    if (leaf == null) return;

    final axis = axisDirectionToAxis(direction);
    final towardsEnd =
        direction == AxisDirection.right || direction == AxisDirection.down;

    // the closest group along the axis where the pane has a neighbour that side
    for (var p = _parentOf(leaf); p != null; p = _parentOf(p.$1)) {
      final (group, index) = p;
      final hasNeighbour = towardsEnd
          ? index < group.children.length - 1
          : index > 0;
      if (group.axis == axis && hasNeighbour) {
        final dividerIndex = towardsEnd ? index : index - 1;
        for (final divider in layout?.dividers ?? <SplitDividerLayout<T>>[]) {
          if (divider.group == group && divider.index == dividerIndex) {
            resize(divider, towardsEnd ? step : -step);
          }
        }
        return;
      }
    }
  }

  /// Focuses [item], so it receives keyboard input.
  void focus(T item) {
    if (_focused == item || !contains(item)) return;
    _focused = item;
    notifyListeners();
  }

  /// Focuses the closest pane on screen in [direction] of the focused one.
  void focusInDirection(AxisDirection direction) {
    final panes = layout?.panes ?? [];
    final current = _focused == null ? null : layout?.paneOf(_focused as T);
    if (current == null) return;
    final from = current.rect;

    SplitPaneLayout<T>? best;
    var bestDistance = double.infinity;
    for (final pane in panes) {
      final to = pane.rect;
      // how far the pane is in that direction, it has to overlap on the other axis
      final (distance, overlaps) = switch (direction) {
        .right => (
          to.left - from.right,
          _overlaps(from.top, from.bottom, to.top, to.bottom),
        ),
        .left => (
          from.left - to.right,
          _overlaps(from.top, from.bottom, to.top, to.bottom),
        ),
        .down => (
          to.top - from.bottom,
          _overlaps(from.left, from.right, to.left, to.right),
        ),
        .up => (
          from.top - to.bottom,
          _overlaps(from.left, from.right, to.left, to.right),
        ),
      };
      if (pane == current || !overlaps || distance < -1) continue;
      if (distance < bestDistance) {
        best = pane;
        bestDistance = distance;
      }
    }

    if (best != null) focus(best.item);
  }

  static bool _overlaps(
    double aStart,
    double aEnd,
    double bStart,
    double bEnd,
  ) => aStart < bEnd && bStart < aEnd;

  /// Inserts [leaf] next to [target], see [split].
  void _insert(SplitLeaf<T> target, SplitLeaf<T> leaf, SplitDropZone zone) {
    final axis = zone.axis!;
    final parent = _parentOf(target);

    // same axis as the parent, so it joins the parent's list
    if (parent case (final group, final index) when group.axis == axis) {
      final half = group.sizes[index] / 2;
      final at = zone.isBefore ? index : index + 1;
      group.sizes[index] = half;
      group.children.insert(at, leaf);
      group.sizes.insert(at, half);
      return;
    }

    _replace(
      target,
      SplitGroup(axis, zone.isBefore ? [leaf, target] : [target, leaf], [
        0.5,
        0.5,
      ]),
    );
  }

  /// Takes [leaf] out of the layout, collapsing groups left with one child.
  void _detach(SplitLeaf<T> leaf) {
    final parent = _parentOf(leaf);
    if (parent == null) {
      _root = null;
      return;
    }

    final (group, index) = parent;
    final size = group.sizes[index];
    group.children.removeAt(index);
    group.sizes.removeAt(index);
    // the neighbour before it takes the space, or the one after for the first
    group.sizes[index > 0 ? index - 1 : 0] += size;

    if (group.children.length > 1) return;
    final only = group.children.single;
    final grandparent = _parentOf(group);

    // a group with the axis of its new parent joins the parent's list
    if (only is SplitGroup<T> &&
        grandparent != null &&
        grandparent.$1.axis == only.axis) {
      final (outer, at) = grandparent;
      final share = outer.sizes[at];
      outer.children.replaceRange(at, at + 1, only.children);
      outer.sizes.replaceRange(at, at + 1, only.sizes.map((s) => s * share));
      return;
    }
    _replace(group, only);
  }

  /// Puts [replacement] where [node] is.
  void _replace(SplitNode<T> node, SplitNode<T> replacement) {
    final parent = _parentOf(node);
    if (parent == null) {
      _root = replacement;
    } else {
      parent.$1.children[parent.$2] = replacement;
    }
  }

  /// The group [node] is in and its index there, or null for the root.
  (SplitGroup<T>, int)? _parentOf(SplitNode<T> node) {
    (SplitGroup<T>, int)? search(SplitNode<T> current) {
      if (current is! SplitGroup<T>) return null;
      for (var i = 0; i < current.children.length; i++) {
        final child = current.children[i];
        if (identical(child, node)) return (current, i);
        if (search(child) case final found?) return found;
      }
      return null;
    }

    return _root == null ? null : search(_root!);
  }

  SplitLeaf<T>? _leafOf(T item) {
    if (_root case final root?) {
      for (final leaf in _leaves(root)) {
        if (leaf.item == item) return leaf;
      }
    }
    return null;
  }

  static Iterable<SplitLeaf<T>> _leaves<T>(SplitNode<T> node) sync* {
    switch (node) {
      case SplitLeaf<T>():
        yield node;
      case SplitGroup<T>(:final children):
        for (final child in children) {
          yield* _leaves(child);
        }
    }
  }
}
