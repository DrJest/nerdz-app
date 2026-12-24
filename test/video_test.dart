import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/config.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/video_page.dart';
import 'package:nerdz/widgets/message_view.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// A player without a platform: it records what the page asks.
class _FakePlayer extends VideoPlayerPlatform {
  final calls = <String>[];
  bool fails = false;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    calls.add('create ${options.dataSource.uri}');
    return 1;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => fails
      ? Stream.error(PlatformException(code: 'VideoError', message: 'no codec'))
      : Stream.value(
          VideoEvent(
            eventType: VideoEventType.initialized,
            duration: const Duration(seconds: 8),
            size: const Size(1080, 1920),
          ),
        );

  @override
  Future<void> play(int playerId) async => calls.add('play');

  @override
  Future<void> pause(int playerId) async => calls.add('pause');

  @override
  Future<void> dispose(int playerId) async => calls.add('dispose');

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox.expand();
}

void main() {
  const url = '${Config.mediaUrl}/h5VNsYU.webm';
  late _FakePlayer player;

  setUp(() => VideoPlayerPlatform.instance = player = _FakePlayer());

  Future<void> pumpVideo(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: const Scaffold(body: MessageView('[video]$url[/video]')),
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('a video of the media host plays in the app', (tester) async {
    await pumpVideo(tester);
    await tester.tap(find.byType(MediaVideo));
    await settle(tester);
    expect(find.byType(VideoPage), findsOneWidget);
    expect(player.calls, containsAllInOrder(['create $url', 'play']));

    await tester.tap(find.byTooltip('Pause'));
    await settle(tester);
    expect(player.calls.last, 'pause');
    expect(find.byTooltip('Play'), findsOneWidget);

    // back: the player is released
    await tester.pageBack();
    await settle(tester);
    expect(find.byType(VideoPage), findsNothing);
    // the end of the events of the player is awaited outside the fake clock
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    expect(player.calls.last, 'dispose');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('a video file of another host plays in the app, from its preview and from a link', (tester) async {
    const file = 'https://files.example.com/pcb4l9.mp4';
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Scaffold(body: MessageView('[video]$file[/video]')),
      ),
    );
    expect(find.text('pcb4l9.mp4 · files.example.com'), findsOneWidget);
    await tester.tap(find.byType(VideoFile));
    await settle(tester);
    expect(find.byType(VideoPage), findsOneWidget);
    expect(player.calls, containsAllInOrder(['create $file', 'play']));
    await tester.pageBack();
    await settle(tester);

    player.calls.clear();
    unawaited(openUrl(tester.element(find.byType(VideoFile)), file));
    await settle(tester);
    expect(find.byType(VideoPage), findsOneWidget);
    expect(player.calls, contains('create $file'));
    await tester.pageBack();
    await settle(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('a video that cannot be played can be retried', (tester) async {
    player.fails = true;
    await pumpVideo(tester);
    unawaited(openUrl(tester.element(find.byType(MediaVideo)), url));
    await settle(tester);
    expect(find.text('Cannot play this video'), findsOneWidget);
    expect(find.text('Open in the browser'), findsOneWidget);

    player.fails = false;
    await tester.tap(find.text('Retry'));
    await settle(tester);
    expect(find.text('Cannot play this video'), findsNothing);
    expect(find.byTooltip('Pause'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
