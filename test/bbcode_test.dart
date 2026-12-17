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

  test('comment quotes of the website: the argument holds tags', () {
    const url = 'https://www.nerdz.eu/Nerdz:223#c25014';
    final nodes = parseBBCode(
      '[commentquote=[user]nessuno[/user] [small][url=&quot;$url&quot;]→ c25014[/url][/small]]Avrei hostato postfix[/commentquote]oppure il recupero',
    );
    final quote = nodes.first as BBTag;
    expect(quote.name, 'commentquote');
    expect(
      quote.arg,
      '[user]nessuno[/user] [small][url="https://www.nerdz.eu/Nerdz:223#c25014"]→ c25014[/url][/small]',
    );
    expect(quote.text, 'Avrei hostato postfix');
    expect((nodes.last as BBText).text, 'oppure il recupero');

    final header = parseBBCode(quote.arg!);
    expect((header.first as BBTag).text, 'nessuno');
    // with unbalanced brackets the argument ends at the first ], as before
    expect((parseBBCode('[quote=a[b]x[/quote]').first as BBTag).arg, 'a[b');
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

  test('notification previews of cut messages hide what is left open', () {
    // the live notification of a comment that starts with a quote, cut inside it
    expect(
      notificationPreview(
        '[commentquote=[user]strcmp[/user] [small][url=&quot;https://www.nerdz.eu/a.1#c1&quot;]→ c1[/url][/small]]se serve lunedi',
      ),
      '',
    );
    expect(
      notificationPreview('reply [commentquote=[user]a[/user]]x[/commentquote] mine [commentquote=[user]b[/user] [sma'),
      'reply mine',
    );
    expect(notificationPreview('look [spoiler]the [b]killer[/b] is'), 'look');
    expect(notificationPreview('pic [img]http://x/y'), 'pic');
    expect(notificationPreview('mine [commentquote=[us'), 'mine');
    expect(notificationPreview('[b]bold [i]and italic'), 'bold and italic');
    // messages shown whole keep what is not closed as text
    expect(plainText('look [spoiler]the killer is'), 'look [spoiler]the killer is');
  });
}
