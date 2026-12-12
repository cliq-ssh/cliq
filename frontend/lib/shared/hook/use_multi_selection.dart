import 'package:flutter/foundation.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

class MultiSelectionController<T> extends ValueNotifier<Set<T>> {
  new() : super({});

  /// Selects an item, optionally extending or toggling the selection.
  void select(
    T item,
    List<T> orderedItems, {
    bool extend = false,
    bool toggle = false,
  }) {
    if (extend && value.isNotEmpty) {
      final anchor = orderedItems.indexOf(value.first);
      final target = orderedItems.indexOf(item);

      if (anchor >= 0 && target >= 0) {
        final start = anchor < target ? anchor : target;
        final end = anchor > target ? anchor : target;
        value = {value.first, ...orderedItems.getRange(start, end + 1)};
        return;
      }
    }

    if (toggle) {
      final updated = {...value};
      if (!updated.add(item)) updated.remove(item);
      value = updated;
      return;
    }

    value = {item};
  }
}

MultiSelectionController<T> useMultiSelection<T>() {
  final selection = useMemoized(MultiSelectionController<T>.new);
  useEffect(() => selection.dispose, [selection]);
  return selection;
}
