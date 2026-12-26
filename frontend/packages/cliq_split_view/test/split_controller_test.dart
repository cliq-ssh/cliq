import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _minPaneSize = Size(100, 100);

/// Lays out [controller] in [size], like the view does on every build.
SplitLayout<String> _layout(
  SplitController<String> controller, [
  Size size = const Size(1000, 800),
]) {
  return controller.layout = SplitLayout.compute(
    controller.root!,
    size,
    dividerThickness: 0,
    minPaneSize: _minPaneSize,
  );
}

/// The layout as a string, e.g. `h(a, v(b, c))`.
String _describe(SplitNode<String>? node) => switch (node) {
  null => '',
  SplitLeaf<String>(:final item) => item,
  SplitGroup<String>(:final axis, :final children) =>
    '${axis == Axis.horizontal ? 'h' : 'v'}(${children.map(_describe).join(', ')})',
};

void main() {
  group('split', () {
    test('every edge zone', () {
      for (final (zone, expected) in [
        (SplitDropZone.left, 'h(b, a)'),
        (SplitDropZone.right, 'h(a, b)'),
        (SplitDropZone.top, 'v(b, a)'),
        (SplitDropZone.bottom, 'v(a, b)'),
      ]) {
        final controller = SplitController('a')..split('a', 'b', zone);
        expect(_describe(controller.root), expected);
        expect(controller.focused, 'b');
      }
    });

    test('same axis joins the group instead of nesting', () {
      final controller = SplitController('a')
        ..split('a', 'b', .right)
        ..split('b', 'c', .right);

      expect(_describe(controller.root), 'h(a, b, c)');
      expect((controller.root! as SplitGroup<String>).sizes, [0.5, 0.25, 0.25]);
    });

    test('other axis nests a group', () {
      final controller = SplitController('a')
        ..split('a', 'b', .right)
        ..split('b', 'c', .bottom);

      expect(_describe(controller.root), 'h(a, v(b, c))');
    });

    test('center replaces an item from outside', () {
      final added = <String>[];
      final removed = <String>[];
      final controller =
          SplitController('a', onAdded: added.add, onRemoved: removed.add)
            ..split('a', 'b', .right)
            ..split('a', 'c', .center);

      expect(_describe(controller.root), 'h(c, b)');
      expect(added, ['b', 'c']);
      expect(removed, ['a']);
    });

    test('center swaps an item in the view', () {
      final controller = SplitController('a')
        ..split('a', 'b', .right)
        ..split('a', 'b', .center);

      expect(_describe(controller.root), 'h(b, a)');
    });

    test('moves an item in the view', () {
      final added = <String>[];
      final controller = SplitController('a', onAdded: added.add)
        ..split('a', 'b', .right)
        ..split('b', 'c', .bottom)
        ..split('a', 'c', .left);

      expect(_describe(controller.root), 'h(c, a, b)');
      // moving isn't adding
      expect(added, ['b', 'c']);
    });
  });

  group('remove', () {
    test('collapses a group with one child left', () {
      final controller = SplitController('a')
        ..split('a', 'b', .right)
        ..split('b', 'c', .bottom)
        ..remove('c');

      expect(_describe(controller.root), 'h(a, b)');
      expect((controller.root! as SplitGroup<String>).sizes, [0.5, 0.5]);
    });

    test('merges a collapsed group into a parent of the same axis', () {
      // h(a, v(b, h(c, d))), removing b leaves h(c, d) inside h(...)
      final controller = SplitController('a')
        ..split('a', 'b', .right)
        ..split('b', 'c', .bottom)
        ..split('c', 'd', .right)
        ..remove('b');

      expect(_describe(controller.root), 'h(a, c, d)');
      final sizes = (controller.root! as SplitGroup<String>).sizes;
      expect(sizes.reduce((a, b) => a + b), closeTo(1, 1e-9));
    });

    test('gives the space to the neighbour and moves the focus', () {
      final removed = <String>[];
      final controller = SplitController('a', onRemoved: removed.add)
        ..split('a', 'b', .right)
        ..split('b', 'c', .right)
        ..remove('c');

      expect((controller.root! as SplitGroup<String>).sizes, [0.5, 0.5]);
      expect(controller.focused, 'a');
      expect(removed, ['c']);
    });

    test('the last item empties the view', () {
      final controller = SplitController('a')..remove('a');
      expect(controller.isEmpty, isTrue);
      expect(controller.focused, isNull);
    });
  });

  group('resize', () {
    test('moves the divider', () {
      final controller = SplitController('a')..split('a', 'b', .right);
      controller.resize(_layout(controller).dividers.single, 100);

      expect(_layout(controller).paneOf('a')!.rect.width, 600);
    });

    test('keeps the minimum size', () {
      final controller = SplitController('a')..split('a', 'b', .right);
      controller.resize(_layout(controller).dividers.single, 10000);

      expect(_layout(controller).paneOf('b')!.rect.width, _minPaneSize.width);
    });

    test('grows the focused pane towards a direction', () {
      final controller = SplitController('a')..split('a', 'b', .right);
      _layout(controller);
      controller
        ..focus('a')
        ..resizeFocused(.right, 50);

      expect(_layout(controller).paneOf('a')!.rect.width, 550);
    });
  });

  group('focusInDirection', () {
    test('picks the neighbour on screen', () {
      // a | b
      //   | c
      final controller = SplitController('a')
        ..split('a', 'b', .right)
        ..split('b', 'c', .bottom);
      _layout(controller);

      controller
        ..focus('a')
        ..focusInDirection(.right);
      expect(controller.focused, 'b');

      controller.focusInDirection(.down);
      expect(controller.focused, 'c');

      controller.focusInDirection(.left);
      expect(controller.focused, 'a');

      // nothing further left
      controller.focusInDirection(.left);
      expect(controller.focused, 'a');
    });
  });
}
