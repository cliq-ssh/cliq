import 'package:cliq_split_view/src/model/split_pane_drag_data.dart';
import 'package:cliq_split_view/src/widgets/split_view_style.dart';
import 'package:flutter/widgets.dart';

class const SplitPane<T>({
  super.key,
  required final FocusScopeNode focusNode,
  required final SplitPaneDragData<T> dragData,

  required final Widget Function(SplitPaneDragData<T> data, Widget header)?
  dragBuilder,

  required final Widget? header,
  required final bool isFocused,
  required final SplitViewStyle style,
  required final VoidCallback onFocus,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => onFocus(),
      behavior: .translucent,
      child: FocusScope(
        node: focusNode,
        onFocusChange: (value) => value ? onFocus() : null,
        child: DecoratedBox(
          position: .foreground,
          decoration: BoxDecoration(
            border: isFocused && header != null
                ? .all(color: style.focusedBorderColor)
                : null,
          ),
          child: Column(
            children: [
              if (header case final header?)
                _buildHeader(header)
              else
                const SizedBox.shrink(),
              Expanded(child: RepaintBoundary(child: child)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(Widget header) {
    if (dragBuilder case final dragBuilder?) {
      return dragBuilder(
        dragData,
        SizedBox(height: style.headerHeight, child: header),
      );
    }

    return Draggable<SplitPaneDragData<T>>(
      data: dragData,
      // the drop zones are found by the pointer, so the feedback starts there
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: Opacity(
          opacity: 0.9,
          child: SizedBox(
            width: style.dragFeedbackWidth,
            height: style.headerHeight,
            child: header,
          ),
        ),
      ),
      child: SizedBox(height: style.headerHeight, child: header),
    );
  }
}
