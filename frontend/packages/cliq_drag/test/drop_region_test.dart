import 'package:cliq_drag/cliq_drag.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DropRegion region(String name, Widget child) => DropRegion(
    key: ValueKey(name),
    onMove: (_, _) => true,
    onLeave: () {},
    onDrop: (_) {},
    builder: (_) => child,
  );

  testWidgets('at finds the innermost region at a position', (tester) async {
    await tester.pumpWidget(
      Align(
        alignment: .topLeft,
        child: SizedBox.square(
          dimension: 100,
          child: region(
            'outer',
            Align(
              alignment: .bottomRight,
              child: SizedBox.square(
                dimension: 40,
                child: region('inner', const SizedBox.expand()),
              ),
            ),
          ),
        ),
      ),
    );

    DropRegionState state(String name) =>
        tester.state<DropRegionState>(find.byKey(ValueKey(name)));
    final viewId = tester.view.viewId;

    expect(DropRegionState.at(viewId, const Offset(10, 10)), state('outer'));
    expect(DropRegionState.at(viewId, const Offset(80, 80)), state('inner'));
    expect(DropRegionState.at(viewId, const Offset(150, 150)), isNull);
  });

  testWidgets('at finds regions without hit testable content', (tester) async {
    await tester.pumpWidget(
      Align(
        alignment: .topLeft,
        child: SizedBox.square(
          dimension: 100,
          child: region('empty', const SizedBox.expand()),
        ),
      ),
    );

    expect(
      DropRegionState.at(tester.view.viewId, const Offset(50, 50)),
      tester.state<DropRegionState>(find.byType(DropRegion)),
    );
  });
}
