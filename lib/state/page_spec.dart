import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/ui/bookmarks_page.dart';
import 'package:nerdz/ui/conversation_page.dart';
import 'package:nerdz/ui/directory_page.dart';
import 'package:nerdz/ui/media_page.dart';
import 'package:nerdz/ui/people_page.dart';
import 'package:nerdz/ui/post_page.dart';
import 'package:nerdz/ui/profile_page.dart';
import 'package:nerdz/ui/project_form_page.dart';
import 'package:nerdz/ui/project_page.dart';
import 'package:nerdz/ui/search_page.dart';

enum PageKind {
  post,
  user,
  project,
  search,
  bookmarks,
  people,
  followedProjects,
  users,
  projects,
  newProject,
  conversation,
  media,
}

/// The name of a post's page: its board (name or id) and pid.
String postPageName(BoardType type, Object board, int pid) =>
    'post:${type == BoardType.project ? 'project' : 'user'}:${'$board'.toLowerCase()}:$pid';

/// What a page shows. In the wide layout a page can be a column, and the persistent columns are saved
/// as their specs.
class PageSpec {
  const new(this.kind, {this.board = '', this.label = '', this.type = BoardType.user, this.pid = 0});

  const new user(Object idOrName) : this(PageKind.user, board: idOrName);
  const new project(Object idOrName) : this(PageKind.project, board: idOrName, type: BoardType.project);
  const new search(String query) : this(PageKind.search, label: query);

  /// [label] names the post's board when [board] is an id.
  const new post(BoardType type, Object board, int pid, {String label = ''})
    : this(PageKind.post, type: type, board: board, pid: pid, label: label);

  /// A list of the users (or projects) related to a board: [what] is the one of the API.
  new people(Info info, String what)
    : this(PageKind.people, board: info.id, type: info.type, label: '${info.handle}\n$what');

  /// The private messages with [other].
  new conversation(Info other) : this(PageKind.conversation, board: other.id, label: other.username);

  /// The images and videos of [user].
  new media(Info user) : this(PageKind.media, board: user.id, label: user.username);

  /// Null if [json] is not one of a spec.
  static PageSpec? decode(String json) {
    try {
      final j = jsonDecode(json) as Map<String, dynamic>;
      return PageSpec(
        PageKind.values.byName(j['kind'] as String),
        board: j['board'] as Object,
        label: j['label'] as String,
        type: BoardType.values.byName(j['type'] as String),
        pid: j['pid'] as int,
      );
    } on Object catch (_) {
      return null;
    }
  }

  final PageKind kind;

  /// The id or the name of the user or of the project.
  final Object board;
  final String label;
  final BoardType type;
  final int pid;

  String encode() => jsonEncode({'kind': kind.name, 'board': board, 'label': label, 'type': type.name, 'pid': pid});

  /// The same for the pages that show the same thing. Null: the content changes (a search), or
  /// there can be many.
  String? get name => switch (kind) {
    PageKind.post => postPageName(type, label.isEmpty ? board : label, pid),
    PageKind.search || PageKind.newProject => null,
    PageKind.people => 'people:${type.name}:$board:$label',
    _ => '${kind.name}:${'$board'.toLowerCase()}',
  };

  /// Its column can come back at the next start.
  bool get canSave => kind != PageKind.newProject;

  Widget build(Key key) => switch (kind) {
    PageKind.post => PostPage.ref(key: key, type: type, board: board, pid: pid),
    PageKind.user => ProfilePage(key: key, id: board),
    PageKind.project => ProjectPage(key: key, id: board),
    PageKind.search => SearchPage(key: key, initialQuery: label),
    PageKind.bookmarks => BookmarksPage(key: key),
    PageKind.people => _people(key),
    PageKind.followedProjects => PeoplePage(
      key: key,
      title: 'Projects I follow',
      load: (api) => api.followedProjects(),
    ),
    PageKind.users => DirectoryPage.users(key: key),
    PageKind.projects => DirectoryPage.projects(key: key),
    PageKind.newProject => ProjectFormPage(key: key),
    PageKind.conversation => ConversationPage(key: key, other: _user),
    PageKind.media => MediaPage(key: key, user: _user),
  };

  /// The user, as far as the spec knows: the id and the username.
  Info get _user =>
      Info(id: board as int, name: '', username: label, website: '', image: '', closed: false, type: BoardType.user);

  Widget _people(Key key) {
    final [handle, what] = label.split('\n');
    return PeoplePage(
      key: key,
      title: '$handle · ${what.split('/').first}',
      load: (api) => type == BoardType.project ? api.projectList(board, what) : api.userList(board, what),
    );
  }
}

typedef KeyedPage = Widget Function(Key key);

/// The route of a page that can move between the navigator of the app (narrow layout) and the one
/// of a column (wide layout): the key of the page keeps its state.
class SpecRoute<T> extends MaterialPageRoute<T> {
  new(PageSpec spec, KeyedPage page, {GlobalKey? key}) : this._(spec, page, key ?? GlobalKey());

  new _(this.spec, this.page, this.pageKey)
    : super(
        builder: (_) => page(pageKey),
        settings: RouteSettings(name: spec.name),
      );

  /// Changes when the page does (another search).
  PageSpec spec;
  final KeyedPage page;
  final GlobalKey pageKey;

  /// The same page, for another navigator.
  SpecRoute<void> moved() => SpecRoute<void>(spec, page, key: pageKey);
}

/// The routes of a navigator, from the bottom.
class RouteStack extends NavigatorObserver {
  final routes = <Route<dynamic>>[];

  Iterable<PageRoute<dynamic>> get pages => routes.whereType<PageRoute<dynamic>>();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : routes.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) routes[i] = newRoute;
  }
}
