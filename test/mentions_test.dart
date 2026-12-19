import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/widgets/mentions.dart';
import 'package:nerdz/widgets/message_view.dart';

TextEditingValue _at(String text, [int? cursor]) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: cursor ?? text.length),
);

void main() {
  test('an @ that starts a word, before the cursor, is a mention being typed', () {
    expect(mentionQueryOf(_at('@ness')), (start: 0, query: 'ness'));
    expect(mentionQueryOf(_at('hi @ness')), (start: 3, query: 'ness'));
    expect(mentionQueryOf(_at('hi\n@ne')), (start: 3, query: 'ne'));
    // the cursor in the middle of the name: what is before it
    expect(mentionQueryOf(_at('hi @nessuno', 6)), (start: 3, query: 'ne'));
  });

  test('an e-mail address, a lone @ or a finished word is not a mention', () {
    expect(mentionQueryOf(_at('me@nerdz.eu')), isNull);
    expect(mentionQueryOf(_at('hi @')), isNull);
    expect(mentionQueryOf(_at('hi @ness ')), isNull);
    expect(
      mentionQueryOf(const TextEditingValue(text: '@ness', selection: TextSelection(baseOffset: 0, extentOffset: 5))),
      isNull,
    );
  });

  test('a picked user becomes its BBCode, like on the website', () {
    final v = _at('hi @nes how are you', 7);
    final picked = applyMention(v, mentionQueryOf(v)!, 'nessuno');
    expect(picked.text, 'hi [user]nessuno[/user] how are you');
    expect(picked.selection.baseOffset, 'hi [user]nessuno[/user] '.length);

    final end = _at('@nes');
    final last = applyMention(end, mentionQueryOf(end)!, 'nessuno');
    expect(last.text, '[user]nessuno[/user] ');
    expect(last.selection.baseOffset, last.text.length);
  });

  testWidgets('formulas are typeset, invalid TeX shows its source', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: const Scaffold(
          body: MessageView(r'inline [m]x^2 + \frac{a}{b}[/m] and [math]\sum_{i=0}^n i[/math] [m]\frac{[/m]'),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(Math), findsWidgets);
    expect(find.textContaining(r'\frac{', findRichText: true), findsOneWidget);
  });
}
