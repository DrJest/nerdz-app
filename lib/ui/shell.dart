import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/ui/bookmarks_page.dart';
import 'package:nerdz/ui/feed_page.dart';
import 'package:nerdz/ui/notifications_page.dart';
import 'package:nerdz/ui/people_page.dart';
import 'package:nerdz/ui/pms_page.dart';
import 'package:nerdz/ui/project_form_page.dart';
import 'package:nerdz/ui/search_page.dart';
import 'package:nerdz/ui/settings_page.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:nerdz/widgets/post_list.dart';
import 'package:nerdz/widgets/whats_new.dart';
import 'package:provider/provider.dart';

/// The logged in app: home, search, notifications, messages and the user's own section.
class Shell extends StatefulWidget {
  const new({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  final _feed = PostListController();
  StreamSubscription<NotificationTarget>? _taps;

  @override
  void initState() {
    super.initState();
    final center = context.read<NotificationCenter>();
    unawaited(center.start(enabled: context.read<AppState>().notificationsEnabled));
    _taps = center.taps.listen(_openTarget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showWhatsNew());
  }

  /// The changelog, once, after an update.
  void _showWhatsNew() {
    final app = context.read<AppState>();
    final (release, notes) = (app.release, app.whatsNew);
    if (!mounted || release == null || notes == null) return;
    app.whatsNewShown();
    showWhatsNew(context, release, notes);
  }

  @override
  void dispose() {
    _taps?.cancel();
    super.dispose();
  }

  void _openTarget(NotificationTarget t) {
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return;
    switch (t) {
      case ConversationTarget(:final username):
        context
            .read<NerdzApi>()
            .user(username)
            .then((u) {
              if (ctx.mounted) openConversation(ctx, u.info);
            })
            .catchError((Object _) {
              // the user does not exist anymore: nothing to open
            });
      case PostTarget(:final type, :final board, :final pid, :final at, :final username):
        openPostRef(ctx, type, board, pid, at: at, fromName: username);
      case UserTarget(:final username):
        openUser(ctx, username);
      case ProjectTarget(:final name):
        openProject(ctx, name);
      case NotificationsTarget():
        setState(() => _tab = 2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = context.watch<NotificationCenter>().counts;
    final pages = [
      FeedPage(controller: _feed),
      const SearchPage(embedded: true),
      const NotificationsPage(),
      const PmsPage(),
      const MePage(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        onDestinationSelected: (i) {
          if (i == _tab && i == 0) _feed.scrollToTop();
          setState(() => _tab = i);
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          const NavigationDestination(icon: Icon(Icons.search), label: 'Search'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: counts.notifications > 0,
              label: Text('${counts.notifications}'),
              child: const Icon(Icons.notifications_outlined),
            ),
            selectedIcon: const Icon(Icons.notifications),
            label: 'Notifications',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: counts.pms > 0,
              label: Text('${counts.pms}'),
              child: const Icon(Icons.mail_outline),
            ),
            selectedIcon: const Icon(Icons.mail),
            label: 'Messages',
          ),
          const NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Me'),
        ],
      ),
    );
  }
}

/// The section of the current user.
class MePage extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final me = app.me;
    return Scaffold(
      appBar: AppBar(title: const Text('Me')),
      body: RefreshIndicator(
        onRefresh: app.refreshMe,
        child: ListView(
          children: [
            if (me != null)
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                leading: Avatar(info: me.info, size: 56),
                title: Text(me.info.username, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                subtitle: Text(me.fullName.isEmpty ? 'View your profile' : me.fullName),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openUser(context, me.info.id),
              ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.bookmark_border),
              title: const Text('Bookmarks'),
              onTap: () => push<void>(context, const BookmarksPage()),
            ),
            if (me != null) ...[
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: const Text('Projects I follow'),
                onTap: () =>
                    push<void>(context, PeoplePage(title: 'Projects I follow', load: (api) => api.followedProjects())),
              ),
              ListTile(
                leading: const Icon(Icons.create_new_folder_outlined),
                title: const Text('New project'),
                onTap: () async {
                  final project = await push<ProjectProfile>(context, const ProjectFormPage());
                  if (project != null && context.mounted) openProject(context, project.info.id);
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: const Text('Followers'),
                onTap: () => push<void>(context, PeoplePage.user(me.info, 'followers')),
              ),
              ListTile(
                leading: const Icon(Icons.person_add_alt),
                title: const Text('Following'),
                onTap: () => push<void>(context, PeoplePage.user(me.info, 'following/users')),
              ),
              ListTile(
                leading: const Icon(Icons.handshake_outlined),
                title: const Text('Friends'),
                onTap: () => push<void>(context, PeoplePage.user(me.info, 'friends')),
              ),
            ],
            const Divider(),
            ListTile(
              leading: const Icon(Icons.settings_outlined),
              title: const Text('Settings'),
              onTap: () => push<void>(context, const SettingsPage()),
            ),
          ],
        ),
      ),
    );
  }
}
