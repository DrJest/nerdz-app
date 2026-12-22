import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:provider/provider.dart';

/// The conversations of the current user.
class PmsPage extends StatefulWidget {
  const new({super.key, this.selected, this.changes});

  /// The id of the user of the conversation shown next to the list.
  final int? selected;

  /// Notifies when the conversation next to the list changes.
  final Listenable? changes;

  @override
  State<PmsPage> createState() => _PmsPageState();
}

class _PmsPageState extends State<PmsPage> {
  List<Conversation>? _list;
  Object? _error;
  StreamSubscription<LiveEvent>? _live;
  late final NotificationCenter _center;
  int _unread = 0;

  NerdzApi get api => context.read<NerdzApi>();

  @override
  void initState() {
    super.initState();
    _load();
    _center = context.read<NotificationCenter>();
    _live = _center.events.where((e) => e.aboutPms).listen((_) => _load());
    _unread = _center.counts.pms;
    _center.addListener(_onCounts);
    widget.changes?.addListener(_load);
  }

  @override
  void didUpdateWidget(PmsPage old) {
    super.didUpdateWidget(old);
    if (old.changes == widget.changes) return;
    old.changes?.removeListener(_load);
    widget.changes?.addListener(_load);
  }

  /// A conversation was read next to the list, or elsewhere.
  void _onCounts() {
    if (_center.counts.pms == _unread) return;
    _unread = _center.counts.pms;
    _load();
  }

  @override
  void dispose() {
    _live?.cancel();
    _center.removeListener(_onCounts);
    widget.changes?.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await api.conversations();
      list.sort((a, b) => b.time.compareTo(a.time));
      if (mounted) {
        setState(() {
          _list = list;
          _error = null;
        });
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _newConversation() async {
    final user = await showSearch<Info?>(context: context, delegate: _UserSearch(api));
    if (user != null && mounted) {
      await openConversation(context, user);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AppState>().myId;
    final list = _list;
    final scheme = Theme.of(context).colorScheme;
    Widget body;
    if (list == null) {
      body = _error != null
          ? EmptyState(icon: Icons.cloud_off, message: '$_error', onRetry: _load)
          : const Center(child: CircularProgressIndicator());
    } else if (list.isEmpty) {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          children: const [
            SizedBox(height: 120),
            EmptyState(
              icon: Icons.mail_outline,
              message: 'No messages yet.\nStart a conversation with the button below.',
            ),
          ],
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView.separated(
          itemCount: list.length,
          separatorBuilder: (_, _) => const Divider(indent: 72),
          itemBuilder: (context, i) {
            final c = list[i];
            final other = c.other(me);
            final unread = c.unread;
            final mine = c.from.id == me;
            return ListTile(
              selected: other.id == widget.selected,
              selectedColor: scheme.onSurface,
              selectedTileColor: scheme.primary.withValues(alpha: .12),
              leading: Avatar(info: other, size: 44),
              title: Row(
                children: [
                  Expanded(
                    child: Text(
                      other.username,
                      style: TextStyle(fontWeight: unread ? FontWeight.w800 : FontWeight.w600),
                    ),
                  ),
                  Text(shortTime(c.time), style: TextStyle(fontSize: 12, color: context.nc.muted)),
                ],
              ),
              subtitle: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${mine ? 'You: ' : ''}${plainText(c.lastMessage, max: 120)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: unread ? FontWeight.w600 : null),
                    ),
                  ),
                  if (unread)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
                    ),
                ],
              ),
              onTap: () async {
                await openConversation(context, other);
                await _load();
                if (context.mounted) unawaited(context.read<NotificationCenter>().refresh());
              },
            );
          },
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      floatingActionButton: FloatingActionButton(
        heroTag: 'new-pm',
        tooltip: 'New message',
        onPressed: _newConversation,
        child: const Icon(Icons.edit_outlined),
      ),
      body: body,
    );
  }
}

class _UserSearch extends SearchDelegate<Info?> {
  new(this.api) : super(searchFieldLabel: 'Send a message to…');
  final NerdzApi api;

  @override
  List<Widget>? buildActions(BuildContext context) => [
    if (query.isNotEmpty) IconButton(icon: const Icon(Icons.clear), onPressed: () => query = ''),
  ];

  @override
  Widget? buildLeading(BuildContext context) => BackButton(onPressed: () => close(context, null));

  @override
  Widget buildResults(BuildContext context) => _results();

  @override
  Widget buildSuggestions(BuildContext context) => _results();

  Widget _results() {
    if (query.trim().length < 2) return const SizedBox();
    return FutureBuilder<List<UserProfile>>(
      future: api.searchUsers(query.trim()),
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final users = snap.data!;
        if (users.isEmpty) return const EmptyState(icon: Icons.person_search, message: 'No users found');
        return ListView(
          children: [
            for (final u in users)
              ListTile(
                leading: Avatar(info: u.info, size: 40),
                title: Text(u.info.username),
                subtitle: u.fullName.isEmpty ? null : Text(u.fullName),
                onTap: () => close(context, u.info),
              ),
          ],
        );
      },
    );
  }
}
