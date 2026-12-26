import 'package:cliq_drag/cliq_drag.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('test/cliq_drag');
final _desktop = TargetPlatformVariant.only(TargetPlatform.linux);

void main() {
  late List<MethodCall> calls;
  late List<String> events;
  late List<(Object, Offset)> droppedOutside;
  late List<BuildContext> dropped;
  late bool nativeStarts;
  late int? openedView;
  late DragController controller;

  setUp(() {
    calls = [];
    events = [];
    droppedOutside = [];
    dropped = [];
    nativeStarts = true;
    openedView = null;
  });

  /// Two regions next to each other, 100 wide each: `a` accepts everything,
  /// `b` nothing.
  Future<void> pumpRegions(WidgetTester tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (
      call,
    ) async {
      calls.add(call);
      return nativeStarts;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _channel,
        null,
      ),
    );
    controller = DragController(
      channel: _channel,
      onDropOutside: (data, hotspot) async {
        droppedOutside.add((data, hotspot));
        return openedView;
      },
      onDropped: dropped.add,
    );
    addTearDown(controller.dispose);

    Widget region(String name, {required bool accepts}) => SizedBox(
      width: 100,
      child: DropRegion(
        key: ValueKey(name),
        onMove: (data, position) {
          events.add('$name.move($data, ${position.dx}, ${position.dy})');
          return accepts;
        },
        onLeave: () => events.add('$name.leave'),
        onDrop: (data) => events.add('$name.drop($data)'),
        builder: (_) => const SizedBox.expand(),
      ),
    );

    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: Align(
          alignment: .topLeft,
          child: SizedBox(
            height: 50,
            child: Row(
              children: [
                region('a', accepts: true),
                region('b', accepts: false),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> start(
    WidgetTester tester, {
    Object data = 'tab',
    Offset hotspot = const Offset(3.3, 2),
  }) async {
    await tester.runAsync(() async {
      final image = await createTestImage(width: 20, height: 10);
      await controller.start(
        viewId: tester.view.viewId,
        data: data,
        image: image,
        scale: 2,
        hotspot: hotspot,
      );
    });
  }

  Future<void> send(WidgetTester tester, String method, [Object? args]) async {
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(MethodCall(method, args)),
      (_) {},
    );
    await tester.pump();
  }

  Map<String, Object> at(WidgetTester tester, double x, double y) => {
    'view': tester.view.viewId,
    'x': x,
    'y': y,
  };

  group('start', () {
    testWidgets('sends the preview and the hotspot in pixels', (tester) async {
      await pumpRegions(tester);
      await start(tester);

      expect(calls, hasLength(1));
      expect(calls.single.method, 'start');
      final args = calls.single.arguments as Map;
      expect(args['width'], 20);
      expect(args['height'], 10);
      expect((args['pixels'] as Uint8List).length, 20 * 10 * 4);
      expect(args['x'], 7);
      expect(args['y'], 4);
      expect(args['view'], tester.view.viewId);
      expect(args['views'], contains(tester.view.viewId));
      expect(controller.isDragging, isTrue);
    }, variant: _desktop);

    testWidgets('is ignored while dragging', (tester) async {
      await pumpRegions(tester);
      await start(tester);
      await start(tester);

      expect(calls, hasLength(1));
    }, variant: _desktop);

    testWidgets('can be retried after the platform refused', (tester) async {
      await pumpRegions(tester);
      nativeStarts = false;
      await start(tester);
      expect(controller.isDragging, isFalse);

      nativeStarts = true;
      await start(tester);
      expect(calls, hasLength(2));
      expect(controller.isDragging, isTrue);
    }, variant: _desktop);

    testWidgets('does nothing on unsupported platforms', (tester) async {
      await pumpRegions(tester);
      await start(tester);

      expect(calls, isEmpty);
      expect(controller.isDragging, isFalse);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  group('native events', () {
    testWidgets('are ignored without a drag', (tester) async {
      await pumpRegions(tester);
      await send(tester, 'move', at(tester, 50, 5));
      await send(tester, 'end', false);

      expect(events, isEmpty);
      expect(droppedOutside, isEmpty);
    }, variant: _desktop);

    testWidgets('move hovers the region below the pointer', (tester) async {
      await pumpRegions(tester);
      await start(tester);
      await send(tester, 'move', at(tester, 50, 5));
      await send(tester, 'move', at(tester, 60, 5));
      await send(tester, 'move', at(tester, 150, 5));

      expect(events, [
        'a.move(tab, 50.0, 5.0)',
        'a.move(tab, 60.0, 5.0)',
        'a.leave',
        'b.move(tab, 150.0, 5.0)',
      ]);
    }, variant: _desktop);

    testWidgets('leave leaves the region', (tester) async {
      await pumpRegions(tester);
      await start(tester);
      await send(tester, 'move', at(tester, 50, 5));
      await send(tester, 'leave');

      expect(events, ['a.move(tab, 50.0, 5.0)', 'a.leave']);
      expect(controller.isDragging, isTrue);
    }, variant: _desktop);

    testWidgets('drop onto an accepting region drops there', (tester) async {
      await pumpRegions(tester);
      await start(tester);
      await send(tester, 'move', at(tester, 50, 5));
      await send(tester, 'drop', at(tester, 55, 5));

      expect(events, [
        'a.move(tab, 50.0, 5.0)',
        'a.move(tab, 55.0, 5.0)',
        'a.drop(tab)',
      ]);
      expect(dropped.single.widget.key, const ValueKey('a'));
      expect(droppedOutside, isEmpty);
      expect(controller.isDragging, isFalse);

      // the end that follows a drop is ignored
      await send(tester, 'end', false);
      expect(droppedOutside, isEmpty);
    }, variant: _desktop);

    testWidgets('drop onto a refusing region drops outside', (tester) async {
      await pumpRegions(tester);
      openedView = tester.view.viewId;
      await start(tester, hotspot: const Offset(4, 2));
      await send(tester, 'drop', at(tester, 150, 5));

      expect(droppedOutside, [('tab', const Offset(4, 2))]);
      // dropped into the region at the top left of the opened view
      expect(events, [
        'b.move(tab, 150.0, 5.0)',
        'b.leave',
        'a.move(tab, 0.0, 0.0)',
        'a.drop(tab)',
      ]);
      expect(dropped, isEmpty);
    }, variant: _desktop);

    testWidgets('end outside of any window drops outside', (tester) async {
      await pumpRegions(tester);
      await start(tester);
      await send(tester, 'move', at(tester, 50, 5));
      await send(tester, 'leave');
      await send(tester, 'end', false);

      expect(droppedOutside, [('tab', const Offset(3.3, 2))]);
      // no view was opened
      expect(events, ['a.move(tab, 50.0, 5.0)', 'a.leave']);
      expect(controller.isDragging, isFalse);
    }, variant: _desktop);

    testWidgets('a cancelled end drops nowhere', (tester) async {
      await pumpRegions(tester);
      await start(tester);
      await send(tester, 'move', at(tester, 50, 5));
      await send(tester, 'end', true);

      expect(events, ['a.move(tab, 50.0, 5.0)', 'a.leave']);
      expect(droppedOutside, isEmpty);
      expect(dropped, isEmpty);
      expect(controller.isDragging, isFalse);
    }, variant: _desktop);
  });
}
