import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/widgets/message_view.dart';

void main() {
  setUp(() => MessageFormat.markdown = true);
  tearDown(() => MessageFormat.markdown = false);

  var taps = 0;
  Future<void> show(WidgetTester tester, String message, {double? height}) async {
    taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageView(message, selectable: true, collapsedHeight: height, onTap: () => taps++),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the blocks are copied on their own lines, code too', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied.add((c.arguments as Map)['text'] as String);
      return null;
    });
    await show(tester, 'before\n\n> quoted\n\n- one\n- two\n\n```dart\nfinal a = 1;\nprint(a);\n```\n\nafter');
    await tester.tapAt(tester.getCenter(find.textContaining('before')), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(copied.single, 'before\n\nquoted\n• one\n• two\nfinal a = 1;\nprint(a);\nafter');
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('what is in the message keeps its clicks', (tester) async {
    await show(tester, '[spoiler=label]\nhidden\n[/spoiler]\n\nplain');
    await tester.tap(find.textContaining('label'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(find.text('hidden'), findsOneWidget);
    expect(taps, 0);
    await tester.tap(find.text('plain'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(taps, 1);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('selecting does not scroll a message that is cut', (tester) async {
    await show(tester, [for (var i = 0; i < 60; i++) 'line $i'].join('\n\n'), height: 200);
    expect(find.text('Show more'), findsOneWidget);
    final text = find.textContaining('line 0');
    final top = tester.getTopLeft(text);
    final mouse = await tester.startGesture(top + const Offset(5, 5), kind: PointerDeviceKind.mouse);
    for (var y = 20.0; y < 260; y += 20) {
      await mouse.moveTo(top + Offset(30, y));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await mouse.up();
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(text), top);
    expect(taps, 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a message that grows past the limit is not cut without saying it', (tester) async {
    Future<void> resize(double width) async {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
    }

    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await resize(1200);
    // as an image does when it loads, the text gets taller after the first layout
    await show(tester, 'some words ' * 80, height: 200);
    expect(find.text('Show more'), findsNothing);
    await resize(300);
    expect(find.text('Show more'), findsOneWidget);
    await resize(1200);
    expect(find.text('Show more'), findsNothing);
  });
}
