// Parser of the messages of a server that stores them in Markdown, as written (the website's
// Markdown::render, tools/markdown/PLAN.md of nerdz.eu): CommonMark with tables,
// strikethrough and autolinks, plus the tags of NERDZ kept from BBCode — [user], [project],
// [m], [math], [wat], [commentquote=…] and [spoiler] on lines of their own — and the HTML tags
// <small>, <big>, <u>, <b>, <i>, <del>. Any other HTML is text.
//
// The result is the tree of the BBCode parser ([BBNode]), with the same tag names: the widgets,
// the plain text and the previews of the messages are the same for both formats.

import 'package:markdown/markdown.dart' as md;
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/config.dart';

/// Parses a Markdown message. With [cut] the message may end anywhere, as the text of the live
/// notifications does: a quote or a spoiler cut in half still holds the rest of the text.
List<BBNode> parseMarkdown(String text, {bool cut = false}) {
  var input = text.replaceAll('\r\n', '\n');
  // a tag cut in half is not text either
  if (cut) input = input.replaceFirst(RegExp(r'\[[^\]\n]*$'), '');
  final nodes = _document().parse(input);
  return _trim(_blocks(nodes));
}

/// Parses a line of Markdown without blocks: the header of a comment quote, the label of a spoiler.
List<BBNode> parseMarkdownInline(String text) => _trim(_inlines(_document().parseInline(text)));

md.Document _document() => md.Document(
  encodeHtml: false,
  // the syntaxes of CommonMark, after these
  blockSyntaxes: const [_ContainerSyntax(), md.TableSyntax()],
  inlineSyntaxes: [_NerdzSyntax(), _WatSyntax(), _TagSyntax(), md.StrikethroughSyntax(), md.AutolinkExtensionSyntax()],
);

/// `[commentquote=…]` and `[spoiler]` or `[spoiler=label]`, on a line of their own, open a block that
/// ends at its closing tag on a line of its own: what is between is Markdown. A block of code
/// or a block of the same kind in between holds its own closing tags.
class _ContainerSyntax extends md.BlockSyntax {
  const new();

  static final _open = RegExp(r'^\[(commentquote)=(.+)\][ \t]*$|^\[(spoiler)(?:=(.+))?\][ \t]*$', caseSensitive: false);
  static final _fence = RegExp('^ {0,3}(`{3,}|~{3,})');

  @override
  RegExp get pattern => _open;

  @override
  md.Node? parse(md.BlockParser parser) {
    final m = _open.firstMatch(parser.current.content)!;
    final tag = (m[1] ?? m[3]!).toLowerCase();
    final arg = m[2] ?? m[4];
    final close = RegExp('^\\[/$tag\\][ \\t]*\$', caseSensitive: false);
    final nested = RegExp('^\\[$tag(?:=.*)?\\][ \\t]*\$', caseSensitive: false);
    parser.advance();

    final lines = <md.Line>[];
    var depth = 0;
    String? fence;
    while (!parser.isDone) {
      final line = parser.current.content;
      if (fence != null) {
        if (RegExp('^ {0,3}${RegExp.escape(fence[0])}{${fence.length},}[ \\t]*\$').hasMatch(line)) fence = null;
      } else if (_fence.firstMatch(line) case final f?) {
        fence = f[1];
      } else if (nested.hasMatch(line)) {
        depth++;
      } else if (close.hasMatch(line)) {
        if (depth == 0) {
          parser.advance();
          break;
        }
        depth--;
      }
      lines.add(parser.current);
      parser.advance();
    }

    final children = md.BlockParser(lines, parser.document).parseLines();
    final element = md.Element('nerdz-$tag', children);
    if (arg != null) element.attributes['arg'] = arg;
    return element;
  }
}

/// `[user]name[/user]`, `[project]name[/project]`, `[m]tex[/m]`, `[math]tex[/math]`
class _NerdzSyntax extends md.InlineSyntax {
  new()
    : super(
        r'\[(user|project)\]([^\n]{1,90}?)\[/\1\]|\[(m|math)\]([\s\S]+?)\[/\3\]',
        // only where a tag can start: the regular expression is not tried at every character
        startCharacter: 0x5B,
        caseSensitive: false,
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final user = match[1] != null;
    final name = (user ? match[1]! : match[3]!).toLowerCase();
    parser.addNode(md.Element('nerdz-$name', [md.Text(user ? match[2]!.trim() : match[4]!)]));
    return true;
  }
}

/// `[wat]`, case sensitive like the website: `[WAT]` is text. A syntax that matches consumes
/// what it matched: it can't decline it.
class _WatSyntax extends md.InlineSyntax {
  new() : super(r'\[wat\](?!\()', startCharacter: 0x5B);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(md.Element.empty('nerdz-wat'));
    return true;
  }
}

