import 'package:flutter/widgets.dart';

class const SplitViewStyle({
  /// The smallest a pane may get by resizing
  final Size minPaneSize = const Size(160, 100),

  /// The visible thickness of a divider
  final double dividerThickness = 1,

  /// The thickness a divider can be grabbed at
  final double dividerHitSize = 8,
  final double headerHeight = 28,

  /// How far the arrow keys move a focused divider
  final double keyboardResizeStep = 24,

  /// The width of a pane header while it is dragged
  final double dragFeedbackWidth = 200,
  final Color dividerColor = const Color(0x33808080),

  /// The color of a hovered, dragged or focused divider
  final Color activeDividerColor = const Color(0xFF3B82F6),

  /// The border of the focused pane, shown once the view is split
  final Color focusedBorderColor = const Color(0x803B82F6),
  final Color dropOverlayColor = const Color(0x333B82F6),
  final Duration animationDuration = const Duration(milliseconds: 120),
});
