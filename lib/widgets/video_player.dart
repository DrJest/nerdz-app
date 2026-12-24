import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/widgets/media_upload.dart';
import 'package:nerdz/widgets/media_window.dart';
import 'package:video_player/video_player.dart';

/// A video being played, by the post it is in or by its window: the post hands it over to the
/// window. Only one plays at a time.
class _Playback {
  new(this.url) : video = VideoPlayerController.networkUrl(Uri.parse(url)) {
    video.addListener(_onChange);
    unawaited(_start());
  }

  static _Playback? _playing;

  final String url;
  final VideoPlayerController video;
  bool _ended = false;

  Future<void> _start() async {
    try {
      await video.initialize();
      // it can be closed while it loads
      if (!_ended) await video.play();
    } on Object catch (_) {
      // the controller holds the error, and the player shows it
    }
  }

  void _onChange() {
    if (!video.value.isPlaying || _playing == this) return;
    unawaited(_playing?.video.pause());
    _playing = this;
  }

  void end() {
    _ended = true;
    if (_playing == this) _playing = null;
    unawaited(video.dispose());
  }

  /// Pauses or resumes; from the start, when it is over ([VideoPlayerController.play] rewinds).
  void toggle() => unawaited(video.value.isPlaying ? video.pause() : video.play());
}

/// Tells that a video of the message starts: a message that is cut shows all of it.
class VideoStarted extends Notification {
  const new();
}

/// A video that plays where it is, in the wide layout. [poster] stands for it until it starts.
class InlineVideo extends StatefulWidget {
  const new({super.key, required this.url, required this.poster});
  final String url;
  final Widget poster;

  @override
  State<InlineVideo> createState() => _InlineVideoState();
}

class _InlineVideoState extends State<InlineVideo> {
  _Playback? _playback;
  ScrollPosition? _list;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final list = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    if (list != _list) {
      _list?.removeListener(_onScroll);
      _list = list?..addListener(_onScroll);
    }
    // its column went out of sight
    if (!TickerMode.valuesOf(context).enabled) WidgetsBinding.instance.addPostFrameCallback((_) => _pause());
  }

  @override
  void didUpdateWidget(InlineVideo old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _stop();
  }

  @override
  void dispose() {
    _list?.removeListener(_onScroll);
    _stop();
    super.dispose();
  }

  void _stop() {
    _playback?.end();
    _playback = null;
  }

  void _pause() {
    if (_playback?.video case final video? when video.value.isPlaying) unawaited(video.pause());
  }

  void _onScroll() {
    // once the list has moved
    if (_playback != null) WidgetsBinding.instance.addPostFrameCallback((_) => _pauseOutOfSight());
  }

  /// No sound from a video that is not in sight.
  void _pauseOutOfSight() {
    if (!mounted) return;
    final box = context.findRenderObject()! as RenderBox;
    final list = RenderAbstractViewport.maybeOf(box);
    if (list is! RenderBox) return;
    final at = box.localToGlobal(Offset.zero, ancestor: list) & box.size;
    if (!at.overlaps(Offset.zero & (list! as RenderBox).size)) _pause();
  }

  /// In the browser, if the app cannot play it.
  Future<void> _open() async {
    final url = widget.url;
    final plays = await playsVideo(url);
    // tapped twice, or another video by now
    if (!mounted || _playback != null || widget.url != url) return;
    plays ? _start() : await openUrl(context, url);
  }

  void _start() {
    const VideoStarted().dispatch(context);
    setState(() => _playback = _Playback(widget.url));
  }

  void _retry() {
    _stop();
    _start();
  }

  /// The video goes on in the window, and here its poster comes back.
  void _openWindow() {
    unawaited(_showWindow(context, _playback!));
    setState(() => _playback = null);
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 420),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: switch (_playback) {
          null => GestureDetector(onTap: _open, child: widget.poster),
          final playback => _Player(
            key: ObjectKey(playback),
            playback: playback,
            loading: widget.poster,
            onRetry: _retry,
            onExpand: _openWindow,
          ),
        },
      ),
    ),
  );
}

/// Plays the video at [url] in a window, as the images open in the wide layout.
Future<void> showVideoWindow(BuildContext context, String url) => _showWindow(context, _Playback(url));

/// The window ends [playback] when it closes.
Future<void> _showWindow(BuildContext context, _Playback playback) =>
    showMediaWindow(context, playback.url, _WindowVideo(playback), onBrowser: () => unawaited(playback.video.pause()));

