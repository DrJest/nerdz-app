import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/state/page_spec.dart';
import 'package:nerdz/ui/feed_page.dart';
import 'package:nerdz/ui/notifications_page.dart';
import 'package:nerdz/ui/pms_page.dart';
import 'package:nerdz/ui/search_page.dart';
import 'package:nerdz/ui/settings_page.dart';
import 'package:nerdz/ui/wide_shell.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:nerdz/widgets/post_list.dart';
import 'package:nerdz/widgets/tour.dart';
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
  final _deck = Deck();

  /// The pages of the two layouts: with their keys they move from one to the other as they are.
  late final ShellPages _pages = (
    feed: FeedPage(key: GlobalKey(), controller: _feed),
    search: SearchPage(key: GlobalKey(), embedded: true),
    notifications: NotificationsPage(key: GlobalKey()),
    messages: PmsPage(key: GlobalKey()),
    me: MePage(key: GlobalKey()),
  );

  /// Inside the layout: it finds the columns.
  final GlobalKey _layout = GlobalKey();
  bool? _wide;

  /// The wide layout was shown: its columns stay when the window gets narrow.
  bool _wideBuilt = false;

  /// Waits for the window to rest, then for what is open over the app, to show the tour.
  Timer? _tour;

  /// The layout just got wide.
  bool _tourDue = false;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wide = isWide(context);
    if (wide != (_wide ?? false)) _tourDue = wide;
    // again at each change of the size
    _waitForTour();
    if (wide == _wide) return;
    final first = _wide == null;
    _wide = wide;
    if (wide) {
      _wideBuilt = true;
      unawaited(_deck.restore());
      if (!first) WidgetsBinding.instance.addPostFrameCallback((_) => _toWide());
      _toPane();
    } else if (!first) {
      _toTab();
      WidgetsBinding.instance.addPostFrameCallback((_) => _toNarrow());
    }
  }

  /// The tour, if the user wants it, over nothing else.
  Future<void> _offerTour() async {
    if (!mounted || !_tourDue) return;
    if (!context.read<AppState>().tourWanted) {
      _tourDue = false;
      return;
    }
    final over = rootRoutes.routes.whereType<PopupRoute<dynamic>>().lastOrNull ?? rootRoutes.pages.skip(1).lastOrNull;
    if (over != null) {
      await over.popped;
      if (mounted) _waitForTour();
      return;
    }
    _tourDue = false;
    await showTour(context);
  }

  void _waitForTour() {
    _tour?.cancel();
    _tour = _tourDue ? Timer(const Duration(milliseconds: 500), _offerTour) : null;
  }

  /// The tab of the narrow layout becomes a pane. No listener yet: this widget builds.
  void _toPane() {
    _deck
      ..view = DeckView.feed
      ..pane = switch (_tab) {
        1 => DeckPane.search,
        2 => DeckPane.notifications,
        3 => DeckPane.messages,
        4 => DeckPane.me,
        _ => null,
      };
  }

  void _toTab() {
    _tab = switch ((_deck.view, _deck.pane)) {
      (DeckView.settings, _) || (_, DeckPane.me) => 4,
      (_, DeckPane.search) => 1,
      (_, DeckPane.notifications) => 2,
      (_, DeckPane.messages) => 3,
      (_, null) => 0,
    };
  }

  /// The window got wide: the pages open over the tabs become a column. With something else on top (an edit, an image) they wait for it to close.
  void _toWide() {
    if (!mounted || _wide != true) return;
    // from the first column, wherever they were scrolled to
    _deck.revealStart();
    final open = rootRoutes.pages.skip(1).toList();
    if (open.isEmpty) return;
    final other = open.where((r) => r is! SpecRoute).lastOrNull;
    if (other != null) {
      unawaited(other.popped.then((_) => WidgetsBinding.instance.addPostFrameCallback((_) => _toWide())));
      return;
    }
    _deck.adopt(open.whereType<SpecRoute<dynamic>>().map((r) => r.moved()).toList());
    open.forEach(navigatorKey.currentState!.removeRoute);
  }

  /// The window got narrow: what the user was reading goes over the tabs.
  void _toNarrow() {
    if (!mounted || (_wide ?? true)) return;
    final nav = navigatorKey.currentState!;
    if (_deck.view != DeckView.feed) return;
    // a conversation goes over the list it was opened from
    final chat = _deck.pane == DeckPane.messages && _deck.reusable?.top.spec.kind == PageKind.conversation;
    if (_deck.pane == null || chat) _deck.release().map((r) => r.moved()).forEach(nav.push);
  }

  @override
  void dispose() {
    _tour?.cancel();
    _deck.dispose();
    _taps?.cancel();
    super.dispose();
  }

  void _openTarget(NotificationTarget t) {
    final ctx = _wide ?? false ? _layout.currentContext : navigatorKey.currentContext;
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
        final comment = at == null ? null : (at: at, from: null, fromName: username);
        openPostRef(ctx, type, board, pid, comment: comment);
      case UserTarget(:final username):
        openUser(ctx, username);
      case ProjectTarget(:final name):
        openProject(ctx, name);
      case NotificationsTarget():
        if (!(_wide ?? false)) {
          setState(() => _tab = 2);
        } else if (_deck.view != DeckView.feed || _deck.pane != DeckPane.notifications) {
          _deck.togglePane(DeckPane.notifications);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    return ChangeNotifierProvider<Deck>.value(
      value: _deck,
      child: Stack(
        key: _layout,
        fit: StackFit.expand,
        children: [
          if (_wideBuilt)
            Offstage(
              key: const ValueKey('wide'),
              offstage: !wide,
              child: TickerMode(
                enabled: wide,
                // hidden, it keeps a size that fits its columns
                child: OverflowBox(
                  minWidth: wide ? null : 1280,
                  maxWidth: wide ? null : 1280,
                  minHeight: wide ? null : 800,
                  maxHeight: wide ? null : 800,
                  // its buttons to write can be more than one, with the same tag
                  child: HeroMode(
                    enabled: false,
                    child: WideShell(pages: _pages, onHome: _feed.scrollToTop),
                  ),
                ),
              ),
            ),
          if (!wide) KeyedSubtree(key: const ValueKey('narrow'), child: _narrow(context)),
        ],
      ),
    );
  }

  Widget _narrow(BuildContext context) {
    final counts = context.watch<NotificationCenter>().counts;
    final (:feed, :search, :notifications, :messages, :me) = _pages;
    return Scaffold(
      body: IndexedStack(index: _tab, children: [feed, search, notifications, messages, me]),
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
      appBar: AppBar(title: const Text('Me'), actions: columnActions(context)),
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
              onTap: () => open<void>(context, const PageSpec(PageKind.bookmarks)),
            ),
            if (me != null) ...[
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: const Text('Projects I follow'),
                onTap: () => open<void>(context, const PageSpec(PageKind.followedProjects)),
              ),
              ListTile(
                leading: const Icon(Icons.create_new_folder_outlined),
                title: const Text('New project'),
                onTap: () async {
                  final project = await open<ProjectProfile>(context, const PageSpec(PageKind.newProject));
                  if (project != null && context.mounted) openProject(context, project.info.id);
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: const Text('Followers'),
                onTap: () => open<void>(context, PageSpec.people(me.info, 'followers')),
              ),
              ListTile(
                leading: const Icon(Icons.person_add_alt),
                title: const Text('Following'),
                onTap: () => open<void>(context, PageSpec.people(me.info, 'following/users')),
              ),
              ListTile(
                leading: const Icon(Icons.handshake_outlined),
                title: const Text('Friends'),
                onTap: () => open<void>(context, PageSpec.people(me.info, 'friends')),
              ),
            ],
            // the bar of the wide layout has them
            if (!isWide(context)) ...[
              const Divider(),
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                title: const Text('Settings'),
                onTap: () => push<void>(context, const SettingsPage()),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
