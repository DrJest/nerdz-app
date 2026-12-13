import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/bbcode/bbcode.dart';

void main() {
  test('unescapes the HTML stored by the site and the API', () {
    expect(unescapeHtml('&lt;b&gt; &amp; &quot;x&quot; &#039;y&#39; &#34;'), '<b> & "x" \'y\' "');
  });

  test('parses nested tags', () {
    final nodes = parseBBCode('hello [b]bold [i]both[/i][/b]!');
    expect(nodes.length, 3);
    final b = nodes[1] as BBTag;
    expect(b.name, 'b');
    expect((b.children[1] as BBTag).name, 'i');
    expect((nodes[2] as BBText).text, '!');
  });

  test('code is not parsed and keeps its content', () {
    final nodes = parseBBCode('[code=c]#include &lt;stdio.h&gt;\n[b]x[/b][/code]');
    final code = nodes.single as BBTag;
    expect(code.name, 'code');
    expect(code.arg, 'c');
    expect(code.text, '#include <stdio.h>\n[b]x[/b]');
  });

  test('unbalanced and unknown tags stay text', () {
    expect(plainText('[b]open [foo]x[/foo] [/i]'), '[b]open [foo]x[/foo] [/i]');
  });

  test('quotes with arguments, url with quotes', () {
    final nodes = parseBBCode('[quote=linus]Talk is cheap.[/quote][url=&quot;https://a.b&quot;]link[/url]');
    expect((nodes.first as BBTag).arg, 'linus');
    expect((nodes[1] as BBTag).arg, 'https://a.b');
    expect((nodes[1] as BBTag).text, 'link');
  });

  test('lists', () {
    final list = parseBBCode('[list][*]one[*]two[/list]').single as BBTag;
    expect(list.children.whereType<BBTag>().map((t) => t.name), ['*', '*']);
    expect(plainText('[list][*]one[*]two[/list]'), 'onetwo');
  });

  test('plain text previews', () {
    expect(plainText('[spoiler=what?]A moth.[/spoiler] #history'), '[spoiler] #history');
    expect(plainText('[user]tester[/user] hi', max: 8), 'tester …');
  });

  test('youtube ids', () {
    expect(youtubeId('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=1'), 'dQw4w9WgXcQ');
    expect(youtubeId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
    expect(youtubeId('https://example.com'), isNull);
  });

  test('links and hashtags', () {
    final m = linkOrHashtag.allMatches('see https://nerdz.eu/x. and #php, not a&#39;').toList();
    expect(m.map((e) => e[0]), ['https://nerdz.eu/x', '#php']);
  });

  test('notification previews follow the rules of the website', () {
    expect(
      notificationPreview(
        '[commentquote=[user]a[/user]][commentquote=b]in[/commentquote]out[/commentquote] mine &amp; yours',
      ),
      'mine & yours',
    );
    expect(notificationPreview('see [spoiler]secret[/spoiler] [quote=bob]old[/quote]this'), 'see this');
    expect(notificationPreview('[img]http://x/y.png[/img]pic [url=http://e.eu]link[/url]'), 'pic link');
    final long = notificationPreview('è' * 300);
    expect(long.runes.length, previewLength);
    expect(long.endsWith('…'), isTrue);
  });
}
