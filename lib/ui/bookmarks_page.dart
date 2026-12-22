import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/widgets/post_list.dart';
import 'package:provider/provider.dart';

/// The bookmarked posts.
class BookmarksPage extends StatefulWidget {
  const new({super.key});

  @override
  State<BookmarksPage> createState() => _BookmarksPageState();
}

class _BookmarksPageState extends State<BookmarksPage> {
  /// bookmark time of the last post received, the cursor of the next page
  DateTime? _cursor;

  Future<List<Post>> _load(List<Post> current) async {
    if (current.isEmpty) _cursor = null;
    final page = await context.read<NerdzApi>().bookmarks(before: _cursor);
    if (page.isNotEmpty) _cursor = page.last.$2;
    return [for (final (post, _) in page) post];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const ColumnTitle('Bookmarks'), actions: columnActions(context)),
      body: PostList(loader: _load, emptyMessage: 'No bookmarks yet', emptyIcon: Icons.bookmark_border),
    );
  }
}