class _WindowVideo extends StatefulWidget {
  const new(this.playback);
  final _Playback playback;

  @override
  State<_WindowVideo> createState() => _WindowVideoState();
}

class _WindowVideoState extends State<_WindowVideo> {
  late _Playback _playback = widget.playback;

  @override
  void dispose() {
    _playback.end();
    super.dispose();
  }

  void _retry() {
    final failed = _playback;
    setState(() => _playback = _Playback(failed.url));
    failed.end();
  }

  @override
  Widget build(BuildContext context) => Center(
    widthFactor: 1,
    heightFactor: 1,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: _Player(
        key: ObjectKey(_playback),
        playback: _playback,
        loading: const SizedBox(width: 480, height: 270, child: ColoredBox(color: Colors.black)),
        onRetry: _retry,
      ),
    ),
  );
}

/// The video with its controls over it: there when it is paused, when the mouse is on it, and
/// for a while after a tap.
class _Player extends StatefulWidget {
  const new({super.key, required this.playback, required this.loading, required this.onRetry, this.onExpand});
  final _Playback playback;
  final Widget loading;
  final VoidCallback onRetry;

  /// Null in the window.
  final VoidCallback? onExpand;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  bool _hovered = false;
  Timer? _tapped;

  @override
  void dispose() {
    _tapped?.cancel();
    super.dispose();
  }

  void _onTap(TapUpDetails d) {
    final shown = _hovered || _tapped != null || !widget.playback.video.value.isPlaying;
    // a finger has to see the controls first
    if (d.kind == PointerDeviceKind.mouse || shown) widget.playback.toggle();
    if (d.kind != PointerDeviceKind.mouse) _keepControls();
  }

  void _keepControls() {
    _tapped?.cancel();
    setState(() => _tapped = Timer(const Duration(seconds: 3), () => setState(() => _tapped = null)));
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.playback.video,
    builder: (context, value, _) {
      if (value.hasError) return _Failed(url: widget.playback.url, onRetry: widget.onRetry);
      if (!value.isInitialized) {
        return Stack(
          alignment: Alignment.center,
          children: [
            IgnorePointer(child: widget.loading),
            const CircularProgressIndicator(color: Colors.white),
          ],
        );
      }
      final controls = _hovered || _tapped != null || !value.isPlaying;
      return MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AspectRatio(
          aspectRatio: value.aspectRatio,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: _onTap,
                child: VideoPlayer(widget.playback.video),
              ),
              if (value.isBuffering && value.isPlaying)
                const IgnorePointer(
                  child: Center(child: CircularProgressIndicator(color: Colors.white)),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  ignoring: !controls,
                  child: AnimatedOpacity(
                    opacity: controls ? 1 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: _Controls(playback: widget.playback, value: value, onExpand: widget.onExpand),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _Controls extends StatelessWidget {
  const new({required this.playback, required this.value, required this.onExpand});
  final _Playback playback;
  final VideoPlayerValue value;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    final muted = value.volume == 0;
    String time(Duration d) => videoDuration(d.inMilliseconds / 1000);
    Widget button(String tooltip, IconData icon, VoidCallback onPressed) => IconButton(
      tooltip: tooltip,
      color: Colors.white,
      iconSize: 20,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon),
      onPressed: onPressed,
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black87],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            VideoProgressIndicator(
              playback.video,
              allowScrubbing: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
              colors: const VideoProgressColors(
                playedColor: Colors.white,
                bufferedColor: Colors.transparent,
                backgroundColor: Colors.white30,
              ),
            ),
            Row(
              children: [
                button(
                  value.isPlaying ? 'Pause' : 'Play',
                  value.isPlaying ? Icons.pause : Icons.play_arrow,
                  playback.toggle,
                ),
                // smaller in the narrow videos
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${time(value.position)} / ${time(value.duration)}',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
                button(
                  muted ? 'Unmute' : 'Mute',
                  muted ? Icons.volume_off : Icons.volume_up,
                  () => unawaited(playback.video.setVolume(muted ? 1 : 0)),
                ),
                if (onExpand case final expand?) button('Open in a window', Icons.open_in_full, expand),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const new({required this.url, required this.onRetry});
  final String url;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 480,
    height: 270,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text('Cannot play this video'),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(onPressed: onRetry, child: const Text('Retry')),
            TextButton(
              onPressed: () => openUrl(context, url, inBrowser: true),
              child: const Text('Open in the browser'),
            ),
          ],
        ),
      ],
    ),
  );
}
