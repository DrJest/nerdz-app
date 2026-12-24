import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/widgets/steady_image.dart';

class _Frame implements ui.FrameInfo {
  new(this.image, this.duration);
  @override
  final ui.Image image;
  @override
  final Duration duration;
}

/// An animation of [frameCount] frames of 30 ms, as the reactions are.
class _Codec implements ui.Codec {
  new(this._image, {this.frameCount = 20, this.repetitionCount = -1});
  final ui.Image _image;
  bool disposed = false;

  @override
  final int frameCount;
  @override
  final int repetitionCount;
  @override
  Future<ui.FrameInfo> getNextFrame() async => _Frame(_image.clone(), const Duration(milliseconds: 30));
  @override
  void dispose() => disposed = true;
}

const _refresh = Duration(microseconds: 16667);

void main() {
  late ui.Image image;
  setUp(() async => image = await createTestImage(cache: false));
  tearDown(() => image.dispose());

  /// Refreshes the screen at 60 Hz for [time].
  Future<void> play(WidgetTester tester, Duration time) async {
    for (var t = Duration.zero; t < time; t += _refresh) {
      await tester.pump(_refresh);
    }
  }

  testWidgets('an animation keeps its speed on a 60 Hz screen', (tester) async {
    final completer = SteadyImageCompleter(Future.syncValue(_Codec(image)));
    var shown = 0;
    final listener = ImageStreamListener((i, _) {
      shown++;
      i.dispose();
    });
    completer.addListener(listener);
    await play(tester, const Duration(seconds: 3));
    // 100 frames of 30 ms; 90 or fewer when the delays add up
    expect(shown, inInclusiveRange(98, 101));
    completer.removeListener(listener);
    await play(tester, const Duration(milliseconds: 100));
  });

  testWidgets('it stops when nobody looks, and goes on without hurrying', (tester) async {
    final codec = _Codec(image);
    final completer = SteadyImageCompleter(Future.syncValue(codec));
    final handle = completer.keepAlive();
    var shown = 0;
    final listener = ImageStreamListener((i, _) {
      shown++;
      i.dispose();
    });
    completer.addListener(listener);
    await play(tester, const Duration(milliseconds: 300));
    completer.removeListener(listener);
    final before = shown;
    await play(tester, const Duration(seconds: 2));
    expect(shown, before);
    completer.addListener(listener);
    await play(tester, const Duration(milliseconds: 300));
    // the ones of 300 ms, and the current one given to the new listener
    expect(shown - before, inInclusiveRange(9, 13));
    completer.removeListener(listener);
    handle.dispose();
    expect(codec.disposed, isTrue);
  });

  testWidgets('it plays as many times as its file says; a still is shown once', (tester) async {
    for (final (codec, frames) in [
      (_Codec(image, frameCount: 5, repetitionCount: 1), 10),
      (_Codec(image, frameCount: 1), 1),
    ]) {
      final completer = SteadyImageCompleter(Future.syncValue(codec));
      var shown = 0;
      final listener = ImageStreamListener((i, _) {
        shown++;
        i.dispose();
      });
      completer.addListener(listener);
      await play(tester, const Duration(seconds: 1));
      expect(shown, frames);
      completer.removeListener(listener);
    }
  });
}
