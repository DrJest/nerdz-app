import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/state/reaction_set.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/widgets/mentions.dart';
import 'package:nerdz/widgets/message_view.dart';
import 'package:nerdz/widgets/reactions.dart';
import 'package:provider/provider.dart';

ReactionImage _image(String name) => ReactionImage.fromJson({'name': name, 'url': 'https://i.test/$name.webp'});

TextEditingValue _at(String text) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: text.length),
);

void main() {
  setUp(() => MessageFormat.markdown = true);
  tearDown(() => MessageFormat.markdown = false);

  test('what is the name of a reaction, as on the website', () {
    List<String?> names(String s) => [for (final m in inlineReaction.allMatches(s)) m[1]];
    expect(names('look :nessy:, :party_cat:'), ['nessy', 'party_cat']);
    expect(names(':nessy::nessy:'), ['nessy', 'nessy']);
    expect(names('a:nessy: :nessy:a :Nessy: 10:30:45 : nessy: è:nessy:'), isEmpty);
    // plain text keeps the name
    expect(notificationPreview('hi **:party_cat:**'), 'hi :party_cat:');
  });

  testWidgets('a known name is its image, any other text; the set is loaded when needed', (tester) async {
    var loads = 0;
    final set = ReactionSet(() async {
      loads++;
      return [_image('nessy')];
    });
    Future<void> show(String message) => tester.pumpWidget(
      ChangeNotifierProvider<ReactionSet>.value(
        value: set,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: MessageView(message)),
        ),
      ),
    );
    await show('no names here');
    expect(loads, 0);
    await show('look **:nessy:** and :unknown: `:nessy:`');
    await tester.pump();
    expect(loads, 1);
    expect(find.byType(ReactionPicture), findsOneWidget);
    expect(find.textContaining(':unknown:', findRichText: true), findsWidgets);
    // an unknown name is not asked at every build
    await show('again :unknown:');
    await tester.pump();
    expect(loads, 1);
  });

  test('the name being typed', () {
    expect(reactionQueryOf(_at('hi :ne')), (start: 3, query: 'ne'));
    expect(reactionQueryOf(_at(':nessy::pa')), (start: 7, query: 'pa'));
    for (final s in [':p', 'https://x', '10:30', ':nessy:', 'a:ne', ':ne ']) {
      expect(reactionQueryOf(_at(s)), isNull, reason: s);
    }
    final v = _at('hi :ne');
    final picked = applyReaction(v, reactionQueryOf(v)!, 'nessy');
    expect(picked.text, 'hi :nessy: ');
    expect(picked.selection.baseOffset, picked.text.length);
  });

  testWidgets('a suggested reaction is written', (tester) async {
    final set = ReactionSet(() async => [_image('minnesota'), _image('nessy')]);
    final text = TextEditingController();
    addTearDown(text.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<ReactionSet>.value(
        value: set,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(
            body: Column(
              children: [
                TextField(controller: text),
                ReactionSuggestions(controller: text),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'wow :nes');
    await tester.pump();
    await tester.pump();
    expect(set.find('nes').map((i) => i.name), ['nessy', 'minnesota']);
    await tester.tap(find.byKey(const ValueKey('suggest-nessy')));
    expect(text.text, 'wow :nessy: ');
  });
}
