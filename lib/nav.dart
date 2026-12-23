import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/config.dart';
import 'package:nerdz/ui/conversation_page.dart';
import 'package:nerdz/ui/post_page.dart';
import 'package:nerdz/ui/profile_page.dart';
import 'package:nerdz/ui/project_page.dart';
import 'package:nerdz/ui/search_page.dart';
import 'package:nerdz/ui/video_page.dart';
import 'package:url_launcher/url_launcher.dart';

final navigatorKey = GlobalKey<NavigatorState>();

/// Opens [page]. A page with a [name] (what it shows: a post, a conversation) is not opened on
/// top of itself: back leads to the page before it, not to a copy.
Future<T?> push<T>(BuildContext context, Widget page, {String? name}) {
  final nav = Navigator.of(context);
  if (name != null && _top(nav) == name) return Future<T?>.value();
  return nav.push<T>(
    MaterialPageRoute(
      builder: (_) => page,
      settings: RouteSettings(name: name),
    ),
  );
}

/// The name of the page on top (popUntil with a predicate that is true at once pops nothing).
String? _top(NavigatorState nav) {
  String? name;
  nav.popUntil((route) {
    name = route.settings.name;
    return true;
  });
  return name;
}

/// The name of a post's page: its board (name or id) and pid.
String postPageName(BoardType type, Object board, int pid) =>
    'post:${type == BoardType.project ? 'project' : 'user'}:${'$board'.toLowerCase()}:$pid';

/// The name of the conversation with [username].
String conversationPageName(String username) => 'pm:${username.toLowerCase()}';

void openUser(BuildContext context, Object idOrName) => push<void>(context, ProfilePage(id: idOrName));

void openProject(BuildContext context, Object idOrName) => push<void>(context, ProjectPage(id: idOrName));

void openPost(BuildContext context, Post post, {bool focusComment = false}) => push<void>(
  context,
  PostPage(post: post, focusComment: focusComment),
  name: postPageName(post.type, post.to.handle, post.pid),
);

/// Opens a post by reference. [boardName] names its page when [board] is an id. [at] and its
/// author ([from], or [fromName]) name the comment a notification is about: the page scrolls to it.
void openPostRef(
  BuildContext context,
  BoardType type,
  Object board,
  int pid, {
  String? boardName,
  DateTime? at,
  int? from,
  String? fromName,
}) => push<void>(
  context,
  PostPage.ref(type: type, board: board, pid: pid, focusAt: at, focusFrom: from, focusFromName: fromName),
  name: postPageName(type, boardName ?? board, pid),
);

void openHashtag(BuildContext context, String tag) => push<void>(context, SearchPage(initialQuery: '#$tag'));

Future<void> openConversation(BuildContext context, Info user) =>
    push<void>(context, ConversationPage(other: user), name: conversationPageName(user.username));

/// NERDZ links are opened in the app: /user. /user.12 /project: /project:12
bool _openInternal(BuildContext context, Uri uri) {
  final site = Uri.parse(Config.siteUrl);
  final host = uri.host.toLowerCase();
  final isNerdz = host == site.host.toLowerCase() || host == 'nerdz.eu' || host.endsWith('.nerdz.eu');
  if (!isNerdz || uri.pathSegments.length != 1) return false;
  // already decoded: decoding again changes "%25" and throws on a lone "%"
  final seg = uri.pathSegments.first;
  final user = RegExp(r'^(.+)\.(\d+)?$').firstMatch(seg);
  if (user != null) {
    final pid = int.tryParse(user[2] ?? '');
    pid == null ? openUser(context, user[1]!) : openPostRef(context, BoardType.user, user[1]!, pid);
    return true;
  }
  final project = RegExp(r'^(.+):(\d+)?$').firstMatch(seg);
  if (project != null) {
    final pid = int.tryParse(project[2] ?? '');
    pid == null ? openProject(context, project[1]!) : openPostRef(context, BoardType.project, project[1]!, pid);
    return true;
  }
  return false;
}

const _openableSchemes = {'http', 'https', 'mailto'};

/// The videos of the media host are WebM: only the Android player reads them (not the one of iOS,
/// and Linux has none). Elsewhere they play in the browser.
bool get _playsVideos => defaultTargetPlatform == TargetPlatform.android;

/// Opens a link: what is on NERDZ in the app (a video of the media host too, unless [inBrowser]),
/// the rest in the browser.
Future<void> openUrl(BuildContext context, String url, {bool inBrowser = false}) async {
  var u = url.trim();
  if (!u.contains('://')) u = 'https://$u';
  final uri = Uri.tryParse(u);
  // links come from what users write: only web pages and mail, not the deep links of other apps
  // (intent:, file:, myapp://...) that a link text could hide
  if (uri == null || !_openableSchemes.contains(uri.scheme.toLowerCase())) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cannot open $url')));
    return;
  }
  if (!inBrowser && _playsVideos && mediaVideoId(u) != null) {
    await push<void>(context, VideoPage(url: u));
    return;
  }
  if (_openInternal(context, uri)) return;
  if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cannot open $url')));
  }
}

/// The web address of a post, for sharing.
String webUrlOf(Post p) {
  final board = Uri.encodeComponent(p.to.handle);
  return '${Config.siteUrl}/$board${p.isProject ? ':' : '.'}${p.pid}';
}

String webUrlOfBoard(Info info) => '${Config.siteUrl}/${Uri.encodeComponent(info.handle)}${info.isProject ? ':' : '.'}';

void openImage(BuildContext context, String url) {
  push<void>(
    context,
    Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [IconButton(icon: const Icon(Icons.open_in_browser), onPressed: () => openUrl(context, url))],
      ),
      body: InteractiveViewer(
        maxScale: 6,
        child: Center(
          child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain),
        ),
      ),
    ),
  );
}
