import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api/models.dart';
import 'config.dart';
import 'ui/conversation_page.dart';
import 'ui/post_page.dart';
import 'ui/profile_page.dart';
import 'ui/project_page.dart';
import 'ui/search_page.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<T?> push<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

void openUser(BuildContext context, Object idOrName) => push(context, ProfilePage(id: idOrName));

void openProject(BuildContext context, Object idOrName) => push(context, ProjectPage(id: idOrName));

void openPost(BuildContext context, Post post, {bool focusComment = false}) =>
    push(context, PostPage(post: post, focusComment: focusComment));

void openPostRef(BuildContext context, BoardType type, Object board, int pid) =>
    push(context, PostPage.ref(type: type, board: board, pid: pid));

void openHashtag(BuildContext context, String tag) => push(context, SearchPage(initialQuery: '#$tag'));

void openConversation(BuildContext context, Info user) => push(context, ConversationPage(other: user));

/// NERDZ links are opened in the app: /user. /user.12 /project: /project:12
bool _openInternal(BuildContext context, Uri uri) {
  final site = Uri.parse(Config.siteUrl);
  final host = uri.host.toLowerCase();
  final isNerdz = host == site.host.toLowerCase() || host == 'nerdz.eu' || host.endsWith('.nerdz.eu');
  if (!isNerdz || uri.pathSegments.length != 1) return false;
  final seg = Uri.decodeComponent(uri.pathSegments.first);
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

Future<void> openUrl(BuildContext context, String url) async {
  var u = url.trim();
  if (!u.contains('://')) u = 'https://$u';
  final uri = Uri.tryParse(u);
  if (uri == null) return;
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
  push(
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
        child: Center(child: CachedNetworkImage(imageUrl: url, fit: BoxFit.contain)),
      ),
    ),
  );
}
