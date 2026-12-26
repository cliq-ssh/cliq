import 'package:cliq_drag/cliq_drag.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('test/cliq_drag_source');
final _desktop = TargetPlatformVariant.only(TargetPlatform.linux);

void main() {
  late List<MethodCall> calls;
  late DragController controller;

  Future<void> pumpSource(WidgetTester tester, {bool enabled = true}) async {
    calls = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_channel, (
      call,
    ) async {
      calls.add(call);
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        _channel,
        null,
      ),
    );
    controller = DragController(
      channel: _channel,
      onDropOutside: (_, _) async => null,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      Directionality(
        textDirection: .ltr,
        child: Align(
          alignment: .topLeft,
          child: DragSource(
            controller: controller,
            data: 'tab',
            enabled: enabled,
            maxPreviewWidth: 200,
            previewBackground: const Color(0xFF000000),
            previewBorderRadius: const .all(.circular(8)),
            child: const SizedBox(
              width: 300,
              height: 30,
              child: ColoredBox(color: Color(0xFFFF0000)),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> drag(WidgetTester tester, PointerDeviceKind kind) async {
    final gesture = await tester.startGesture(
      const Offset(250, 10),
      kind: kind,
    );
    await gesture.moveBy(const Offset(0, 40));
    // the preview is converted outside of the fake async zone
    for (var i = 0; i < 5 && calls.isEmpty; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    await gesture.up();
  }

  testWidgets('a drag starts with the preview and the hotspot', (tester) async {
    await pumpSource(tester);
    await drag(tester, .mouse);

    final scale = tester.view.devicePixelRatio;
    expect(calls, hasLength(1));
    final args = calls.single.arguments as Map;
    expect(args['view'], tester.view.viewId);
    // limited to the max width
    expect(args['width'], (200 * scale).ceil());
    expect(args['height'], (30 * scale).ceil());
    // the press, but within the preview
    expect(args['x'], (184 * scale).round());
    expect(args['y'], (10 * scale).round());
  }, variant: _desktop);

  testWidgets('a disabled source does not drag', (tester) async {
    await pumpSource(tester, enabled: false);
    await drag(tester, .mouse);

    expect(calls, isEmpty);
  }, variant: _desktop);

  testWidgets('scrolling with a trackpad does not drag', (tester) async {
    await pumpSource(tester);
    await drag(tester, .trackpad);

    expect(calls, isEmpty);
  }, variant: _desktop);
}
