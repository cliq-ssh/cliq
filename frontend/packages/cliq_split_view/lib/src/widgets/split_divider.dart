import 'package:cliq_split_view/src/widgets/split_view_style.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Resizes the panes next to it by dragging it, or with the arrow keys once focused.
class const SplitDivider({
  super.key,

  /// The axis of the group the divider is in, it moves along this axis.
  required final Axis axis,
  required final SplitViewStyle style,

  /// Called with the pixels the divider should move by.
  required final ValueChanged<double> onResize,
}) extends StatefulWidget {
  @override
  State<SplitDivider> createState() => _SplitDividerState();
}

class _SplitDividerState extends State<SplitDivider> {
  final _focusNode = FocusNode(debugLabel: 'SplitDivider');
  var _isHovered = false;
  var _isDragging = false;
  var _isFocused = false;

  bool get _isHorizontal => widget.axis == .horizontal;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return .ignored;

    final step = widget.style.keyboardResizeStep;
    final delta = switch (event.logicalKey) {
      .arrowLeft when _isHorizontal => -step,
      .arrowRight when _isHorizontal => step,
      .arrowUp when !_isHorizontal => -step,
      .arrowDown when !_isHorizontal => step,
      _ => null,
    };
    if (delta == null) return .ignored;

    widget.onResize(delta);
    return .handled;
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style;
    final isActive = _isHovered || _isDragging || _isFocused;

    void onDragUpdate(DragUpdateDetails details) =>
        widget.onResize(details.primaryDelta ?? 0);

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: _onKeyEvent,
      onFocusChange: (value) => setState(() => _isFocused = value),
      child: MouseRegion(
        cursor: _isHorizontal
            ? SystemMouseCursors.resizeColumn
            : SystemMouseCursors.resizeRow,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          behavior: .opaque,
          onHorizontalDragStart: _isHorizontal
              ? (_) => setState(() => _isDragging = true)
              : null,
          onHorizontalDragUpdate: _isHorizontal ? onDragUpdate : null,
          onHorizontalDragEnd: _isHorizontal
              ? (_) => setState(() => _isDragging = false)
              : null,
          onVerticalDragStart: _isHorizontal
              ? null
              : (_) => setState(() => _isDragging = true),
          onVerticalDragUpdate: _isHorizontal ? null : onDragUpdate,
          onVerticalDragEnd: _isHorizontal
              ? null
              : (_) => setState(() => _isDragging = false),
          child: Center(
            child: AnimatedContainer(
              duration: style.animationDuration,
              // a little thicker while active, so it is easy to see
              width: _isHorizontal
                  ? (isActive
                        ? style.dividerThickness + 2
                        : style.dividerThickness)
                  : null,
              height: _isHorizontal
                  ? null
                  : (isActive
                        ? style.dividerThickness + 2
                        : style.dividerThickness),
              color: isActive ? style.activeDividerColor : style.dividerColor,
            ),
          ),
        ),
      ),
    );
  }
}
