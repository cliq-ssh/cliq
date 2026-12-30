import 'package:flutter/widgets.dart';

/// Where an item is dropped onto a pane
enum SplitDropZone {
  left,
  right,
  top,
  bottom,

  /// Takes the place of the pane
  center;

  /// The axis the pane is split along, or null for [center]
  Axis? get axis => switch (this) {
    left || right => .horizontal,
    top || bottom => .vertical,
    center => null,
  };

  /// Whether the dropped item goes before the pane (i.e. left or on top)
  bool get isBefore => this == left || this == top;
}
