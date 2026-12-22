import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/widgets/message_view.dart';
import 'package:nerdz/widgets/primary_selection.dart';

void main() {
  late List<String> selected;
  late TextEditingController field;

  Future<void> show(WidgetTester tester, {bool obscure = false}) async {
    selected = [];
    field = TextEditingController(text: 'one two');
    addTearDown(field.dispose);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('eu.nerdz.app/window'), (
      c,
    ) async {
      if (c.method == 'setPrimary') selected.add(c.arguments as String);
      return c.method == 'getPrimary' ? 'pasted' : null;
    });
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => PrimarySelection(child: child!),
        home: Scaffold(
          body: Column(
            children: [
              const MessageView('message', selectable: true),
              TextField(controller: field, obscureText: obscure),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> doubleClick(WidgetTester tester, Offset at) async {
    for (var i = 0; i < 2; i++) {
      await tester.tapAt(at, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Offset start(WidgetTester tester, Finder text) => tester.getTopLeft(text) + const Offset(10, 8);

  final linux = TargetPlatformVariant.only(TargetPlatform.linux);

  testWidgets('what is selected in a message or in a field goes there', (tester) async {
    await show(tester);
    await doubleClick(tester, start(tester, find.text('message')));
    expect(selected.last, 'message');
    await doubleClick(tester, start(tester, find.byType(EditableText)));
    expect(selected.last.trim(), 'one');
  }, variant: linux);

  testWidgets('a password stays out of it', (tester) async {
    await show(tester, obscure: true);
    await tester.tap(find.byType(TextField));
    field.selection = const TextSelection(baseOffset: 0, extentOffset: 7);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(selected, isEmpty);
  }, variant: linux);

  testWidgets('the middle button pastes where it is clicked', (tester) async {
    await show(tester);
    // on the border of the field, before its text
    await tester.tapAt(
      tester.getTopLeft(find.byType(TextField)) + const Offset(1, 3),
      kind: PointerDeviceKind.mouse,
      buttons: kTertiaryButton,
    );
    await tester.pumpAndSettle();
    expect(field.text, 'pastedone two');
    expect(field.selection, const TextSelection.collapsed(offset: 6));
  }, variant: linux);

  testWidgets('it is only of Linux', (tester) async {
    await show(tester);
    await doubleClick(tester, start(tester, find.text('message')));
    await tester.tap(find.byType(TextField), buttons: kTertiaryButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(selected, isEmpty);
    expect(field.text, 'one two');
  }, variant: TargetPlatformVariant.all(excluding: {TargetPlatform.linux}));
}
