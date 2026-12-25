import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/state/notification_center.dart';

Map<String, dynamic> _info(int id, String username, {String type = 'user'}) => {
  'id': id,
  'owner': null,
  'name': username,
  'username': username,
  'website': '',
  'image': 'https://www.gravatar.com/avatar/abc',
  'closed': false,
  'type': type,
  'board': 'https://www.nerdz.eu/$username.',
};

void main() {
  test('the plain texts of a profile are unescaped, its Markdown biography is not', () {
    final u = UserProfile.fromJson({
      'info': _info(1, 'tester'),
      'contacts': {'website': 'https://example.com/?a=1&amp;b=2'},
      'personal': {
        'name': 'Conan',
        'surname': 'O&#039;Brien',
        'biography': '`&quot;`',
        'quotes': ['&quot;Hello&quot;', ''],
        'interests': ['R&amp;D'],
      },
    });
    expect(u.quotes, ['"Hello"']);
    expect(u.fullName, "Conan O'Brien");
    expect(u.interests, ['R&D']);
    expect(u.contacts['website'], 'https://example.com/?a=1&b=2');
    expect(u.biography, '`&quot;`');
  });

  test('post from the API JSON', () {
    final p = Post.fromJson({
      'hpid': 8,
      'pid': 4,
      'message': 'Hello from the [b]NERDZ app[/b]! #flutter',
      'time': '2026-12-13T08:10:00.5Z',
      'lang': 'en',
      'news': false,
      'closed': false,
      'from': _info(1, 'tester'),
      'to': _info(1, 'tester'),
      'rate': 2,
      'comments': 3,
      'type': 'user',
      'canComment': true,
      'canBookmark': false,
      'canLurk': true,
      'canEdit': true,
      'canDelete': true,
      'vote': 1,
      'locked': false,
    });
    expect(p.pid, 4);
    expect(p.comments, 3);
    expect(p.vote, 1);
    expect(p.bookmarked, isTrue);
    expect(p.lurked, isFalse);
    expect(p.onOwnBoard, isTrue);
    expect(p.isProject, isFalse);
    expect(p.time.toUtc(), DateTime.utc(2026, 12, 13, 8, 10, 0, 500));
  });

  test('conversation: the other user and the unread flag', () {
    final c = Conversation.fromJson({
      'from': _info(7, 'grace'),
      'to': _info(1, 'tester'),
      'lastMessage': 'hi',
      'time': '2026-12-13T08:00:00Z',
      'toRead': true,
    });
    expect(c.other(1).username, 'grace');
    expect(c.other(7).username, 'tester');
    expect(c.unread, isTrue);
  });

  test('avatar size and identicon fallback', () {
    // the names are sent escaped
    final quoted = Info.fromJson({..._info(1, 'tester'), 'username': 'O&#039;Brien', 'name': 'A &amp; B'});
    expect((quoted.username, quoted.name), ("O'Brien", 'A & B'));
    final i = Info.fromJson(_info(1, 'tester'));
    final u = Uri.parse(i.avatar(64));
    expect(u.queryParameters['s'], '64');
    expect(u.queryParameters['d'], 'identicon');
  });

  test('avatar on the media host, at the size that fits', () {
    Info info(String image) => Info.fromJson({..._info(1, 'tester'), 'image': image});
    final mine = info('https://i.nerdz.eu/aB3xK9q.256.webp');
    expect(mine.avatar(56), 'https://i.nerdz.eu/aB3xK9q.64.webp');
    expect(mine.avatar(80), 'https://i.nerdz.eu/aB3xK9q.128.webp');
    expect(mine.avatar(500), 'https://i.nerdz.eu/aB3xK9q.256.webp');
    expect(mine.hasDefaultAvatar, isFalse);
    expect(info('https://i.nerdz.eu/avatar.256.webp').hasDefaultAvatar, isTrue);
    // the photo of a project, a file of the media host as any other
    expect(info('https://i.nerdz.eu/aB3xK9q.webp').avatar(), 'https://i.nerdz.eu/aB3xK9q.webp');
  });

  group('live events', () {
    test('read events say what was read, and go to the right list', () {
      final pms = LiveEvent({'type': 'read', 'what': 'pm'});
      expect(pms.isRead, isTrue);
      expect(pms.aboutPms, isTrue);
      final notifications = LiveEvent({'type': 'read', 'what': 'notification'});
      expect(notifications.isRead, isTrue);
      expect(notifications.aboutPms, isFalse);
      expect(LiveEvent({'type': 'pm', 'username': 'ada'}).aboutPms, isTrue);
      expect(LiveEvent({'type': 'user_comment'}).isRead, isFalse);
    });

    test('posts and mentions show the preview of their text', () {
      final post = LiveEvent({'type': 'user_post', 'username': 'ada', 'message': 'hi [spoiler]x[/spoiler]there'});
      expect(post.describe(), ('ada wrote on your profile', 'hi there'));
      final mention = LiveEvent({'type': 'project_mention', 'username': 'ada'});
      expect(mention.describe(), ('ada mentioned you', 'ada mentioned you'));
    });

    test('notifications from the API carry the preview', () {
      final n = NotificationItem.fromJson({
        'type': 'user_comment',
        'from': {'id': 5, 'username': 'ada'},
        'board': {'type': 'user', 'id': 1, 'name': 'tester'},
        'pid': 3,
        'hpid': 7,
        'time': '2026-12-13T10:00:00Z',
        'read': false,
        'count': 1,
        'others': <String>[],
        'preview': 'can you check?',
        'previewFrom': 'ada',
      });
      expect((n.preview, n.previewFrom), ('can you check?', 'ada'));
      final mention = NotificationItem.fromJson({
        'type': 'user_mention',
        'board': {'type': 'user', 'id': 1, 'name': 'tester'},
        'pid': 3,
        'hpid': 7,
      });
      expect(n.samePost(mention), isTrue);
    });

    test('comment text and target', () {
      final data = {
        'type': 'project_comment',
        'username': 'ada',
        'project': 'compilers',
        'pid': '1',
        'message': 'nice [b]one[/b]',
      };
      final (title, body) = LiveEvent(data).describe();
      expect(title, 'ada commented in compilers');
      expect(body, 'nice one');
      final t = NotificationTarget.fromData(data);
      expect(
        t,
        isA<PostTarget>()
            .having((p) => p.type, 'type', BoardType.project)
            .having((p) => p.board, 'board', 'compilers')
            .having((p) => p.pid, 'pid', 1),
      );
    });

    test('a comment leads to itself: its time and author; a post to the post', () {
      final t = NotificationTarget.fromData({
        'type': 'user_comment',
        'username': 'ada',
        'profile': 'tester',
        'pid': '5',
        'timestamp': '1765802734.527705',
      });
      expect(
        t,
        isA<PostTarget>()
            .having((p) => p.focus?.at?.toUtc(), 'at', DateTime.utc(2025, 12, 15, 12, 45, 34, 527, 705))
            .having((p) => p.focus?.fromName, 'fromName', 'ada'),
      );
      final post = NotificationTarget.fromData({
        'type': 'user_post',
        'username': 'ada',
        'profile': 'tester',
        'pid': '6',
        'timestamp': '1765802734',
      });
      expect(post, isA<PostTarget>().having((p) => p.focus, 'focus', isNull));
    });

    test('a private message opens the conversation', () {
      final t = NotificationTarget.fromData({'type': 'pm', 'username': 'linus', 'message': 'ping'});
      expect(t, isA<ConversationTarget>());
    });

    test('a reaction leads to its message; the votes to who voted', () {
      final reaction = {'type': 'user_reaction', 'username': 'ada', 'profile': 'tester', 'pid': '5', 'message': 'hi'};
      expect(LiveEvent(reaction).describe(), ('ada reacted to your post', 'hi'));
      expect(
        NotificationTarget.fromData(reaction),
        isA<PostTarget>().having((p) => p.focus?.hcid, 'hcid', isNull).having((p) => p.focus?.votes, 'votes', isFalse),
      );
      final votes = {'type': 'project_votes', 'project': 'compilers', 'pid': '1', 'hcid': '9', 'votes': '15'};
      expect(LiveEvent(votes).describe().$1, 'Your comment received 15 votes');
      expect(
        NotificationTarget.fromData(votes),
        isA<PostTarget>()
            .having((p) => p.type, 'type', BoardType.project)
            .having((p) => p.focus?.hcid, 'hcid', 9)
            .having((p) => p.focus?.votes, 'votes', isTrue),
      );
      final pm = {'type': 'pm_reaction', 'username': 'ada'};
      expect(LiveEvent(pm).describe().$1, 'ada reacted to your message');
      expect(NotificationTarget.fromData(pm), isA<ConversationTarget>());
    });

    test('post keys of the open post', () {
      expect(NotificationCenter.postKey(false, 'Tester', 4), 'tester.4');
      expect(NotificationCenter.postKey(true, 'compilers', 1), 'compilers:1');
    });
  });
}
