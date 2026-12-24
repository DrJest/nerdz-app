import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/bbcode/markdown.dart';
import 'package:nerdz/config.dart';

/// The tree as a short string: `Text(…)` and `Tag(name=arg, [children])`.
String tree(List<BBNode> nodes) => nodes.map((n) => n.toString()).join(', ');

BBTag tagOf(List<BBNode> nodes, String name) => _find(nodes, name) ?? (throw StateError('no $name in ${tree(nodes)}'));

BBTag? _find(List<BBNode> nodes, String name) {
  for (final n in nodes.whereType<BBTag>()) {
    if (n.name == name) return n;
    final inner = _find(n.children, name);
    if (inner != null) return inner;
  }
  return null;
}

void main() {
  tearDown(() => MessageFormat.markdown = false);

  test('formatting, as the tags of BBCode', () {
    final nodes = parseMarkdown('**b** *i* ~~s~~ <u>u</u> <small>sm</small> `#c`');
    expect(
      tree(nodes),
      'Tag(b, [Text(b)]), Text( ), Tag(i, [Text(i)]), Text( ), Tag(del, [Text(s)]), Text( ), Tag(u, [Text(u)]), '
      'Text( ), Tag(small, [Text(sm)]), Text( ), Tag(icode, [Text(#c)])',
    );
  });

  test('HTML is text, but for the allowed tags in pairs', () {
    expect(
      plainTextOfMarkdown('<script>x</script> <b onclick="y">z</b> <u>open'),
      '<script>x</script> <b onclick="y">z</b> <u>open',
    );
    expect(tree(parseMarkdown('<b>a <i>b</b>')), 'Tag(b, [Text(a <i>b)])');
  });

  test('links: http(s) and mailto, the paths of the site, nothing else', () {
    expect(tagOf(parseMarkdown('[x](https://e.com/a)'), 'url').arg, 'https://e.com/a');
    expect(tagOf(parseMarkdown('[x](/bob.12#c3)'), 'url').arg, '${Config.siteUrl}/bob.12#c3');
    expect(tree(parseMarkdown('[x](javascript:alert(1))')), 'Text(x)');
    expect(tree(parseMarkdown('[x](//evil.example/a)')), 'Text(x)');
    expect(tagOf(parseMarkdown('see https://e.com/a.'), 'url').arg, 'https://e.com/a');
    expect(tree(parseMarkdown('![alt](javascript:x)')), 'Text(alt)');
    expect(tagOf(parseMarkdown('![alt](https://e.com/a.png)'), 'img').text, 'https://e.com/a.png');
  });

  test('no link disappears: an empty one shows where it goes, www.… is a site', () {
    final empty = tagOf(parseMarkdown('[](www.piedini.net)'), 'url');
    expect(empty.arg, 'https://www.piedini.net');
    expect(empty.text, 'www.piedini.net');
    expect(tagOf(parseMarkdown('[piedini](www.piedini.net)'), 'url').text, 'piedini');
    expect(tree(parseMarkdown('[](javascript:alert(1))')), 'Text(javascript:alert(1))');
    expect(_find(tagOf(parseMarkdown('[![a](https://e.com/a.png)](https://e.com)'), 'url').children, 'img'), isNotNull);
  });

  test('the tags of NERDZ', () {
    final nodes = parseMarkdown(
      r'[user]bob[/user] [project]P[/project] [m]x^2[/m] [math]\frac{a}{b}[/math] [wat] [WAT]',
    );
    expect(tagOf(nodes, 'user').text, 'bob');
    expect(tagOf(nodes, 'project').text, 'P');
    expect(tagOf(nodes, 'm').text, 'x^2');
    expect(tagOf(nodes, 'math').text, r'\frac{a}{b}');
    expect(tagOf(nodes, 'wat').children, isEmpty);
    expect(plainTextOfMarkdown('[WAT]'), '[WAT]');
    // not in code
    expect(tree(parseMarkdown('`[user]bob[/user]`')), 'Tag(icode, [Text([user]bob[/user])])');
  });

  test('blocks of code keep their text and name their language', () {
    final code = parseMarkdown('```php\n<?php echo "[b]x[/b]"; # no\n```').single as BBTag;
    expect(code.name, 'code');
    expect(code.arg, 'php');
    expect(code.text, '<?php echo "[b]x[/b]"; # no');
  });

  test('comment quotes and spoilers, nested, with code holding their closing tags', () {
    const text =
        '[commentquote=[user]a[/user] <small>[→ c1](/a.1#c1)</small>]\n'
        '[commentquote=[user]b[/user]]\ninner\n[/commentquote]\n'
        '```\n[/commentquote]\n```\n'
        'outer\n'
        '[/commentquote]\n'
        'reply\n'
        '[spoiler=got]\nsecret **x**\n[/spoiler]';
    final nodes = parseMarkdown(text);
    final quote = nodes.first as BBTag;
    expect(quote.name, 'commentquote');
    expect(quote.arg, '[user]a[/user] <small>[→ c1](/a.1#c1)</small>');
    expect((quote.children.first as BBTag).name, 'commentquote');
    expect(tagOf(quote.children, 'code').text, '[/commentquote]');
    final header = parseMarkdownInline(quote.arg!);
    expect(tagOf(header, 'user').text, 'a');
    expect(tagOf(header, 'url').arg, '${Config.siteUrl}/a.1#c1');
    final spoiler = tagOf(nodes, 'spoiler');
    expect(spoiler.arg, 'got');
    expect(tagOf(spoiler.children, 'b').text, 'x');
  });

  test('quotes and lists', () {
    expect(tagOf(parseMarkdown('> **bob:**\n> hi'), 'quote').children.length, greaterThan(0));
    final list = tagOf(parseMarkdown('3. three\n4. **four**'), 'list');
    expect(list.arg, 'type="1" start="3"');
    expect(list.children.length, 2);
    expect(tagOf(parseMarkdown('- a\n- b'), 'list').arg, isNull);
  });

  test('a YouTube link alone on its line is its player', () {
    const url = 'https://www.youtube.com/watch?v=dQw4w9WgXcQ';
    expect(tagOf(parseMarkdown(url), 'video').text, url);
    expect(() => tagOf(parseMarkdown('see $url'), 'video'), throwsStateError);
  });

  test('a video of the media host alone on its line is its player', () {
    const url = '${Config.mediaUrl}/h5VNsYU.webm';
    expect(mediaVideoId(url), 'h5VNsYU');
    expect(tagOf(parseMarkdown(url), 'video').text, url);
    expect(() => tagOf(parseMarkdown('see $url'), 'video'), throwsStateError);
    // images, posters and other hosts are not videos
    expect(mediaVideoId('${Config.mediaUrl}/h5VNsYU.webp'), isNull);
    expect(mediaVideoId('${Config.mediaUrl}/h5VNsYU.poster.webp'), isNull);
    expect(mediaVideoId('https://example.com/h5VNsYU.webm'), isNull);
  });

  test('a video file of another host alone on its line is its player', () {
    const url = 'https://files.example.com/pcb4l9.mp4';
    expect(isVideoFile(url), isTrue);
    expect(isVideoFile('https://example.com/a.WEBM?x=1'), isTrue);
    expect(tagOf(parseMarkdown(url), 'video').text, url);
    expect(() => tagOf(parseMarkdown('see $url'), 'video'), throwsStateError);
    // pages, and what Android does not load
    expect(isVideoFile('https://example.com/a.mp4/page'), isFalse);
    expect(isVideoFile('https://example.com/?f=a.mp4'), isFalse);
    expect(isVideoFile('https://www.mov'), isFalse);
    expect(isVideoFile('http://example.com/a.mp4'), isFalse);
  });

  test('the format of the server, from the headers of the API', () {
    MessageFormat.observe(200, {'x-nerdz-message-format': 'markdown'});
    expect(MessageFormat.markdown, isTrue);
    // an error page of a proxy: no change
    MessageFormat.observe(502, {});
    expect(MessageFormat.markdown, isTrue);
    // an entity is its character, as on the website (CommonMark)
    expect(plainText('**a** &amp;'), 'a &');
    expect(editableText('a &amp; <b>'), 'a &amp; <b>');
    MessageFormat.observe(200, {});
    expect(MessageFormat.markdown, isFalse);
    expect(plainText('[b]a[/b] &amp;'), 'a &');
  });

  test('a quote of a comment is the tag that the server expands', () {
    expect(quoteTag(661554, project: false), '[quote=661554|u]');
    expect(quoteTag(12, project: true), '[quote=12|p]');
  });

  test('notification previews hide quotes and spoilers, cut ones too', () {
    MessageFormat.markdown = true;
    expect(notificationPreview('hi\n[spoiler]\nsecret\n[/spoiler]\n> old\n\n**there**'), 'hi there');
    expect(notificationPreview('[commentquote=[user]a[/user]]\nquoted text that was cu'), '');
  });
}

String plainTextOfMarkdown(String text) {
  MessageFormat.markdown = true;
  return plainText(text);
}
