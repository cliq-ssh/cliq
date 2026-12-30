import 'package:cliq_split_view/src/model/split_controller.dart';

/// What a pane header carries while it is dragged
class const SplitPaneDragData<T>(
  final SplitController<T> controller,
  final T item,
);
