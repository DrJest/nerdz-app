import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/widgets/media_drop.dart';
import 'package:nerdz/widgets/media_upload.dart';
import 'package:nerdz/widgets/mentions.dart';
import 'package:nerdz/widgets/message_view.dart';

/// A text field with a BBCode toolbar and a preview.
class BBCodeEditor extends StatefulWidget {
  const new({
    super.key,
    required this.controller,
    this.hint = 'Write something…',
    this.autofocus = false,
    this.minLines = 6,
    this.focusNode,
  });

  final TextEditingController controller;
  final String hint;
  final bool autofocus;
  final int minLines;
  final FocusNode? focusNode;

  @override
  State<BBCodeEditor> createState() => _BBCodeEditorState();
}

class _BBCodeEditorState extends State<BBCodeEditor> {
  bool _preview = false;

  TextEditingController get c => widget.controller;

  /// Wraps the selection in [open]…[close] (or inserts them around the cursor).
  void _wrap(String open, String close) {
    final sel = c.selection;
    final text = c.text;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);
    c.value = TextEditingValue(
      text: text.replaceRange(start, end, '$open$selected$close'),
      selection: selected.isEmpty
          ? TextSelection.collapsed(offset: start + open.length)
          : TextSelection(baseOffset: start + open.length, extentOffset: start + open.length + selected.length),
    );
    // the toolbar and the preview read the controller
    setState(() {});
  }

  /// Wraps the selection in a block of Markdown: on lines of its own.
  void _block(String open, String close) {
    final sel = c.selection;
    final start = sel.isValid ? sel.start : c.text.length;
    final before = c.text.substring(0, start);
    _wrap(before.isEmpty || before.endsWith('\n') ? open : '\n$open', close);
  }

  /// A link address for Markdown: in angle brackets when it holds spaces or parentheses.
  static String _destination(String url) => RegExp(r'[\s()<>]').hasMatch(url) ? '<${url.replaceAll('>', '%3E')}>' : url;

  Future<void> _ask(String title, String hint, void Function(String) done) async {
    final input = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: input,
          autofocus: true,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, input.text), child: const Text('Insert')),
        ],
      ),
    );
    if (value != null && value.trim().isNotEmpty) done(value.trim());
  }

  @override
  Widget build(BuildContext context) {
    // the markup of the format of the server: Markdown, or BBCode before it
    final md = MessageFormat.markdown;
    final tools = <(IconData, String, VoidCallback)>[
      (Icons.format_bold, 'Bold', () => md ? _wrap('**', '**') : _wrap('[b]', '[/b]')),
      (Icons.format_italic, 'Italic', () => md ? _wrap('*', '*') : _wrap('[i]', '[/i]')),
      (Icons.format_underline, 'Underline', () => md ? _wrap('<u>', '</u>') : _wrap('[u]', '[/u]')),
      (Icons.format_strikethrough, 'Strikethrough', () => md ? _wrap('~~', '~~') : _wrap('[del]', '[/del]')),
      (
        Icons.link,
        'Link',
        () => _ask('Link', 'https://…', (v) => md ? _wrap('[', '](${_destination(v)})') : _wrap('[url=$v]', '[/url]')),
      ),
      (Icons.add_photo_alternate_outlined, 'Upload images or videos', () => unawaited(pickAndUpload(context, c))),
      (
        Icons.image_outlined,
        'Image from a link',
        () => _ask(
          'Image',
          'https://…/image.png',
          (v) => md ? _wrap('![', '](${_destination(v)})') : _wrap('[img]$v', '[/img]'),
        ),
      ),
      (
        Icons.smart_display_outlined,
        'Video',
        // a link alone on its line becomes the player
        () => _ask(
          'YouTube video',
          'https://youtube.com/watch?v=…',
          (v) => md ? _block('$v\n', '') : _wrap('[yt]$v', '[/yt]'),
        ),
      ),
      (
        Icons.code,
        'Code',
        () => _ask(
          'Code language',
          'c, go, python, php…',
          (v) => md ? _block('```$v\n', '\n```\n') : _wrap('[code=$v]', '[/code]'),
        ),
      ),
      (Icons.format_quote, 'Quote', () => md ? _block('> ', '\n') : _wrap('[quote]', '[/quote]')),
      (
        Icons.visibility_off_outlined,
        'Spoiler',
        () => md ? _block('[spoiler]\n', '\n[/spoiler]\n') : _wrap('[spoiler]', '[/spoiler]'),
      ),
      (Icons.alternate_email, 'Mention a user', () => _ask('Mention', 'username', (v) => _wrap('[user]$v', '[/user]'))),
      (
        Icons.folder_outlined,
        'Link a project',
        () => _ask('Project', 'project name', (v) => _wrap('[project]$v', '[/project]')),
      ),
      (Icons.format_list_bulleted, 'List', () => md ? _block('- ', '\n') : _wrap('[list]\n[*]', '\n[/list]')),
    ];
    return MediaDropTarget.into(
      c,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (icon, tip, f) in tools)
                        IconButton(
                          tooltip: tip,
                          icon: Icon(icon, size: 20),
                          onPressed: _preview ? null : f,
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: false, icon: Icon(Icons.edit, size: 18), tooltip: 'Write'),
                  ButtonSegment(value: true, icon: Icon(Icons.preview, size: 18), tooltip: 'Preview'),
                ],
                selected: {_preview},
                onSelectionChanged: (s) => setState(() => _preview = s.first),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_preview)
            Container(
              constraints: const BoxConstraints(minHeight: 140),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Theme.of(context).dividerColor),
                borderRadius: BorderRadius.circular(8),
              ),
              child: c.text.trim().isEmpty ? const Text('Nothing to preview') : MessageView(storedText(c.text)),
            )
          else
            MediaPaste(
              controller: c,
              child: TextField(
                controller: c,
                focusNode: widget.focusNode,
                autofocus: widget.autofocus,
                minLines: widget.minLines,
                maxLines: null,
                keyboardType: TextInputType.multiline,
                textCapitalization: TextCapitalization.sentences,
                contentInsertionConfiguration: mediaInsertion(context, c),
                decoration: InputDecoration(hintText: widget.hint),
              ),
            ),
          if (!_preview) MentionSuggestions(controller: c),
          if (!_preview) ReactionSuggestions(controller: c),
        ],
      ),
    );
  }
}
