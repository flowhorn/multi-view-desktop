import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multiview_desktop/windows_snap_layout.dart';

void main() {
  testWidgets('reports physical maximize bounds and clears them on removal', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    tester.view.devicePixelRatio = 1.5;
    const channel = MethodChannel('multiview_desktop');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    try {
      Widget controls(double x) => Stack(
        textDirection: TextDirection.ltr,
        children: [
          Positioned(
            top: 8,
            left: x,
            child: WindowsSnapLayout(
              buttonRect: (size) =>
                  Rect.fromLTWH(size.width / 3, 0, size.width / 3, size.height),
              child: const SizedBox(width: 132, height: 40),
            ),
          ),
        ],
      );
      await tester.pumpWidget(controls(10));
      final first = calls.single;
      expect(first.method, 'setMaximizeButton');
      expect(first.arguments, containsPair('left', 81));
      expect(first.arguments, containsPair('right', 147));
      expect(first.arguments, containsPair('top', 12));
      expect(first.arguments, containsPair('bottom', 72));
      await tester.pumpWidget(controls(30));
      expect(calls.last.arguments, containsPair('left', 111));
      await tester.pumpWidget(const SizedBox());
      expect(calls.last.arguments, containsPair('clear', true));
      expect(calls.last.arguments['owner'], first.arguments['owner']);
    } finally {
      messenger.setMockMethodCallHandler(channel, null);
      tester.view.resetDevicePixelRatio();
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
