import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/client.dart';
import '../api/models.dart';
import '../widgets/post_list.dart';

/// The bookmarked posts.
class BookmarksPage extends StatefulWidget {
  const BookmarksPage({super.key});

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
      appBar: AppBar(title: const Text('Bookmarks')),
      body: PostList(loader: _load, emptyMessage: 'No bookmarks yet', emptyIcon: Icons.bookmark_border),
    );
  }
}
