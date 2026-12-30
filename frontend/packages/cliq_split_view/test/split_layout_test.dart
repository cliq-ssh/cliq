import 'package:cliq_split_view/cliq_split_view.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // h(a, v(b, c)) with sizes 0.25 / 0.75 and 0.5 / 0.5
  SplitGroup<String> tree() => SplitGroup(
    .horizontal,
    [
      SplitLeaf('a'),
      SplitGroup(.vertical, [SplitLeaf('b'), SplitLeaf('c')], [0.5, 0.5]),
    ],
    [0.25, 0.75],
  );

  test('panes and dividers tile the whole size', () {
    final layout = SplitLayout.compute(
      tree(),
      const Size(1002, 501),
      dividerThickness: 2,
      minPaneSize: const Size(100, 50),
    );

    expect(layout.paneOf('a')!.rect, const Rect.fromLTWH(0, 0, 250, 501));
    expect(layout.paneOf('b')!.rect, const Rect.fromLTWH(252, 0, 750, 249.5));
    expect(
      layout.paneOf('c')!.rect,
      const Rect.fromLTWH(252, 251.5, 750, 249.5),
    );
    expect(layout.dividers.map((d) => d.rect), [
      const Rect.fromLTWH(250, 0, 2, 501),
      const Rect.fromLTWH(252, 249.5, 750, 2),
    ]);
  });

  test('minExtent adds up along the axis and takes the largest across', () {
    const minPaneSize = Size(100, 50);

    expect(
      SplitLayout.minExtent(
        tree(),
        .horizontal,
        dividerThickness: 2,
        minPaneSize: minPaneSize,
      ),
      // a, the divider, and the wider of b and c
      100 + 2 + 100,
    );
    expect(
      SplitLayout.minExtent(
        tree(),
        .vertical,
        dividerThickness: 2,
        minPaneSize: minPaneSize,
      ),
      // the taller of a and b + divider + c
      50 + 2 + 50,
    );
  });
}
