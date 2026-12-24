import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/ui/people_page.dart';
import 'package:nerdz/util.dart';
import 'package:provider/provider.dart';

/// A row of a directory: a user or a project, with a line about it.
typedef DirectoryEntry = (Info, String?);

/// Loads the page of the directory that starts at [offset], in [order].
typedef DirectoryLoader = Future<List<DirectoryEntry>> Function(NerdzApi api, String order, int offset);

/// All the users or all the projects, a page at a time, in the order the user chooses.
class DirectoryPage extends StatefulWidget {
  const new({super.key, required this.title, required this.orders, required this.load});

  factory users({Key? key}) => DirectoryPage(
    key: key,
    title: 'All users',
    orders: const {'name': 'By name', 'newest': 'Newest first', 'last': 'Last seen first'},
    load: (api, order, offset) async => [
      for (final u in await api.usersDirectory(order: order, offset: offset))
        (u.info, u.fullName.isEmpty ? null : u.fullName),
    ],
  );

  factory projects({Key? key}) => DirectoryPage(
    key: key,
    title: 'All projects',
    orders: const {'name': 'By name', 'newest': 'Newest first'},
    load: (api, order, offset) async => [
      for (final p in await api.projectsDirectory(order: order, offset: offset))
        (
          p.info,
          p.details == null
              ? (p.info.owner == null ? null : 'by ${p.info.owner!.username}')
              : plainText(p.details!.description, max: 100),
        ),
    ],
  );

  final String title;

  /// The orders the API knows, with their labels: the first is the default.
  final Map<String, String> orders;
  final DirectoryLoader load;

  @override
  State<DirectoryPage> createState() => _DirectoryPageState();
}

class _DirectoryPageState extends State<DirectoryPage> {
  late String _order = widget.orders.keys.first;
  final _entries = <DirectoryEntry>[];
  final _scroll = ScrollController();
  bool _loading = false;
  bool _done = false;
  Object? _error;

  /// Changes with the order: the pages of the previous order are dropped.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) unawaited(_more());
    });
    unawaited(_more());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _more() async {
    if (_loading || _done) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final generation = _generation;
    try {
      final page = await widget.load(context.read<NerdzApi>(), _order, _entries.length);
      if (!mounted || generation != _generation) return;
      setState(() {
        _entries.addAll(page);
        _done = page.isEmpty;
      });
    } on Object catch (e) {
      if (mounted && generation == _generation) setState(() => _error = e);
    } finally {
      if (mounted && generation == _generation) setState(() => _loading = false);
    }
  }

  void _restart() {
    _generation++;
    _entries.clear();
    _done = false;
    _loading = false;
    _error = null;
  }

  void _sort(String order) {
    if (order == _order) return;
    setState(() {
      _order = order;
      _restart();
    });
    unawaited(_more());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: ColumnTitle(widget.title),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            initialValue: _order,
            onSelected: _sort,
            itemBuilder: (_) => [
              for (final o in widget.orders.entries) PopupMenuItem(value: o.key, child: Text(o.value)),
            ],
          ),
          ...columnActions(context),
        ],
      ),
      body: _entries.isEmpty && _error != null
          ? EmptyState(icon: Icons.error_outline, message: '$_error', onRetry: _more)
          : _entries.isEmpty && _done
          ? const EmptyState(icon: Icons.group_outlined, message: 'Nobody here')
          : RefreshIndicator(
              onRefresh: () async {
                setState(_restart);
                await _more();
              },
              child: ListView.builder(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _entries.length + 1,
                itemBuilder: (context, i) {
                  if (i < _entries.length) return InfoTile(info: _entries[i].$1, subtitle: _entries[i].$2);
                  if (_loading) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (_error != null) {
                    return Center(
                      child: TextButton(onPressed: _more, child: const Text('Retry')),
                    );
                  }
                  return const SizedBox(height: 24);
                },
              ),
            ),
    );
  }
}

/// The trends of the website and the ways to browse it: shown by the search page before the user
/// types. [onTag] searches a hashtag.
class Discover extends StatefulWidget {
  const new({super.key, required this.onTag, required this.onBrowse});
  final void Function(String tag) onTag;

  /// Opens the directory of the users (false) or of the projects (true).
  final void Function(bool projects) onBrowse;

  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  late Future<Trends> _trends;

  @override
  void initState() {
    super.initState();
    _trends = context.read<NerdzApi>().trends();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget title(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(text, style: theme.textTheme.titleSmall),
    );
    Widget tags(List<Trend> trends, String Function(Trend) label) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [for (final t in trends) ActionChip(label: Text(label(t)), onPressed: () => widget.onTag(t.name))],
      ),
    );
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _trends = context.read<NerdzApi>().trends());
        await _trends;
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Text(
              'Find people, projects and posts. Start a word with # to search a tag.',
              style: TextStyle(color: theme.colorScheme.onSurface.withValues(alpha: .6)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => widget.onBrowse(false),
                  icon: const Icon(Icons.people_outline),
                  label: const Text('All users'),
                ),
                OutlinedButton.icon(
                  onPressed: () => widget.onBrowse(true),
                  icon: const Icon(Icons.folder_outlined),
                  label: const Text('All projects'),
                ),
              ],
            ),
          ),
          FutureBuilder<Trends>(
            future: _trends,
            builder: (context, snap) {
              final t = snap.data;
              if (t == null) {
                return snap.hasError
                    ? const SizedBox.shrink()
                    : const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (t.popular.isNotEmpty) ...[title('Popular tags'), tags(t.popular, (p) => '${p.tag} · ${p.posts}')],
                  if (t.newest.isNotEmpty) ...[
                    title('Recently used tags'),
                    tags(t.newest, (p) => p.time == null ? p.tag : '${p.tag} · ${shortTime(p.time!)}'),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
