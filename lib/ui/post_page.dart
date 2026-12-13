import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/composer_page.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/avatar.dart';
import 'package:nerdz/widgets/message_view.dart';
import 'package:nerdz/widgets/post_card.dart';
import 'package:provider/provider.dart';

/// A post with its comments.
class PostPage extends StatefulWidget {
  const new({super.key, required Post this.post, this.focusComment = false}) : type = null, board = null, pid = null;

  const new ref({super.key, required BoardType this.type, required Object this.board, required int this.pid})
    : post = null,
      focusComment = false;

  final Post? post;
  final BoardType? type;
  final Object? board;
  final int? pid;
  final bool focusComment;

  @override
  State<PostPage> createState() => _PostPageState();
}

class _PostPageState extends State<PostPage> {
  Post? _post;
  Object? _error;
  final _comments = <Comment>[];
  bool _loadingComments = false;
  bool _hasOlder = false;
  final _reply = TextEditingController();
  final _replyFocus = FocusNode();
  bool _sending = false;
  StreamSubscription<LiveEvent>? _live;
  late final NotificationCenter _center;
  String? _openKey;

  NerdzApi get api => context.read<NerdzApi>();

  @override
  void initState() {
    super.initState();
    _post = widget.post;
    _center = context.read<NotificationCenter>();
    _load();
    _live = _center.events.listen(_onLive);
    if (widget.focusComment) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _replyFocus.requestFocus());
    }
  }

  @override
  void dispose() {
    _live?.cancel();
    if (_openKey != null && _center.openPost == _openKey) _center.openPost = null;
    _reply.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  void _onLive(LiveEvent e) {
    final p = _post;
    if (p == null || e.pid != p.pid) return;
    final board = p.isProject ? e.project : e.profile;
    if ((e.type == 'user_comment' || e.type == 'project_comment') && board.toLowerCase() == p.to.handle.toLowerCase()) {
      _loadNewest().then((_) => _markRead());
    }
  }

  /// The comments are on screen: their notifications are read.
  Future<void> _markRead() async {
    final p = _post;
    if (p != null) _center.openPost = _openKey = NotificationCenter.postKey(p.isProject, p.to.handle, p.pid);
    try {
      final counts = await api.markRead(post: _post);
      if (mounted) context.read<NotificationCenter>().setCounts(counts);
    } on Object catch (_) {}
  }

  Future<void> _load() async {
    try {
      if (_post == null) {
        final board = widget.board!;
        // the board may be a name: resolve it to an id
        final id = board is int
            ? board
            : (widget.type == BoardType.project ? (await api.project(board)).info.id : (await api.user(board)).info.id);
        _post = await api.postOf(widget.type!, id, widget.pid!);
      } else {
        // fresh counters and permissions
        try {
          _post = await api.postOf(_post!.type, _post!.to.id, _post!.pid);
        } on Object catch (_) {}
      }
      if (mounted) setState(() {});
      await _loadNewest();
      await _markRead();
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadNewest() async {
    final p = _post;
    if (p == null) return;
    setState(() => _loadingComments = true);
    try {
      final latest = await api.comments(p);
      if (!mounted) return;
      setState(() {
        final known = _comments.map((c) => c.hcid).toSet();
        if (_comments.isEmpty) {
          _comments.addAll(latest);
          _hasOlder = latest.length >= 20;
          if (_comments.length > p.comments) p.comments = _comments.length;
        } else {
          final added = latest.where((c) => !known.contains(c.hcid)).toList();
          _comments.addAll(added);
          p.comments += added.length;
        }
      });
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  Future<void> _loadOlder() async {
    final p = _post;
    if (p == null || _comments.isEmpty) return;
    setState(() => _loadingComments = true);
    try {
      final older = await api.comments(p, older: _comments.first.hcid);
      if (mounted) {
        setState(() {
          _comments.insertAll(0, older);
          _hasOlder = older.length >= 20;
        });
      }
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _loadingComments = false);
    }
  }

  Future<void> _send() async {
    final p = _post;
    final text = _reply.text.trim();
    if (p == null || text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await api.newComment(p, text);
      _reply.clear();
      await _loadNewest();
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _quote(Comment c) {
    final quote = '[quote=${c.from.username}]${unescapeHtml(c.message)}[/quote]\n';
    _reply.text = quote + _reply.text;
    _reply.selection = TextSelection.collapsed(offset: _reply.text.length);
    _replyFocus.requestFocus();
  }

  Future<void> _voteComment(Comment c, int v) async {
    final p = _post!;
    final old = c.vote;
    final next = old == v ? 0 : v;
    setState(() {
      c
        ..rate += next - old
        ..vote = next;
    });
    try {
      await api.voteComment(p, c, next);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          c
            ..rate -= next - old
            ..vote = old;
        });
      }
      if (mounted) showError(context, e);
    }
  }

  Future<void> _commentMenu(Comment c, String action) async {
    final p = _post!;
    switch (action) {
      case 'quote':
        _quote(c);
      case 'edit':
        final edited = await push<Comment>(context, ComposerPage.editComment(p, c));
        if (edited != null && mounted) setState(() => c.message = edited.message);
      case 'delete':
        if (!await confirm(context, 'Delete this comment?')) return;
        try {
          await api.deleteComment(p, c);
          if (mounted) {
            setState(() {
              _comments.remove(c);
              p.comments = p.comments > 0 ? p.comments - 1 : 0;
            });
          }
        } on Object catch (e) {
          if (mounted) showError(context, e);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _post;
    return Scaffold(
      appBar: AppBar(title: Text(p == null ? 'Post' : '${p.to.handle}${p.isProject ? ':' : '.'}${p.pid}')),
      body: p == null
          ? (_error != null
                ? EmptyState(
                    icon: Icons.error_outline,
                    message: '$_error',
                    onRetry: () {
                      setState(() => _error = null);
                      _load();
                    },
                  )
                : const Center(child: CircularProgressIndicator()))
          : Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      _comments.clear();
                      await _load();
                    },
                    child: ListView(
                      padding: const EdgeInsets.only(bottom: 16),
                      children: [
                        PostCard(post: p, full: true, onChanged: () => setState(() {})),
                        if (_hasOlder)
                          Center(
                            child: TextButton(
                              onPressed: _loadingComments ? null : _loadOlder,
                              child: const Text('Load older comments'),
                            ),
                          ),
                        for (final c in _comments)
                          _CommentTile(
                            key: ValueKey(c.hcid),
                            comment: c,
                            onVote: (v) => _voteComment(c, v),
                            onMenu: (a) => _commentMenu(c, a),
                          ),
                        if (_loadingComments && _comments.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        if (!_loadingComments && _comments.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'No comments yet',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: context.nc.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (p.canComment) _replyBar() else _closedBar(),
              ],
            ),
    );
  }

  Widget _closedBar() => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text('Comments are closed', style: TextStyle(color: context.nc.muted)),
    ),
  );

  Widget _replyBar() {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.nc.border)),
          ),
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _reply,
                  focusNode: _replyFocus,
                  minLines: 1,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'Write a comment…', isDense: true),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                tooltip: 'Send',
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  const new({super.key, required this.comment, required this.onVote, required this.onMenu});

  final Comment comment;
  final void Function(int) onVote;
  final void Function(String) onMenu;

  @override
  Widget build(BuildContext context) {
    final nc = context.nc;
    final c = comment;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      padding: const EdgeInsets.fromLTRB(10, 8, 2, 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: nc.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(info: c.from, size: 32, onTap: () => openUser(context, c.from.id)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => openUser(context, c.from.id),
                      child: Text(c.from.username, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 6),
                    Tooltip(
                      message: fullTime(c.time),
                      child: Text(shortTime(c.time), style: TextStyle(color: nc.muted, fontSize: 12)),
                    ),
                    const Spacer(),
                    SizedBox(
                      height: 28,
                      child: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        iconSize: 18,
                        tooltip: 'More',
                        icon: Icon(Icons.more_horiz, color: nc.muted),
                        onSelected: onMenu,
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'quote', child: Text('Quote')),
                          if (c.canEdit) const PopupMenuItem(value: 'edit', child: Text('Edit')),
                          if (c.canDelete) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    ),
                  ],
                ),
                MessageView(c.message),
                Row(
                  children: [
                    _small(context, Icons.arrow_upward, c.vote == 1, nc.good, () => onVote(1)),
                    Text(
                      '${c.rate}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: c.rate > 0 ? nc.good : (c.rate < 0 ? nc.bad : nc.muted),
                      ),
                    ),
                    _small(context, Icons.arrow_downward, c.vote == -1, nc.bad, () => onVote(-1)),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _small(BuildContext context, IconData icon, bool active, Color color, VoidCallback onTap) => IconButton(
    visualDensity: VisualDensity.compact,
    iconSize: 16,
    icon: Icon(icon, color: active ? color : context.nc.muted),
    onPressed: onTap,
  );
}
