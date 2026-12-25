import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nerdz/api/auth.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/ui/account_settings_page.dart';

Map<String, dynamic> _info(int id, String username, {String type = 'user'}) => {
  'id': id,
  'name': username,
  'username': username,
  'website': '',
  'image': '',
  'closed': false,
  'type': type,
};

Map<String, dynamic> _post({int pid = 4, bool closed = false, String type = 'user'}) => {
  'hpid': 8,
  'pid': pid,
  'message': 'hello',
  'time': '2026-12-13T08:10:00Z',
  'lang': 'en',
  'news': false,
  'closed': closed,
  'from': _info(1, 'tester'),
  'to': type == 'project' ? _info(5, 'Proj', type: 'project') : _info(1, 'tester'),
  'type': type,
  'canComment': !closed,
  'canDelete': true,
  'revisions': 2,
};

class _MemoryStore extends TokenStore {
  @override
  Future<Tokens?> read() async => null;
  @override
  Future<void> write(Tokens? tokens) async {}
}

/// A request the fake server received.
typedef _Request = ({String method, String path, Map<String, String> query, Object? body});

/// The client of a fake server that answers [data] to every request and records them.
Future<(NerdzApi, List<_Request>)> _api(Object? Function(http.Request) data) async {
  final requests = <_Request>[];
  final client = MockClient((r) async {
    requests.add((
      method: r.method,
      path: r.url.path.replaceFirst(RegExp('^.*/v1'), ''),
      query: r.url.queryParameters,
      body: r.body.isEmpty ? null : jsonDecode(r.body),
    ));
    return http.Response(jsonEncode({'success': true, 'data': data(r), 'message': 'success'}), 200);
  });
  final api = NerdzApi(client: client, store: _MemoryStore());
  await api.setTokens(Tokens('token', 'refresh', DateTime.now().add(const Duration(hours: 1))));
  return (api, requests);
}

