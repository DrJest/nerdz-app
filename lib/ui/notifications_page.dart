import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:provider/provider.dart';

/// The notifications: comments, posts on the profile, mentions, followers, projects.
class NotificationsPage extends StatefulWidget {
  const new({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _items = <NotificationItem>[];
  bool _loading = false;
  bool _done = false;
  Object? _error;
  StreamSubscription<LiveEvent>? _live;
  final _scroll = ScrollController();

  NerdzApi get api => context.read<NerdzApi>();

  @override
  void initState() {
    super.initState();
    _refresh();
    _live = context.read<NotificationCenter>().events.where((e) => e.type != 'pm').listen((_) => _refresh());
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _more();
    });
  }

  @override
  void dispose() {
    _live?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    _items.clear();
    _done = false;
    await _more();
  }

  Future<void> _more() async {
    if (_loading || _done) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await api.notifications(before: _items.isEmpty ? null : _items.last.time);
      if (!mounted) return;
      setState(() {
        _items.addAll(page);
        _done = page.length < 30;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markAllRead() async {
    try {
      final counts = await api.markRead();
      if (!mounted) return;
      context.read<NotificationCenter>().setCounts(counts);
      setState(() {
        for (final i in _items) {
          i.read = true;
        }
      });
    } on Object catch (e) {
      if (mounted) showError(context, e);
    }
  }

  void _open(NotificationItem n) {
    setState(() => n.read = true);
    switch (n.type) {
      case 'follower':
        openUser(context, n.fromId ?? n.fromName);
      case 'project_follower' || 'project_member' || 'project_owner':
        openProject(context, n.boardId);
      default:
        if (n.isPost) {
          openPostRef(context, n.boardType, n.boardId, n.pid);
        } else if (n.fromId != null) {
          openUser(context, n.fromId!);
        }
    }
  }

  String _text(NotificationItem n) {
    final who = n.others.isEmpty
        ? n.fromName
        : (n.others.length == 1
              ? '${n.fromName} and ${n.others.first}'
              : '${n.fromName} and ${n.others.length} others');
    final where = '${n.boardName}${n.boardType == BoardType.project ? ':' : '.'}${n.pid}';
    switch (n.type) {
      case 'user_comment' || 'project_comment':
        final many = n.count > 1 ? ' (${n.count} comments)' : '';
        return '$who commented on $where$many';
      case 'user_post':
        return '$who wrote on your profile';
      case 'project_post':
        return '$who posted in ${n.boardName}';
      case 'follower':
        return '$who started following you';
      case 'project_follower':
        return '$who started following ${n.boardName}';
      case 'project_member':
        return 'You are now a member of ${n.boardName}';
      case 'project_owner':
        return 'You are now the owner of ${n.boardName}';
      case 'user_mention' || 'project_mention':
        return '$who mentioned you in $where';
    }
    return n.type;
  }

  IconData _icon(String type) => switch (type) {
    'user_comment' || 'project_comment' => Icons.chat_bubble_outline,
    'user_post' || 'project_post' => Icons.article_outlined,
    'follower' || 'project_follower' => Icons.person_add_alt,
    'project_member' || 'project_owner' => Icons.folder_shared_outlined,
    'user_mention' || 'project_mention' => Icons.alternate_email,
    _ => Icons.notifications_none,
  };

  @override
  Widget build(BuildContext context) {
    final unread = context.watch<NotificationCenter>().counts.notifications;
    final nc = context.nc;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            tooltip: 'Mark all as read',
            onPressed: unread == 0 && _items.every((i) => i.read) ? null : _markAllRead,
            icon: const Icon(Icons.done_all),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: _items.isEmpty && !_loading
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  if (_error != null)
                    EmptyState(icon: Icons.cloud_off, message: '$_error', onRetry: _refresh)
                  else
                    const EmptyState(icon: Icons.notifications_none, message: 'No notifications'),
                ],
              )
            : ListView.separated(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _items.length + 1,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  if (i == _items.length) {
                    return _loading
                        ? const Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : const SizedBox(height: 40);
                  }
                  final n = _items[i];
                  final from = n.fromId == null
                      ? null
                      : Info(
                          id: n.fromId!,
                          name: '',
                          username: n.fromName,
                          website: '',
                          image: '',
                          closed: false,
                          type: BoardType.user,
                        );
                  return Material(
                    color: n.read ? Colors.transparent : Theme.of(context).colorScheme.primary.withValues(alpha: .07),
                    child: ListTile(
                      leading: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Avatar(info: from, label: n.boardName, size: 40),
                          Positioned(
                            right: -4,
                            bottom: -4,
                            child: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surface,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(_icon(n.type), size: 13, color: Theme.of(context).colorScheme.primary),
                            ),
                          ),
                        ],
                      ),
                      title: Text(_text(n), style: TextStyle(fontWeight: n.read ? FontWeight.normal : FontWeight.w600)),
                      subtitle: Text(shortTime(n.time), style: TextStyle(color: nc.muted, fontSize: 12)),
                      onTap: () => _open(n),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
