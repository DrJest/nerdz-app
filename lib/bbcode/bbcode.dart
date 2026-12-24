// Parser of the NERDZ BBCode dialect, and the format of the messages of the server: BBCode,
// escaped for HTML, or Markdown as written (markdown.dart). [parseMessage] reads either.
//
// Messages are stored HTML-escaped (the website and the API run htmlspecialchars before
// saving), so the text is unescaped here. The result is a tree of [BBNode]: text, or a tag
// with its argument and children. Code blocks are never parsed, unknown or unbalanced tags
// stay as text, like on the website.

import 'package:flutter/foundation.dart';
import 'package:nerdz/bbcode/markdown.dart';
import 'package:nerdz/config.dart';

/// Tags that have a closing tag.
const pairedTags = {
  'b',
  'i',
  'u',
  'del',
  's',
  'cur',
  'small',
  'big',
  'url',
  'img',
  'quote',
  'commentquote',
  'spoiler',
  'user',
  'project',
  'wiki',
  'list',
  'code',
  'c',
  'm',
  'math',
  'yt',
  'youtube',
  'video',
  'twitter',
  'music',
  'gist',
  'sup',
  'sub',
  'center',
  'right',
  'left',
  'hide',
  'n',
};

/// Tags without a closing tag.
const singleTags = {'hr', 'wat', '*'};

/// Tags whose content is kept verbatim.
const rawTags = {
  'code',
  'c',
  'm',
  'math',
  'url',
  'img',
  'yt',
  'youtube',
  'video',
  'twitter',
  'music',
  'gist',
  'user',
  'project',
};

String unescapeHtml(String s) {
  if (!s.contains('&')) return s;
  return s.replaceAllMapped(RegExp('&(#x?[0-9a-fA-F]+|[a-zA-Z]+);'), (m) {
    final e = m[1]!;
    switch (e) {
      case 'lt':
        return '<';
      case 'gt':
        return '>';
      case 'amp':
        return '&';
      case 'quot':
        return '"';
      case 'apos':
        return "'";
      case 'nbsp':
        return ' ';
    }
    if (e.startsWith('#')) {
      final code = e.startsWith('#x') || e.startsWith('#X')
          ? int.tryParse(e.substring(2), radix: 16)
          : int.tryParse(e.substring(1));
      if (code != null && code > 0 && code <= 0x10FFFF) return String.fromCharCode(code);
    }
    return m[0]!;
  });
}

/// The format of the messages of the server: Markdown, stored as written, when the API names it
/// in the header of its responses; BBCode, escaped for HTML, before (a server without it).
abstract final class MessageFormat {
  static const header = 'x-nerdz-message-format';

  /// Whether the messages are Markdown, as the last answer of the API told
  /// ([MessageFormat.observe]): BBCode until the first one.
  static final ValueNotifier<bool> notifier = ValueNotifier(false);

  static bool get markdown => notifier.value;
  static set markdown(bool value) => notifier.value = value;

  /// Reads the format from the headers of an answer of the API. An error page of a proxy in
  /// between has no header: only an answer of the API changes it.
  static void observe(int status, Map<String, String> headers) {
    final value = headers[header];
    if (value != null) {
      markdown = value.trim().toLowerCase() == 'markdown';
    } else if (status >= 200 && status < 300) {
      markdown = false;
    }
  }
}

/// Parses a message as the server stores it, in its format.
List<BBNode> parseMessage(String stored, {bool cut = false}) =>
    MessageFormat.markdown ? parseMarkdown(stored, cut: cut) : parseBBCode(stored, cut: cut);

/// The text of a message to edit, as its author wrote it.
String editableText(String stored) => MessageFormat.markdown ? stored : unescapeHtml(stored);

/// The text of a message to send for a preview of it, as the server would store it.
String storedText(String written) => MessageFormat.markdown ? written : escapeHtml(written);

/// The tag that quotes a comment in a message, as the website writes it: the server replaces it
/// with the comment, its author and its link when it saves the message.
String quoteTag(int hcid, {required bool project}) => '[quote=$hcid|${project ? 'p' : 'u'}]';

abstract class BBNode {
  const new();
}

class BBText extends BBNode {
  const new(this.text);
  final String text;
  @override
  String toString() => 'Text(${text.replaceAll('\n', r'\n')})';
}

class BBTag extends BBNode {
  new(this.name, this.arg, [List<BBNode>? children]) : children = children ?? [];
  final String name;
  final String? arg;
  final List<BBNode> children;

  /// The text of the children, without tags (used by the raw tags).
  String get text => children.map((c) => c is BBText ? c.text : (c as BBTag).raw).join();

  /// The original markup of the node.
  String get raw => singleTags.contains(name)
      ? '[$name${arg == null ? '' : '=$arg'}]'
      : '[$name${arg == null ? '' : '=$arg'}]$text[/$name]';

