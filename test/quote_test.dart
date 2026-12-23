import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/post_page.dart';
import 'package:provider/provider.dart';

Map<String, dynamic> _info(int id, String username, {String type = 'user'}) => {
  'id': id,
  'name': username,
  'username': username,
  'website': '',
  'image': '',
  'closed': false,
  'type': type,
};

Post _post(String type) => Post.fromJson({
  'hpid': 8,
  'pid': 4,
  'message': 'the post',
  'time': '2026-12-13T08:10:00Z',
  'from': _info(1, 'tester'),
  'to': _info(1, 'tester', type: type),
  'type': type,
  'canComment': true,
});

class _FakeApi extends NerdzApi {
  new(this.type);

  final String type;
  final sent = <String>[];

  @override
  Future<UserProfile> me() async => UserProfile.fromJson({'info': _info(1, 'tester'), 'personal': <String, Object>{}});

  @override
  Future<Post> postOf(BoardType type, int boardId, int pid) async => _post(this.type);

  @override
  Future<List<Info>> mutedUsers(Post p) async => [];

  @override
  Future<Counts> markRead({Post? post}) async => Counts.fromJson({});

  Comment get _comment => Comment.fromJson({
    'hcid': 661554,
    'hpid': 8,
    'message': 'to quote',
    'time': '2026-12-13T08:12:00Z',
    'from': _info(2, 'bob'),
    'to': _info(1, 'tester'),
  });

  @override
  Future<List<Comment>> comments(Post p, {int? older, int n = 20}) async => [_comment];

  @override
  Future<Comment> newComment(Post p, String message) async {
    sent.add(message);
    return _comment;
  }
}

void main() {
  for (final (type, letter) in [('user', 'u'), ('project', 'p')]) {
    testWidgets('Quote writes the tag of the comment at the cursor: $type', (tester) async {
      final api = _FakeApi(type);
      final app = AppState(api)..me = await api.me();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<NerdzApi>.value(value: api),
            ChangeNotifierProvider<AppState>.value(value: app),
            ChangeNotifierProvider<NotificationCenter>(create: (_) => NotificationCenter(api)),
          ],
          child: MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: PostPage(post: _post(type)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'before\nafter');
      final field = tester.widget<TextField>(find.byType(TextField));
      field.controller!.selection = const TextSelection.collapsed(offset: 7);

      // the last menu: the one of the comment, after the one of the post
      await tester.tap(find.byTooltip('More').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quote'));
      await tester.pumpAndSettle();
      expect(field.controller!.text, 'before\n[quote=661554|$letter]\nafter');

      await tester.tap(find.byIcon(Icons.send));
      await tester.pumpAndSettle();
      expect(api.sent, ['before\n[quote=661554|$letter]\nafter']);
    });
  }
}
