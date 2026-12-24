import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// The player of video_player on Linux, which has none: GStreamer, in linux/runner/video.cc.
class LinuxVideoPlayer extends VideoPlayerPlatform {
  new() {
    _channel.setMethodCallHandler((call) async => _onEvent(call));
  }

  static const _channel = MethodChannel('eu.nerdz.app/video');

  /// By player. The first events can come before the app listens: they wait there.
  final _events = <int, StreamController<VideoEvent>>{};

  static void register() => VideoPlayerPlatform.instance = LinuxVideoPlayer();

  /// Whether the installed plugins of GStreamer decode the usual video files (H.264 and AAC). The
  /// "good" ones, that the app needs, only decode the WebM of the media host.
  static Future<bool> playsFiles() async => await _channel.invokeMethod<bool>('playsFiles') ?? false;

  void _onEvent(MethodCall call) {
    final args = call.arguments as Map<Object?, Object?>;
    final events = _events[args['id']! as int];
    switch (call.method) {
      case 'initialized':
        events?.add(
          VideoEvent(
            eventType: VideoEventType.initialized,
            duration: Duration(milliseconds: args['duration']! as int),
            size: Size((args['width']! as int).toDouble(), (args['height']! as int).toDouble()),
          ),
        );
      case 'completed':
        events?.add(VideoEvent(eventType: VideoEventType.completed));
      case 'bufferingStart':
        events?.add(VideoEvent(eventType: VideoEventType.bufferingStart));
      case 'bufferingEnd':
        events?.add(VideoEvent(eventType: VideoEventType.bufferingEnd));
      case 'error':
        events?.addError(PlatformException(code: 'VideoError', message: args['message']! as String));
    }
  }

  Future<T?> _call<T>(String method, int id, [Object? to]) => _channel.invokeMethod<T>(method, {'id': id, 'to': to});

  @override
  Future<void> init() => _channel.invokeMethod<void>('init');

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    final id = await _channel.invokeMethod<int>('create', {'url': options.dataSource.uri});
    if (id != null) _events[id] = StreamController<VideoEvent>();
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    await _call<void>('dispose', playerId);
    await _events.remove(playerId)?.close();
  }

  @override
  Future<void> play(int playerId) => _call('play', playerId);

  @override
  Future<void> pause(int playerId) => _call('pause', playerId);

  @override
  Future<void> seekTo(int playerId, Duration position) => _call('seek', playerId, position.inMilliseconds);

  @override
  Future<void> setVolume(int playerId, double volume) => _call('volume', playerId, volume);

  @override
  Future<Duration> getPosition(int playerId) async =>
      Duration(milliseconds: await _call<int>('position', playerId) ?? 0);

  /// The app does not use it, but video_player sets it anyway.
  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  /// The same.
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => Texture(textureId: options.playerId);
}
