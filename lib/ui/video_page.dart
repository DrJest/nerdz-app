import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/widgets/media_upload.dart';
import 'package:video_player/video_player.dart';

/// Plays a video file, of the media host or of another one, full screen: a tap pauses and resumes it. If it cannot be
/// played, it can still be opened in the browser.
class VideoPage extends StatefulWidget {
  const new({super.key, required this.url});

  final String url;

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  late VideoPlayerController _video;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _video = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    unawaited(_play(_video));
  }

  Future<void> _play(VideoPlayerController video) async {
    try {
      await video.initialize();
      // the page can be closed while the video loads
      if (mounted) await video.play();
    } on Object catch (_) {
      // the controller holds the error, and the page shows it
    }
  }

  void _retry() {
    final failed = _video;
    setState(_start);
    unawaited(failed.dispose());
  }

  @override
  void dispose() {
    unawaited(_video.dispose());
    super.dispose();
  }

  /// Pauses or resumes; from the start, when it is over ([VideoPlayerController.play] rewinds).
  void _toggle() => unawaited(_video.value.isPlaying ? _video.pause() : _video.play());

  void _openInBrowser() {
    unawaited(_video.pause());
    unawaited(openUrl(context, widget.url, inBrowser: true));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Open in the browser',
            icon: const Icon(Icons.open_in_browser),
            onPressed: _openInBrowser,
          ),
        ],
      ),
      body: SafeArea(
        child: ValueListenableBuilder(
          valueListenable: _video,
          builder: (context, value, _) {
            if (value.hasError) return _Failed(onRetry: _retry, onBrowser: _openInBrowser);
            if (!value.isInitialized) return const Center(child: CircularProgressIndicator(color: Colors.white));
            return Column(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggle,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Center(
                          child: AspectRatio(aspectRatio: value.aspectRatio, child: VideoPlayer(_video)),
                        ),
                        if (value.isBuffering && value.isPlaying)
                          const CircularProgressIndicator(color: Colors.white)
                        else if (!value.isPlaying)
                          const Icon(Icons.play_circle_fill, size: 64, color: Colors.white),
                      ],
                    ),
                  ),
                ),
                _Controls(video: _video, value: value, onToggle: _toggle),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Play or pause, the position (dragged to seek) and the sound.
class _Controls extends StatelessWidget {
  const new({required this.video, required this.value, required this.onToggle});

  final VideoPlayerController video;
  final VideoPlayerValue value;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final muted = value.volume == 0;
    String time(Duration d) => videoDuration(d.inMilliseconds / 1000);
    return Row(
      children: [
        IconButton(
          tooltip: value.isPlaying ? 'Pause' : 'Play',
          color: Colors.white,
          icon: Icon(value.isPlaying ? Icons.pause : Icons.play_arrow),
          onPressed: onToggle,
        ),
        Expanded(
          child: VideoProgressIndicator(
            video,
            allowScrubbing: true,
            padding: const EdgeInsets.symmetric(vertical: 20),
            colors: VideoProgressColors(playedColor: Theme.of(context).colorScheme.primary),
          ),
        ),
        const SizedBox(width: 10),
        Text('${time(value.position)} / ${time(value.duration)}', style: const TextStyle(color: Colors.white)),
        IconButton(
          tooltip: muted ? 'Unmute' : 'Mute',
          color: Colors.white,
          icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
          onPressed: () => unawaited(video.setVolume(muted ? 1 : 0)),
        ),
      ],
    );
  }
}

class _Failed extends StatelessWidget {
  const new({required this.onRetry, required this.onBrowser});

  final VoidCallback onRetry;
  final VoidCallback onBrowser;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.white70),
          const SizedBox(height: 12),
          const Text('Cannot play this video', style: TextStyle(color: Colors.white)),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Retry')),
          TextButton(onPressed: onBrowser, child: const Text('Open in the browser')),
        ],
      ),
    );
  }
}
