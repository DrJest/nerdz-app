import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/bbcode/markdown.dart';

/// Every message of a corpus parses, in a time linear in its length: a file of lines `key<TAB>base64 of the Markdown`
/// (the converted messages of nerdz.eu, tools/markdown), named by NERDZ_MARKDOWN_CORPUS.
/// Skipped without it.
void main() {
  final path = Platform.environment['NERDZ_MARKDOWN_CORPUS'];
  test(
    'every message of the corpus parses',
    () {
      final slow = <String>[];
      var count = 0;
      final watch = Stopwatch();
      for (final line in File(path!).readAsLinesSync()) {
        final tab = line.indexOf('\t');
        final key = line.substring(0, tab);
        final text = utf8.decode(base64.decode(line.substring(tab + 1).replaceAll(r'\n', '')), allowMalformed: true);
        watch
          ..reset()
          ..start();
        parseMarkdown(text);
        MessageFormat.markdown = true;
        plainText(text);
        notificationPreview(text.length > 300 ? text.substring(0, 300) : text);
        // linear in the length: a 450 KB post takes less than a second
        if (watch.elapsedMilliseconds > 200 + text.length ~/ 200) slow.add('$key: ${watch.elapsedMilliseconds}ms');
        count++;
      }
      expect(slow, isEmpty, reason: '$count messages');
    },
    skip: path == null ? 'NERDZ_MARKDOWN_CORPUS not set' : false,
    timeout: const Timeout(Duration(minutes: 30)),
  );
}
