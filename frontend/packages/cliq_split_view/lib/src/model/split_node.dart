import 'package:flutter/widgets.dart';

/// A node of a split layout, either a single pane or a group of nodes
sealed class const SplitNode<T>();

/// A single pane, showing [item].
class SplitLeaf<T>(var T item) extends SplitNode<T>;

/// Nodes next to each other along [axis].
///
/// [sizes] are the fractions of the group each child takes, summing to 1.
/// A child group never has the same [axis] as its parent, splitting along the
/// same axis adds to this group instead.
class SplitGroup<T>(
  final Axis axis,
  final List<SplitNode<T>> children,
  final List<double> sizes,
) extends SplitNode<T>;
