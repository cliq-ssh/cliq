# cliq_split_view

A resizable split view with drag and drop, like the editor groups of an IDE.
Only depends on Flutter.

- Drop an item onto the edge of a pane to split it, or onto its center to replace it.
- Drag panes around by their header, which is only shown once the view is split.
- Resize panes by dragging the dividers, or with the arrow keys on a focused divider.
  Panes never get smaller than `SplitViewStyle.minPaneSize`.
- Clicking a pane focuses it, so its content gets keyboard input.

## Usage

```dart
final controller = SplitController<String>(
  'a',
  // an item from outside was dropped into the view
  onAdded: (item) {},
  // the item left the view, e.g. it was replaced by a drop onto the center of its pane
  onRemoved: (item) {},
);

SplitView<String>(
  controller: controller,
  itemBuilder: (context, item) => ColoredBox(
    color: Colors.primaries[item.hashCode % Colors.primaries.length],
    child: Center(child: Text(item)),
  ),
  headerBuilder: (context, item, isFocused) => Text(item),
  // accept drags from outside the view, e.g. tabs
  itemFromDragData: (data) => data is String ? data : null,
  // e.g. only allow splits, no replacing
  canDrop: (target, item, zone) => zone != SplitDropZone.center,
);

// a draggable outside the view, the drop zone is found by the drag's position
Draggable<String>(
  data: 'b',
  dragAnchorStrategy: pointerDragAnchorStrategy,
  feedback: const Text('b'),
  child: const Text('Drag me into the split view'),
);
```

### Dragging a pane out

A pane header carries a `SplitPaneDragData` while it is dragged. Accept it in a
`DragTarget` outside the view and remove the pane:

```dart
DragTarget<SplitPaneDragData<String>>(
  onAcceptWithDetails: (details) {
    details.data.controller.remove(details.data.item);
    // show details.data.item somewhere else
  },
  builder: (context, _, _) => const Text('Drop a pane here'),
);
```

### Keyboard

Content like a terminal consumes key events, so bind these in a global
shortcut handler instead:

- `controller.focusInDirection(AxisDirection.right)` focuses the pane next to the focused one.
- `controller.resizeFocused(AxisDirection.right, 24)` grows the focused pane.
