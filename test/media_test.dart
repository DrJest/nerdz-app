import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/widgets/media_upload.dart';

TextEditingValue _at(String text, int caret) => TextEditingValue(
  text: text,
  selection: TextSelection.collapsed(offset: caret),
);

void main() {
  group('MediaFile', () {
    test('from the media host and from the public list', () {
      final mine = MediaFile.fromJson({
        'id': 'PtY2MXU',
        'type': 'image',
        'status': 'ready',
        'url': 'https://i.nerdz.eu/PtY2MXU.webp',
        'thumbnail': 'https://i.nerdz.eu/PtY2MXU.thumb.webp',
        'width': 800,
        'height': 600,
        'size': 51234,
        'created_at': '2026-12-22T10:00:00Z',
      });
      expect(mine.ready, isTrue);
      expect(mine.isVideo, isFalse);
      expect(mine.postPid, 0);
      expect(mine.markup(markdown: true), '![](https://i.nerdz.eu/PtY2MXU.webp)');
      expect(mine.markup(markdown: false), '[img]https://i.nerdz.eu/PtY2MXU.webp[/img]');

      final public = MediaFile.fromJson({
        'id': 'h5VNsYU',
        'type': 'video',
        'url': 'https://i.nerdz.eu/h5VNsYU.webm',
        'thumbnail': 'https://i.nerdz.eu/h5VNsYU.thumb.webp',
        'poster': 'https://i.nerdz.eu/h5VNsYU.poster.webp',
        'duration': 12.4,
        'created_at': '2026-12-22T10:00:00Z',
        'post': {'project': false, 'board_id': 1, 'board': 'nessuno', 'pid': 7448},
      });
      // the public list has no status: only ready files are in it
      expect(public.ready, isTrue);
      expect(public.isVideo, isTrue);
      expect(public.postBoard, 'nessuno');
      expect(public.postPid, 7448);
      expect(public.markup(markdown: true), 'https://i.nerdz.eu/h5VNsYU.webm');
      expect(videoDuration(public.duration), '0:12');
    });
  });

  group('upload placeholders', () {
    test('the name without what breaks the Markdown', () {
      expect(uploadPlaceholder('a [b] (c).png', 3), '![Uploading a b c.png… (3)]()');
      expect(uploadPlaceholder('[]', 1), '![Uploading file… (1)]()');
    });

    test('inserted as a paragraph of its own', () {
      expect(insertParagraph(_at('', 0), 'X').text, 'X');
      final v = insertParagraph(_at('hello world', 5), 'X');
      expect(v.text, 'hello\n\nX\n\nworld');
      expect(v.selection.baseOffset, 'hello\n\nX'.length);
      expect(insertParagraph(_at('hello\n', 6), 'X').text, 'hello\n\nX');
    });

    test('found while the upload is in progress', () {
      final mark = uploadPlaceholder('clip [1].mp4', 7);
      expect(hasUploadPlaceholder('hello\n\n$mark\n\nworld'), isTrue);
      expect(hasUploadPlaceholder('hello ![](https://i.nerdz.eu/PtY2MXU.webp)'), isFalse);
      expect(hasUploadPlaceholder('![Uploading by hand]()'), isFalse);
    });

    test('replaced by the file, or taken away with its paragraph', () {
      const mark = '![Uploading a.png… (1)]()';
      final v = _at('hello\n\n$mark\n\nworld', 2);
      final done = replacePlaceholder(v, mark, '![](u)')!;
      expect(done.text, 'hello\n\n![](u)\n\nworld');
      expect(done.selection.baseOffset, 2);
      expect(replacePlaceholder(v, mark, '')!.text, 'hello\n\nworld');
      expect(replacePlaceholder(_at('hello', 0), mark, 'x'), isNull);
    });
  });

  test('video names and sizes', () {
    expect(isVideoName('clip.MP4'), isTrue);
    expect(isVideoName('photo.jpg'), isFalse);
    expect(fileSize(2 * 1024 * 1024), '2.0 MB');
    expect(fileSize(1500), '2 KB');
  });
}
