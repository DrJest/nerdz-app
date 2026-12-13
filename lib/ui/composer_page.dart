import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/bbcode_editor.dart';
import 'package:provider/provider.dart';

enum _Mode { newPost, editPost, editComment }

/// Writes a new post (on a profile or in a project) or edits a post or a comment.
class ComposerPage extends StatefulWidget {
  const new newPost({super.key, this.boardType = BoardType.user, this.board})
    : _mode = _Mode.newPost,
      post = null,
      comment = null;

  new editPost(Post this.post, {super.key})
    : _mode = _Mode.editPost,
      boardType = post.type,
      board = post.to,
      comment = null;

  new editComment(Post this.post, Comment this.comment, {super.key})
    : _mode = _Mode.editComment,
      boardType = post.type,
      board = post.to;

  final _Mode _mode;
  final BoardType boardType;

  /// The board of a new post: null is the profile of the current user.
  final Info? board;
  final Post? post;
  final Comment? comment;

  @override
  State<ComposerPage> createState() => _ComposerPageState();
}

class _ComposerPageState extends State<ComposerPage> {
  late final TextEditingController _text;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final initial = switch (widget._mode) {
      _Mode.editPost => unescapeHtml(widget.post!.message),
      _Mode.editComment => unescapeHtml(widget.comment!.message),
      _Mode.newPost => '',
    };
    _text = TextEditingController(text: initial);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _title => switch (widget._mode) {
    _Mode.newPost =>
      widget.board == null
          ? 'New post'
          : (widget.boardType == BoardType.project
                ? 'Post in ${widget.board!.name}'
                : 'Write to ${widget.board!.username}'),
    _Mode.editPost => 'Edit post',
    _Mode.editComment => 'Edit comment',
  };

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    final api = context.read<NerdzApi>();
    try {
      Object result;
      switch (widget._mode) {
        case _Mode.newPost:
          final me = widget.board;
          result = me == null
              ? await api.newPost(BoardType.user, (await api.me()).info.id, text)
              : await api.newPost(widget.boardType, me.id, text);
        case _Mode.editPost:
          result = await api.editPost(widget.post!, text);
        case _Mode.editComment:
          result = await api.editComment(widget.post!, widget.comment!, text);
      }
      if (mounted) Navigator.of(context).pop(result);
    } on Object catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _sending ? null : _send,
              child: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(widget._mode == _Mode.newPost ? 'Post' : 'Save'),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            BBCodeEditor(controller: _text, autofocus: true, minLines: 8),
            const SizedBox(height: 8),
            Text(
              'BBCode: [b]bold[/b] [i]italic[/i] [url=…]link[/url] [img]…[/img] [code=lang]…[/code] '
              '[quote]…[/quote] [spoiler]…[/spoiler] [user]name[/user] #hashtag',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