  @override
  String toString() => 'Tag($name${arg == null ? '' : '=$arg'}, $children)';
}

final _tagRe = RegExp(r'\[(/?)([a-zA-Z*]+)(?:=([^\]\n]*)|(\s+[a-z]+=[^\]\n]*))?\]');

/// Strips the quotes the website allows around arguments: [url="..."]
String? _cleanArg(String? a) {
  if (a == null) return null;
  var s = a.trim();
  if (s.length >= 2 && ((s.startsWith('"') && s.endsWith('"')) || (s.startsWith("'") && s.endsWith("'")))) {
    s = s.substring(1, s.length - 1);
  }
  return s;
}

/// The end of an argument that holds tags itself, as the website's comment quotes do:
/// [commentquote=[user]bob[/user] [small][url="..."]→ c12[/url][/small]]. Returns the index of the
/// `]` that closes the tag, balancing the brackets from [start], or -1 at a new line or the end.
int _argEnd(String input, int start) {
  var depth = 0;
  for (var i = start; i < input.length; i++) {
    switch (input[i]) {
      case '\n':
        return -1;
      case '[':
        depth++;
      case ']':
        if (depth == 0) return i;
        depth--;
    }
  }
  return -1;
}

/// Parses an (HTML-escaped) message. With [cut] the message may end anywhere, as the text of the
/// live notifications does: the tags still open at the end close there, instead of turning back
/// into text, so that a quote or a spoiler cut in half stays one.
List<BBNode> parseBBCode(String escaped, {bool cut = false}) {
  var input = unescapeHtml(escaped).replaceAll('\r\n', '\n');
  // a tag cut in half is not text either
  if (cut) input = input.replaceFirst(RegExp(r'\[[^\]\n]*$'), '');
  final root = BBTag('', null);
  final stack = <BBTag>[root];
  var pos = 0;

  void addText(String t) {
    if (t.isEmpty) return;
    final children = stack.last.children;
    if (children.isNotEmpty && children.last is BBText) {
      children.last = BBText((children.last as BBText).text + t);
    } else {
      children.add(BBText(t));
    }
  }

  while (pos < input.length) {
    final matches = _tagRe.allMatches(input, pos).iterator;
    if (!matches.moveNext()) {
      addText(input.substring(pos));
      break;
    }
    final m = matches.current;
    addText(input.substring(pos, m.start));
    pos = m.end;

    final closing = m[1] == '/';
    final name = m[2]!.toLowerCase();
    // [list type="a" start="3"]: attributes are kept, unparsed, as the argument
    var arg = _cleanArg(m[3]) ?? m[4]?.trim();
    if (m[3] != null && m[3]!.contains('[')) {
      // the argument holds tags: it ends at the bracket that balances them
      final argStart = m.start + m[0]!.indexOf('=') + 1;
      final end = _argEnd(input, argStart);
      if (end > 0) {
        arg = _cleanArg(input.substring(argStart, end));
        pos = end + 1;
      }
    }

    if (closing) {
      // close the nearest open tag with this name; otherwise it is text
      final idx = stack.lastIndexWhere((t) => t.name == name);
      if (idx <= 0) {
        addText(m[0]!);
        continue;
      }
      // tags left open inside are turned back into text
      while (stack.length - 1 > idx) {
        _unwrap(stack);
      }
      stack.removeLast();
      continue;
    }

    if (singleTags.contains(name)) {
      if (name == '*' && !stack.any((t) => t.name == 'list')) {
        addText(m[0]!);
        continue;
      }
      if (name == '*') {
        // a list item: close the previous one
        if (stack.last.name == '*') stack.removeLast();
        final item = BBTag('*', null);
        stack.last.children.add(item);
        stack.add(item);
        continue;
      }
      stack.last.children.add(BBTag(name, arg));
      continue;
    }

    if (!pairedTags.contains(name)) {
      addText(m[0]!);
      continue;
    }

    if (rawTags.contains(name)) {
      // everything up to the matching closing tag is content
      final close = input.toLowerCase().indexOf('[/$name]', pos);
      if (close < 0 && !cut) {
        addText(m[0]!);
        continue;
      }
      final end = close < 0 ? input.length : close;
      final tag = BBTag(name, arg, [BBText(input.substring(pos, end))]);
      stack.last.children.add(tag);
      pos = close < 0 ? end : close + name.length + 3;
      continue;
    }

    final tag = BBTag(name, arg);
    stack.last.children.add(tag);
    stack.add(tag);
  }

  while (stack.length > 1) {
    if (stack.last.name == '*' || cut) {
      stack.removeLast();
      continue;
    }
    _unwrap(stack);
  }
  return root.children;
}

