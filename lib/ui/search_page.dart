import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/ui/directory_page.dart';
import 'package:nerdz/ui/people_page.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/post_list.dart';
import 'package:provider/provider.dart';

/// Search users, projects and posts (text or #hashtag).
class SearchPage extends StatefulWidget {
  const new({super.key, this.initialQuery = '', this.embedded = false});
  final String initialQuery;
  final bool embedded;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> with SingleTickerProviderStateMixin {
  late final TextEditingController _q;
  late final TabController _tabs;
  String _query = '';
  Timer? _debounce;

  NerdzApi get api => context.read<NerdzApi>();

  @override
  void initState() {
    super.initState();
    _q = TextEditingController(text: widget.initialQuery);
    _query = widget.initialQuery.trim();
    _tabs = TabController(length: 3, vsync: this, initialIndex: _query.startsWith('#') ? 2 : 0);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    _tabs.dispose();
    super.dispose();
  }

  void _changed(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () => setState(() => _query = v.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.embedded,
        title: TextField(
          controller: _q,
          autofocus: widget.initialQuery.isEmpty && !widget.embedded,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search users, projects, posts, #tags',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _q.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      _q.clear();
                      setState(() => _query = '');
                    },
                  ),
            isDense: true,
          ),
          onChanged: _changed,
          onSubmitted: (v) => setState(() => _query = v.trim()),
        ),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Users'),
            Tab(text: 'Projects'),
            Tab(text: 'Posts'),
          ],
        ),
      ),
      body: _query.isEmpty
          ? Discover(
              onTag: (tag) {
                _debounce?.cancel();
                _q.text = '#$tag';
                _tabs.index = 2;
                setState(() => _query = '#$tag');
              },
              onBrowse: (projects) => push<void>(context, projects ? DirectoryPage.projects() : DirectoryPage.users()),
            )
          : TabBarView(
              controller: _tabs,
              children: [
                _UsersTab(key: ValueKey('u$_query'), query: _query.replaceFirst('#', '')),
                _ProjectsTab(key: ValueKey('p$_query'), query: _query.replaceFirst('#', '')),
                PostList(
                  key: ValueKey('posts$_query'),
                  emptyMessage: 'No posts found',
                  emptyIcon: Icons.search_off,
                  loader: olderLoader((older) => api.searchPosts(_query, older: older)),
                ),
              ],
            ),
    );
  }
}

class _UsersTab extends StatelessWidget {
  const new({super.key, required this.query});
  final String query;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<UserProfile>>(
      future: context.read<NerdzApi>().searchUsers(query),
      builder: (context, snap) {
        if (snap.hasError) return EmptyState(icon: Icons.error_outline, message: '${snap.error}');
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final users = snap.data!;
        if (users.isEmpty) return const EmptyState(icon: Icons.person_search, message: 'No users found');
        return ListView(
          children: [for (final u in users) InfoTile(info: u.info, subtitle: u.fullName.isEmpty ? null : u.fullName)],
        );
      },
    );
  }
}

class _ProjectsTab extends StatelessWidget {
  const new({super.key, required this.query});
  final String query;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<ProjectProfile>>(
      future: context.read<NerdzApi>().searchProjects(query),
      builder: (context, snap) {
        if (snap.hasError) return EmptyState(icon: Icons.error_outline, message: '${snap.error}');
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final projects = snap.data!;
        if (projects.isEmpty) return const EmptyState(icon: Icons.folder_off_outlined, message: 'No projects found');
        return ListView(
          children: [
            for (final p in projects)
              InfoTile(
                info: p.info,
                subtitle: p.details == null
                    ? (p.info.owner == null ? null : 'by ${p.info.owner!.username}')
                    : plainText(p.details!.description, max: 100),
              ),
          ],
        );
      },
    );
  }
}