/// The opening and closing HTML tags allowed: paired later (an unpaired one is text).
class _TagSyntax extends md.InlineSyntax {
  new() : super('<(/?)(small|big|u|b|i|del)>', startCharacter: 0x3C, caseSensitive: false);

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final element = md.Element.empty(match[1]!.isEmpty ? 'nerdz-open' : 'nerdz-close');
    element.attributes['tag'] = match[2]!.toLowerCase();
    element.attributes['raw'] = match[0]!;
    parser.addNode(element);
    return true;
  }
}

/// The address of a link: http(s) and mailto as they are, the paths of the site on the site.
/// Anything else is no link (the website shows its text only).
String? _href(String? href) {
  if (href == null) return null;
  final h = href.trim();
  if (h.startsWith('/') && !h.startsWith('//')) return '${Config.siteUrl}$h';
  // www.… is a site, as in the text
  if (RegExp(r'^www\.[^\s/]+\.\S+$', caseSensitive: false).hasMatch(h)) return 'https://$h';
  final scheme = RegExp('^([a-zA-Z][a-zA-Z0-9+.-]*):').firstMatch(h)?[1]?.toLowerCase();
  return scheme == 'http' || scheme == 'https' || scheme == 'mailto' ? h : null;
}

List<BBNode> _blocks(List<md.Node> nodes) {
  final ret = <BBNode>[];
  for (final n in nodes) {
    ret.addAll(_block(n));
  }
  return ret;
}

const _paragraphEnd = BBText('\n\n');

List<BBNode> _block(md.Node n) {
  if (n is md.Text) return [BBText(n.text), _paragraphEnd];
  if (n is! md.Element) return const [];
  final children = n.children ?? const <md.Node>[];
  switch (n.tag) {
    case 'p':
      final inline = _inlines(children);
      // a link alone on its line to a video (YouTube, or of the media host): its player, as on
      // the website; the video files of the other hosts too
      final link = inline.length == 1 ? inline.first : null;
      if (link is BBTag && link.name == 'url') {
        final url = link.arg ?? '';
        if (url == link.text &&
            (youtubeId(url) != null || mediaVideoId(url) != null || isVideoFile(url)) &&
            RegExp('^https?://').hasMatch(url)) {
          return [
            BBTag('video', null, [BBText(url)]),
          ];
        }
      }
      return [...inline, _paragraphEnd];
    case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
      final bold = BBTag('b', null, _inlines(children));
      return [
        if (n.tag == 'h1' || n.tag == 'h2') BBTag('big', null, [bold]) else bold,
        _paragraphEnd,
      ];
    case 'blockquote':
      return [BBTag('quote', null, _trim(_blocks(children)))];
    case 'nerdz-commentquote' || 'nerdz-spoiler':
      return [BBTag(n.tag.substring(6), n.attributes['arg'], _trim(_blocks(children)))];
    case 'pre':
      final code = children.whereType<md.Element>().firstOrNull;
      final lang = (code?.attributes['class'] ?? '').replaceFirst('language-', '');
      final text = (code ?? n).textContent.replaceFirst(RegExp(r'\n$'), '');
      return [
        BBTag('code', lang, [BBText(text)]),
      ];
    case 'ul' || 'ol':
      final start = n.attributes['start'] ?? '1';
      final items = [
        for (final li in children.whereType<md.Element>().where((e) => e.tag == 'li'))
          BBTag('*', null, _trim(_listItem(li.children ?? const []))),
      ];
      return [BBTag('list', n.tag == 'ol' ? 'type="1" start="$start"' : null, items)];
    case 'hr':
      return [BBTag('hr', null)];
    case 'table':
      return [..._table(n), _paragraphEnd];
    default:
      return [..._inlines(children), _paragraphEnd];
  }
}

/// The items of a tight list hold their text without a paragraph.
List<BBNode> _listItem(List<md.Node> children) {
  final ret = <BBNode>[];
  for (final c in children) {
    if (c is md.Text) {
      ret.addAll(_inlines([c]));
    } else if (c is md.Element && const {'strong', 'em', 'del', 'code', 'a', 'img', 'br'}.contains(c.tag)) {
      ret.addAll(_inlines([c]));
    } else if (c is md.Element &&
        c.tag.startsWith('nerdz-') &&
        !const {'nerdz-commentquote', 'nerdz-spoiler'}.contains(c.tag)) {
      ret.addAll(_inlines([c]));
    } else {
      ret.addAll(_block(c));
    }
  }
  return ret;
}

