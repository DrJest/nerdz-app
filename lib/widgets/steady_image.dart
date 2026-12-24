import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';

/// The image at [url], from the disk cache that CachedNetworkImage uses too, whose animation keeps
/// the speed of its file: see [SteadyImageCompleter].
@immutable
class SteadyNetworkImage extends ImageProvider<SteadyNetworkImage> {
  const new(this.url);

  final String url;

  @override
  Future<SteadyNetworkImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(SteadyNetworkImage key, ImageDecoderCallback decode) =>
      SteadyImageCompleter(_load(key, decode));

  Future<ui.Codec> _load(SteadyNetworkImage key, ImageDecoderCallback decode) async {
    try {
      final file = await DefaultCacheManager().getSingleFile(key.url);
      return await decode(await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes()));
    } on Object {
      // not kept as failed: the next widget that shows it tries again
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is SteadyNetworkImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

/// Plays an animation at its own speed.
///
/// A frame can only appear when the screen refreshes. The completers of Flutter and of
/// cached_network_image count the duration of a frame from the refresh that showed it, so every
/// delay adds up: 30 ms frames last at least 33 ms. Here each frame is due when the previous one
/// was due, plus its duration: a late frame is followed by a shorter one.
class SteadyImageCompleter extends ImageStreamCompleter {
  new(Future<ui.Codec> codec) {
    unawaited(codec.then(_ready, onError: _failed));
  }

  /// When it is later than this (the app was suspended), the animation goes on from where it was.
  static const _maxLag = Duration(milliseconds: 100);

  ui.Codec? _codec;

  /// The frame to show next, and when; at once if [_due] is null.
  ui.FrameInfo? _next;
  Duration? _due;

  int _shown = 0;
  bool _decoding = false;
  bool _scheduled = false;
  bool _disposed = false;
  Timer? _timer;

  void _ready(ui.Codec codec) {
    if (_disposed) return codec.dispose();
    _codec = codec;
    if (hasListeners) unawaited(_advance());
  }

  void _failed(Object error, StackTrace stack) {
    if (_disposed) return;
    reportError(context: ErrorDescription('loading an image'), exception: error, stack: stack, silent: true);
  }

  /// Whether the animation was played as many times as its file says.
  bool _finished(ui.Codec codec) => codec.frameCount == 1
      ? _shown > 0
      : codec.repetitionCount >= 0 && _shown >= codec.frameCount * (codec.repetitionCount + 1);

  /// Decodes the next frame, unless it is there, and schedules it.
  Future<void> _advance() async {
    final codec = _codec;
    if (codec == null || _decoding || _finished(codec)) return;
    if (_next == null) {
      _decoding = true;
      try {
        final frame = await codec.getNextFrame();
        if (_disposed) return frame.image.dispose();
        _next = frame;
      } on Object catch (e, stack) {
        return _failed(e, stack);
      } finally {
        _decoding = false;
      }
    }
    if (hasListeners) _schedule();
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance.scheduleFrameCallback(_refresh);
  }

  /// The screen refreshes at [now]: shows the next frame if it is due.
  void _refresh(Duration now) {
    _scheduled = false;
    final frame = _next;
    if (_disposed || !hasListeners || frame == null) return;
    final due = _due ?? now;
    if (now < due) {
      _timer?.cancel();
      _timer = Timer((due - now) * timeDilation, _schedule);
      return;
    }
    _due = (now - due > _maxLag ? now : due) + frame.duration;
    _next = null;
    _shown++;
    setImage(ImageInfo(image: frame.image));
    if (!_disposed && hasListeners) unawaited(_advance());
  }

  @override
  void addListener(ImageStreamListener listener) {
    final resumed = !hasListeners;
    super.addListener(listener);
    if (resumed) unawaited(_advance());
  }

  @override
  void removeListener(ImageStreamListener listener) {
    super.removeListener(listener);
    if (!hasListeners) _timer?.cancel();
  }

  @override
  void onDisposed() {
    super.onDisposed();
    _disposed = true;
    _timer?.cancel();
    _next?.image.dispose();
    _next = null;
    _codec?.dispose();
  }
}
