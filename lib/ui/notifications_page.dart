import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:provider/provider.dart';

/// The notifications: comments, posts on the profile, mentions, reactions, votes, followers, projects.
class NotificationsPage extends StatefulWidget {
  const new({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  /// Unread first, until they are opened; then the history, newest first. Like the website.
  final _unread = <NotificationItem>[];
  final _history = <NotificationItem>[];
  DateTime? _cursor;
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
    _live = context.read<NotificationCenter>().events.where((e) => !e.aboutPms).listen((_) => _refresh());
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
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final unread = await api.notifications(unreadOnly: true, n: 100);
      final page = await api.notifications();
      if (!mounted) return;
      setState(() {
        _unread
          ..clear()
          ..addAll(unread);
        _history
          ..clear()
          ..addAll(page.where((n) => n.read));
        _cursor = page.isEmpty ? null : page.last.time;
        _done = page.length < 30;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _more() async {
    if (_loading || _done || _cursor == null) return;
    setState(() => _loading = true);
    try {
      final page = await api.notifications(before: _cursor);
      if (!mounted) return;
      setState(() {
        _history.addAll(page.where((n) => n.read));
        _cursor = page.isEmpty ? _cursor : page.last.time;
        _done = page.length < 30;
      });
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Moves [read] from the unread notifications to the history.
  void _toHistory(Iterable<NotificationItem> read) {
    final moved = read.toList();
    for (final n in moved) {
      n.read = true;
    }
    _unread.removeWhere(moved.contains);
    _history
      ..addAll(moved)
      ..sort((a, b) => b.time.compareTo(a.time));
  }

  Future<void> _markAllRead() async {
    try {
      final counts = await api.markRead();
      if (!mounted) return;
      context.read<NotificationCenter>().setCounts(counts);
      setState(() => _toHistory([..._unread]));
    } on Object catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Opens a notification, reading it first (with the others about the same post).
  Future<void> _open(NotificationItem n) async {
    if (!n.read) {
      final center = context.read<NotificationCenter>();
      setState(() => _toHistory(_unread.where((u) => u == n || n.samePost(u)).toList()));
      try {
        center.setCounts(await api.markNotificationRead(n));
      } on Object catch (e) {
        debugPrint('marking notification read: $e');
      }
      if (!mounted) return;
    }
    switch (n.type) {
      case 'follower':
        openUser(context, n.fromId ?? n.fromName);
      case 'project_follower' || 'project_member' || 'project_owner':
        openProject(context, n.boardId);
      case 'pm_reaction':
        final from = _sender(n);
        if (from != null) unawaited(openConversation(context, from));
      default:
        if (n.isPost) {
          // to the comment the notification is about: comments and mentions are timed like it
          final focus = switch (n.type) {
            'user_post' || 'project_post' => null,
            'user_reaction' || 'project_reaction' => PostFocus(hcid: n.hcid == 0 ? null : n.hcid),
            'user_votes' || 'project_votes' => PostFocus(hcid: n.hcid == 0 ? null : n.hcid, votes: true),
            _ => PostFocus(at: n.time, from: n.fromId),
          };
          openPostRef(context, n.boardType, n.boardId, n.pid, boardName: n.boardName, focus: focus);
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
      case 'user_reaction' || 'project_reaction':
        return '$who reacted to your ${n.hcid == 0 ? 'post' : 'comment'} $where';
      case 'pm_reaction':
        return '$who reacted to your message';
      case 'user_votes' || 'project_votes':
        return 'Your ${n.hcid == 0 ? 'post' : 'comment'} $where received ${n.votes} votes';
    }
    return n.type;
  }

  IconData _icon(String type) => switch (type) {
    'user_comment' || 'project_comment' => Icons.chat_bubble_outline,
    'user_post' || 'project_post' => Icons.article_outlined,
    'follower' || 'project_follower' => Icons.person_add_alt,
    'project_member' || 'project_owner' => Icons.folder_shared_outlined,
    'user_mention' || 'project_mention' => Icons.alternate_email,
    'user_reaction' || 'project_reaction' || 'pm_reaction' => Icons.add_reaction_outlined,
    'user_votes' || 'project_votes' => Icons.thumbs_up_down_outlined,
    _ => Icons.notifications_none,
  };

  @override
  Widget build(BuildContext context) {
    final rows = <Object>[
      if (_unread.isNotEmpty) const _Header.unread(),
      ..._unread,
      if (_unread.isNotEmpty && _history.isNotEmpty) const _Header.history(),
      ..._history,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications'), actions: columnActions(context)),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: rows.isEmpty && !_loading
            ? ListView(
                children: [
                  const SizedBox(height: 120),
                  if (_error != null)
                    EmptyState(icon: Icons.cloud_off, message: '$_error', onRetry: _refresh)
                  else
                    const EmptyState(icon: Icons.notifications_none, message: 'No notifications'),
                ],
              )
            : ListView.builder(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: rows.length + 1,
                itemBuilder: (context, i) {
                  if (i == rows.length) {
                    return _loading
                        ? const Padding(
                            padding: EdgeInsets.all(20),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : const SizedBox(height: 40);
                  }
                  final row = rows[i];
                  if (row is _Header) {
                    return _HeaderRow(header: row, onMarkAllRead: row.unread ? _markAllRead : null);
                  }
                  final n = row as NotificationItem;
                  return _NotificationTile(item: n, text: _text(n), icon: _icon(n.type), onTap: () => _open(n));
                },
              ),
      ),
    );
  }
}

/// A section of the list: the unread notifications, or the history.
class _Header {
  const new unread() : unread = true;
  const new history() : unread = false;
  final bool unread;
}

class _HeaderRow extends StatelessWidget {
  const new({required this.header, this.onMarkAllRead});
  final _Header header;
  final VoidCallback? onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(color: context.nc.muted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      child: Row(
        children: [
          Expanded(child: Text(header.unread ? 'New' : 'Earlier', style: style)),
          if (onMarkAllRead != null)
            TextButton.icon(
              onPressed: onMarkAllRead,
              icon: const Icon(Icons.done_all, size: 18),
              label: const Text('Mark all as read'),
            ),
        ],
      ),
    );
  }
}

/// The user [n] comes from.
Info? _sender(NotificationItem n) => n.fromId == null
    ? null
    : Info(id: n.fromId!, name: '', username: n.fromName, website: '', image: '', closed: false, type: BoardType.user);

class _NotificationTile extends StatelessWidget {
  const new({required this.item, required this.text, required this.icon, required this.onTap});
  final NotificationItem item;
  final String text;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final n = item;
    final nc = context.nc;
    final scheme = Theme.of(context).colorScheme;
    final from = _sender(n);
    return Material(
      color: n.read ? Colors.transparent : scheme.primary.withValues(alpha: .07),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Avatar(info: from, label: n.boardName, size: 40),
                  Positioned(
                    right: -4,
                    bottom: -4,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(color: scheme.surface, shape: BoxShape.circle),
                      child: Icon(icon, size: 13, color: scheme.primary),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(text, style: TextStyle(fontWeight: n.read ? FontWeight.normal : FontWeight.w600)),
                    if (n.preview.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              if (n.previewFrom.isNotEmpty)
                                TextSpan(
                                  text: '${n.previewFrom}: ',
                                  style: const TextStyle(fontWeight: FontWeight.w600),
                                ),
                              TextSpan(text: n.preview),
                            ],
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: nc.muted, fontSize: 13.5),
                        ),
                      ),
                    const SizedBox(height: 3),
                    Text(shortTime(n.time), style: TextStyle(color: nc.muted, fontSize: 12)),
                  ],
                ),
              ),
              if (!n.read)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 6),
                  child: CircleAvatar(radius: 4, backgroundColor: scheme.primary),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