/// A table as lines of text: its header in bold, its cells separated by a bar.
List<BBNode> _table(md.Element table) {
  final ret = <BBNode>[];
  for (final section in (table.children ?? const <md.Node>[]).whereType<md.Element>()) {
    for (final row in (section.children ?? const <md.Node>[]).whereType<md.Element>()) {
      final cells = (row.children ?? const <md.Node>[]).whereType<md.Element>().toList();
      for (var i = 0; i < cells.length; i++) {
        if (i > 0) ret.add(const BBText(' | '));
        final content = _inlines(cells[i].children ?? const []);
        ret.add(section.tag == 'thead' ? BBTag('b', null, content) : BBTag('n', null, content));
      }
      ret.add(const BBText('\n'));
    }
  }
  return ret;
}

List<BBNode> _inlines(List<md.Node> nodes) {
  // the allowed HTML tags, paired: an opening tag holds what follows up to its closing tag
  final root = BBTag('', null);
  final stack = <(BBTag, String)>[(root, '')];
  void add(BBNode node) {
    final children = stack.last.$1.children;
    if (node is BBText && children.isNotEmpty && children.last is BBText) {
      children.last = BBText((children.last as BBText).text + node.text);
    } else {
      children.add(node);
    }
  }

  for (final n in nodes) {
    if (n is md.Element && n.tag == 'nerdz-open') {
      final tag = BBTag(n.attributes['tag']!, null);
      stack.add((tag, n.attributes['raw']!));
      continue;
    }
    if (n is md.Element && n.tag == 'nerdz-close') {
      final name = n.attributes['tag']!;
      final at = stack.lastIndexWhere((e) => e.$1.name == name && e.$1 != root);
      if (at <= 0) {
        add(BBText(n.attributes['raw']!));
        continue;
      }
      // the tags opened after it and not closed are text
      while (stack.length > at + 1) {
        _unwrap(stack);
      }
      final (tag, _) = stack.removeLast();
      add(tag);
      continue;
    }
    _inline(n).forEach(add);
  }
  while (stack.length > 1) {
    _unwrap(stack);
  }
  return root.children;
}

/// An opening tag without its closing one: its markup, as text, then its children.
void _unwrap(List<(BBTag, String)> stack) {
  final (tag, raw) = stack.removeLast();
  final parent = stack.last.$1.children;
  for (final c in [BBText(raw), ...tag.children]) {
    if (c is BBText && parent.isNotEmpty && parent.last is BBText) {
      parent.last = BBText((parent.last as BBText).text + c.text);
    } else {
      parent.add(c);
    }
  }
}

List<BBNode> _inline(md.Node n) {
  if (n is md.Text) return [BBText(n.text)];
  if (n is! md.Element) return const [];
  final children = n.children ?? const <md.Node>[];
  switch (n.tag) {
    case 'strong':
      return [BBTag('b', null, _inlines(children))];
    case 'em':
      return [BBTag('i', null, _inlines(children))];
    case 'del':
      return [BBTag('del', null, _inlines(children))];
    case 'code':
      return [
        BBTag('icode', null, [BBText(n.textContent)]),
      ];
    case 'br':
      return const [BBText('\n')];
    case 'a':
      final href = _href(n.attributes['href']);
      var label = _inlines(children);
      // a link without text shows where it goes, and nothing written ever disappears
      if (n.textContent.trim().isEmpty && !children.any((c) => c is md.Element && c.tag == 'img')) {
        label = [BBText((n.attributes['href'] ?? '').trim())];
      }
      if (href == null) return label;
      return [BBTag('url', href, label)];
    case 'img':
      final src = n.attributes['src'] ?? '';
      if (!RegExp('^https?://').hasMatch(src)) return [BBText(n.attributes['alt'] ?? '')];
      return [
        BBTag('img', null, [BBText(src)]),
      ];
    case 'nerdz-user' || 'nerdz-project' || 'nerdz-m' || 'nerdz-math':
      return [
        BBTag(n.tag.substring(6), null, [BBText(n.textContent)]),
      ];
    case 'nerdz-wat':
      return [BBTag('wat', null)];
    default:
      return _inlines(children);
  }
}

/// Without the newlines at the end, as the BBCode of the website has none between blocks.
List<BBNode> _trim(List<BBNode> nodes) {
  while (nodes.isNotEmpty && nodes.last is BBText) {
    // not a regular expression: \s+$ backtracks over a long run of spaces that is not at the end
    final t = (nodes.last as BBText).text.trimRight();
    if (t.isEmpty) {
      nodes.removeLast();
    } else {
      nodes.last = BBText(t);
      break;
    }
  }
  return nodes;
}