/// Removes the unclosed tag on top of the stack, keeping its opening markup as text.
void _unwrap(List<BBTag> stack) {
  final tag = stack.removeLast();
  final parent = stack.last.children;
  final i = parent.lastIndexOf(tag);
  if (tag.name == '*') return; // list items close implicitly
  parent
    ..removeAt(i)
    ..insertAll(i, [BBText('[${tag.name}${tag.arg == null ? '' : '=${tag.arg}'}]'), ...tag.children]);
  // merge adjacent texts
  for (var k = parent.length - 1; k > 0; k--) {
    if (parent[k] is BBText && parent[k - 1] is BBText) {
      parent[k - 1] = BBText((parent[k - 1] as BBText).text + (parent[k] as BBText).text);
      parent.removeAt(k);
    }
  }
}

/// The plain text of a message: no tags, for previews and notifications.
String plainText(String escaped, {int? max}) {
  final buffer = StringBuffer();
  void walk(List<BBNode> nodes) {
    for (final n in nodes) {
      if (n is BBText) {
        buffer.write(n.text);
      } else if (n is BBTag) {
        switch (n.name) {
          case 'img':
            buffer.write('[image]');
          case 'yt' || 'youtube' || 'video':
            buffer.write('[video]');
          case 'code' || 'c':
            buffer.write('[code]');
          case 'spoiler':
            buffer.write('[spoiler]');
          case 'url':
            n.arg == null ? buffer.write(n.text) : walk(n.children);
          case 'hr':
            buffer.write(' ');
          default:
            if (rawTags.contains(n.name)) {
              buffer.write(n.text);
            } else {
              walk(n.children);
            }
        }
      }
    }
  }

  walk(parseMessage(escaped));
  var s = buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  if (max != null && s.runes.length > max) {
    s = '${String.fromCharCodes(s.runes.take(max - 1))}…';
  }
  return s;
}

/// Characters of the preview of a message in a notification.
const previewLength = 140;

/// The preview of a message in a notification, with the rules of the website and of the API:
/// plain text without markup, quoted comments, quotes, spoilers or embeds, of at most
/// [previewLength] characters. The message may be cut (the payload of live notifications holds
/// its first 300 characters): a quote, spoiler or embed left open hides the rest.
String notificationPreview(String escaped) {
  const hidden = {'quote', 'commentquote', 'spoiler', 'img', 'video', 'youtube', 'yt', 'music', 'twitter', 'gist'};
  final buffer = StringBuffer();
  void walk(List<BBNode> nodes) {
    for (final n in nodes) {
      if (n is BBText) {
        buffer.write(n.text);
      } else if (n is BBTag) {
        if (hidden.contains(n.name)) {
          buffer.write(' ');
        } else if (n.name == 'url' && n.arg == null || rawTags.contains(n.name)) {
          buffer.write(n.text);
        } else {
          walk(n.children);
        }
      }
    }
  }

  walk(parseMessage(escaped, cut: true));
  var s = buffer.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.runes.length > previewLength) {
    s = '${String.fromCharCodes(s.runes.take(previewLength - 1)).trimRight()}…';
  }
  return s;
}

/// The id of a video of the media host ([Config.mediaUrl]) from its address, `<id>.webm`.
String? mediaVideoId(String url) {
  final base = RegExp.escape(Config.mediaUrl.replaceFirst(RegExp(r'/+$'), ''));
  return RegExp('^$base/([0-9A-Za-z]{7})\\.webm\$').firstMatch(url.trim())?[1];
}

final _videoFile = RegExp(r'\.(?:mp4|m4v|webm|mov)$', caseSensitive: false);

/// Whether [url] is the address of a video file, on any host: the app can play it. Only https,
/// as Android refuses the clear text.
bool isVideoFile(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty && _videoFile.hasMatch(uri.path);
}

/// The id of a YouTube video from one of its URLs.
String? youtubeId(String url) {
  final u = url.trim();
  final patterns = [
    RegExp(r'youtu\.be/([\w-]{11})'),
    RegExp(r'[?&]v=([\w-]{11})'),
    RegExp(r'youtube\.com/(?:embed|shorts|live)/([\w-]{11})'),
    RegExp(r'^([\w-]{11})$'),
  ];
  for (final p in patterns) {
    final m = p.firstMatch(u);
    if (m != null) return m[1];
  }
  return null;
}

/// Matches URLs and hashtags in plain text.
final linkOrHashtag = RegExp(
  r'(https?://[^\s<>\[\]"]+[^\s<>\[\]".,;:!?)\x27])|(?<![\w&#])#([\p{L}\p{N}_]{1,44})',
  unicode: true,
);

/// Escapes text like the website does before saving (used for the preview).
String escapeHtml(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#039;');
