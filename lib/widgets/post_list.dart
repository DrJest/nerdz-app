import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:nerdz/api/models.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/post_card.dart';

/// Loads the page of posts that follows [current] (empty: the first page).
typedef PostLoader = Future<List<Post>> Function(List<Post> current);

class PostListController {
  _PostListState? _state;
  Future<void> refresh() => _state?._refresh() ?? Future.value();
  void prepend(Post p) => _state?._prepend(p);
  void scrollToTop() => _state?._scrollToTop();
}

/// An infinite list of posts with pull to refresh.
class PostList extends StatefulWidget {
  const new({
    super.key,
    required this.loader,
    this.controller,
    this.header,
    this.emptyMessage = 'Nothing here yet',
    this.emptyIcon = Icons.forum_outlined,
  });

  final PostLoader loader;
  final PostListController? controller;
  final Widget? header;
  final String emptyMessage;
  final IconData emptyIcon;

  @override
  State<PostList> createState() => _PostListState();
}

class _PostListState extends State<PostList> {
  final _posts = <Post>[];
  final _scroll = ScrollController();
  bool _loading = false;
  bool _done = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 800) _more();
    });
    _more();
  }

  @override
  void didUpdateWidget(PostList old) {
    super.didUpdateWidget(old);
    widget.controller?._state = this;
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _scroll.dispose();
    super.dispose();
  }

  /// Bumped by a refresh: a page asked for before it belongs to the old list
  int _generation = 0;

  Future<void> _more() async {
    if (_loading || _done) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await widget.loader(List.unmodifiable(_posts));
      if (!mounted || generation != _generation) return;
      final seen = _posts.map((p) => '${p.type}${p.hpid}').toSet();
      setState(() {
        _posts.addAll(page.where((p) => !seen.contains('${p.type}${p.hpid}')));
        _done = page.isEmpty;
      });
    } on Object catch (e) {
      if (mounted && generation == _generation) setState(() => _error = e);
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    _generation++;
    setState(() {
      _posts.clear();
      _done = false;
      _loading = false;
    });
    await _more();
  }

  void _prepend(Post p) => setState(() => _posts.insert(0, p));

  void _scrollToTop() {
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final header = widget.header;
    final extra = header == null ? 0 : 1;
    Widget footer;
    if (_error != null) {
      footer = EmptyState(icon: Icons.cloud_off, message: '$_error', onRetry: _more);
    } else if (_loading) {
      footer = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_posts.isEmpty) {
      footer = EmptyState(icon: widget.emptyIcon, message: widget.emptyMessage);
    } else {
      footer = const SizedBox(height: 80);
    }
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        itemCount: _posts.length + extra + 1,
        itemBuilder: (context, i) {
          if (header != null && i == 0) return header;
          final k = i - extra;
          if (k == _posts.length) return footer;
          final p = _posts[k];
          return PostCard(
            key: ValueKey('${p.type}${p.hpid}'),
            post: p,
            onDeleted: (d) => setState(() => _posts.remove(d)),
          );
        },
      ),
    );
  }
}

/// Loader for the lists paginated with the last post (home, boards, search).
PostLoader olderLoader(Future<List<Post>> Function(Post? older) f) =>
    (current) => f(current.isEmpty ? null : current.last);