void main() {
  test('the answers of the media host do not change the format of the messages', () async {
    addTearDown(() => MessageFormat.markdown = false);
    MessageFormat.markdown = true;
    final (api, _) = await _api(
      (r) => r.url.path.endsWith('/media')
          ? <Object>[]
          : {'id': 'h5VNsYU', 'type': 'video', 'status': 'ready', 'url': 'https://i.nerdz.eu/h5VNsYU.webm'},
    );
    // what an upload does: it waits for the conversion, then writes the link of the video
    final video = await api.mediaFile('h5VNsYU');
    expect(video.markup(markdown: MessageFormat.markdown), 'https://i.nerdz.eu/h5VNsYU.webm');
    await api.myMedia();
    await api.deleteMedia('h5VNsYU');
    expect(MessageFormat.markdown, isTrue);
  });

  test('an expired session without a refresh token logs out', () async {
    final api = NerdzApi(client: MockClient((r) async => http.Response('{}', 500)), store: _MemoryStore());
    var unauthorized = 0;
    api.onUnauthorized = () => unauthorized++;
    await api.setTokens(Tokens('token', '', DateTime.now().subtract(const Duration(minutes: 1))));
    await expectLater(api.accessToken(), throwsA(isA<UnauthorizedException>()));
    expect((api.loggedIn, unauthorized), (false, 1));
  });

  test('only a refused refresh logs out, not an error of the server', () async {
    var status = 502;
    final api = NerdzApi(
      client: MockClient((r) async => http.Response('{"error": "invalid_grant"}', status)),
      store: _MemoryStore(),
    );
    await api.setTokens(Tokens('token', 'refresh', DateTime.now().subtract(const Duration(minutes: 1))));
    await expectLater(api.accessToken(), throwsA(isA<http.ClientException>()));
    expect(api.loggedIn, isTrue);
    status = 400;
    await expectLater(api.accessToken(), throwsA(isA<UnauthorizedException>()));
    expect(api.loggedIn, isFalse);
  });

  group('models', () {
    test('votes name the voter from (posts) or user (comments)', () {
      final post = Vote.fromJson({'from': _info(3, 'mitchell'), 'vote': 1});
      final comment = Vote.fromJson({'user': _info(4, 'Gaben'), 'vote': -1, 'hcid': 9});
      expect((post.user.username, post.vote), ('mitchell', 1));
      expect((comment.user.username, comment.vote), ('Gaben', -1));
    });

    test('revisions, trends and the revisions of a comment', () {
      final r = Revision.fromJson({'revNo': 1, 'message': 'first', 'time': '2026-12-13T08:10:00Z'});
      expect((r.revNo, r.message, r.time.toUtc()), (1, 'first', DateTime.utc(2026, 12, 13, 8, 10)));

      final t = Trends.fromJson({
        'popular': [
          {'tag': '#nerdz', 'posts': 12},
        ],
        'newest': [
          {'tag': '#Flutter', 'time': '2026-12-19T10:00:00Z', 'timestamp': 1},
        ],
      });
      expect((t.popular.single.name, t.popular.single.posts, t.popular.single.time), ('nerdz', 12, null));
      expect((t.newest.single.name, t.newest.single.time!.toUtc().hour), ('Flutter', 10));

      final c = Comment.fromJson({
        'hcid': 1,
        'hpid': 2,
        'message': 'm',
        'from': _info(1, 'a'),
        'to': _info(2, 'b'),
        'revisions': 3,
      });
      expect(c.revisions, 3);
    });

    test('settings: from the API and back, the contacts at the top level', () {
      final s = Settings.fromJson({
        'name': 'Paolo',
        'surname': 'G',
        'birthDate': '1990-02-28',
        'timezone': 'Europe/Rome',
        'lang': 'it',
        'boardLang': 'en',
        'private': false,
        'closed': true,
        'viewonline': true,
        'dateformat': 'd/m/Y',
        'biography': 'bio',
        'quotes': 'a\nb',
        'interests': ['go'],
        'website': 'https://nerdz.eu',
        'github': '',
        'languages': ['en', 'it'],
        'timezones': ['UTC', 'Europe/Rome'],
      });
      expect(s.contacts['website'], 'https://nerdz.eu');
      expect(s.contacts.keys, Settings.contactFields);
      expect(s.languages, ['en', 'it']);
      final json = s.toJson();
      expect(json['website'], 'https://nerdz.eu');
      expect(json['closed'], true);
      expect(json.containsKey('languages'), isFalse);
      expect(json.containsKey('contacts'), isFalse);
    });

    test('only the changed settings are sent', () {
      final original = Settings.fromJson({
        'name': 'Paolo',
        'interests': ['go'],
      });
      final current = Settings.fromJson({...original.toJson()})
        ..biography = 'new bio'
        ..closed = true
        ..interests = ['go', 'c']
        ..contacts = {'website': 'https://nerdz.eu'};
      expect(settingsChanges(original, current), {
        'biography': 'new bio',
        'closed': true,
        'interests': ['go', 'c'],
        'website': 'https://nerdz.eu',
      });
      expect(settingsChanges(original, Settings.fromJson(original.toJson())), isEmpty);
    });
  });

  group('client', () {
    test('a new post carries its language and news', () async {
      final (api, requests) = await _api((_) => _post());
      await api.newPost(BoardType.user, 1, 'hi', lang: 'it', news: true);
      await api.newPost(BoardType.project, 5, 'hi');
      expect(requests.first.path, '/users/1/posts');
      expect(requests.first.body, {'message': 'hi', 'lang': 'it', 'news': true});
      expect(requests[1].path, '/projects/5/posts');
      expect(requests[1].body, {'message': 'hi'});
    });

    test('close, mute, revisions and votes of a post', () async {
      final (api, requests) = await _api((r) {
        if (r.url.path.endsWith('/close')) return _post(closed: r.method == 'POST');
        if (r.url.path.endsWith('/votes')) {
          return [
            {'from': _info(3, 'mitchell'), 'vote': 1},
            {'from': _info(4, 'Gaben'), 'vote': 0},
          ];
        }
        if (r.url.path.endsWith('/mutes')) return [_info(3, 'mitchell')];
        if (r.url.path.endsWith('/revisions')) {
          return [
            {'revNo': 1, 'message': 'old', 'time': '2026-12-13T08:10:00Z'},
          ];
        }
        return null;
      });
      final post = Post.fromJson(_post(type: 'project'));
      final closed = await api.close(post, true);
      expect((closed.closed, closed.canComment), (true, false));
      expect((await api.close(post, false)).closed, isFalse);
      await api.mute(post, 3, true);
      await api.mute(post, 3, false);
      expect((await api.mutedUsers(post)).single.id, 3);
      expect((await api.postRevisions(post)).single.message, 'old');
      // a vote taken back is not a vote
      expect((await api.postVotes(post)).map((v) => v.user.username), ['mitchell']);
      final c = Comment.fromJson({'hcid': 7, 'hpid': 8, 'message': '', 'from': _info(1, 'a'), 'to': _info(1, 'a')});
      await api.commentRevisions(post, c);

      expect(requests.map((r) => '${r.method} ${r.path}'), [
        'POST /projects/5/posts/4/close',
        'DELETE /projects/5/posts/4/close',
        'POST /projects/5/posts/4/locks/3',
        'DELETE /projects/5/posts/4/locks/3',
        'GET /projects/5/posts/4/mutes',
        'GET /projects/5/posts/4/revisions',
        'GET /projects/5/posts/4/votes',
        'GET /projects/5/posts/4/comments/7/revisions',
      ]);
    });

    test('settings, lists and projects', () async {
      final (api, requests) = await _api((r) {
        final path = r.url.path;
        if (path.endsWith('/me/settings')) {
          return {
            'name': 'Paolo',
            'languages': <String>['en'],
          };
        }
        if (path.contains('/members/')) {
          return [
            {'info': _info(3, 'mitchell')},
          ];
        }
        if (path.endsWith('/me/blacklist')) {
          return [
            {'info': _info(4, 'Gaben')},
          ];
        }
        if (r.method == 'DELETE') return null;
        return {
          'info': _info(9, 'New', type: 'project'),
          'details': {'owner': true},
        };
      });
      expect((await api.settings()).name, 'Paolo');
      await api.updateSettings({'biography': 'b'});
      expect((await api.myList('blacklist')).single.username, 'Gaben');
      final p = await api.createProject({'name': 'New', 'description': 'd'});
      expect((p.info.id, p.details!.owner), (9, true));
      await api.updateProject(9, {'open': true});
      expect((await api.setMember(9, 3, true)).single.id, 3);
      await api.setMember(9, 3, false);
      await api.deleteProject(9);

      expect(requests.map((r) => '${r.method} ${r.path}'), [
        'GET /me/settings',
        'PUT /me/settings',
        'GET /me/blacklist',
        'POST /projects',
        'PUT /projects/9',
        'POST /projects/9/members/3',
        'DELETE /projects/9/members/3',
        'DELETE /projects/9',
      ]);
      expect(requests[1].body, {'biography': 'b'});
      expect(requests[3].body, {'name': 'New', 'description': 'd'});
      expect(requests[4].body, {'open': true});
    });

    test('directories and trends', () async {
      final (api, requests) = await _api((r) {
        if (r.url.path.endsWith('/trends')) return {'popular': <Object>[], 'newest': <Object>[]};
        if (r.url.path.endsWith('/projects')) {
          return [
            {'info': _info(2, 'P', type: 'project')},
          ];
        }
        return [
          {'info': _info(1, 'tester'), 'personal': <String, Object>{}},
        ];
      });
      expect((await api.usersDirectory(order: 'last', offset: 30)).single.info.username, 'tester');
      expect((await api.projectsDirectory()).single.info.isProject, isTrue);
      expect((await api.trends()).popular, isEmpty);
      expect(requests.first.path, '/search/users');
      expect(requests.first.query, {'order': 'last', 'offset': '30', 'n': '30'});
      expect(requests[1].query, {'order': 'name', 'offset': '0', 'n': '30'});
      expect(requests[2].path, '/search/trends');
    });
  });

  test('the media host does not name the format of the messages, and does not change it', () async {
    addTearDown(() => MessageFormat.markdown = false);
    final media = {'id': 'h5VNsYU', 'type': 'video', 'status': 'ready', 'url': 'https://i.nerdz.eu/h5VNsYU.webm'};
    final api = NerdzApi(
      client: MockClient((r) async {
        final host = r.url.path.startsWith('/v1/media');
        final data = switch (r.url.path) {
          '/v1/media' => [media],
          '/v1/media/h5VNsYU' => media,
          _ => <Object>[],
        };
        return http.Response(
          jsonEncode({'success': true, 'data': data}),
          200,
          headers: {if (!host) MessageFormat.header: 'markdown'},
        );
      }),
      store: _MemoryStore(),
    );
    await api.setTokens(Tokens('a', 'r', DateTime.now().add(const Duration(hours: 1))));
    await api.userMedia(1);
    expect(MessageFormat.markdown, isTrue);
    // asked again and again while a video is converted
    final video = await api.mediaFile('h5VNsYU');
    expect(video.markup(markdown: MessageFormat.markdown), 'https://i.nerdz.eu/h5VNsYU.webm');
    await api.myMedia();
    await api.deleteMedia('h5VNsYU');
    expect(MessageFormat.markdown, isTrue);
  });
}
