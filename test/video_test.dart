import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/config.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/video_page.dart';
import 'package:nerdz/widgets/codecs_bar.dart';
import 'package:nerdz/widgets/message_view.dart';
import 'package:nerdz/widgets/notice_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// A player without a platform: it records what the page asks.
class _FakePlayer extends VideoPlayerPlatform {
  final calls = <String>[];
  final playing = <int>{};
  int _players = 0;
  bool fails = false;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    calls.add('create ${options.dataSource.uri}');
    return ++_players;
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
  Future<void> play(int playerId) async {
    calls.add('play');
    playing.add(playerId);
  }

  @override
  Future<void> pause(int playerId) async {
    calls.add('pause');
    playing.remove(playerId);
  }

  @override
  Future<void> dispose(int playerId) async {
    calls.add('dispose');
    playing.remove(playerId);
  }

  @override
  Future<void> seekTo(int playerId, Duration position) async => calls.add('seek ${position.inSeconds}');

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async => calls.add('volume $volume');

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox.expand();
}

class _FakeBrowser extends UrlLauncherPlatform {
  final opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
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

  // whether GStreamer decodes the usual files
  void codecs(WidgetTester tester, {required bool installed}) {
    const channel = MethodChannel('eu.nerdz.app/video');
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (c) async => c.method == 'playsFiles' ? installed : null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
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

  testWidgets('in the narrow layout too, a bar says why a video opens in the browser', (tester) async {
    SharedPreferences.setMockInitialValues({});
    codecs(tester, installed: false);
    final browser = _FakeBrowser();
    final before = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = browser;
    addTearDown(() => UrlLauncherPlatform.instance = before);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        builder: (_, child) => CodecsBar(child: child!),
        home: Scaffold(
          body: ListView(children: const [MessageView('[video]https://files.example.com/pcb4l9.mp4[/video]')]),
        ),
      ),
    );
    await tester.tap(find.byType(VideoFile));
    await settle(tester);
    expect(browser.opened, hasLength(1));
    // whole, at the bottom of the window, below the page
    final bar = tester.getRect(find.byType(NoticeBar));
    expect(bar.bottom, 640);
    expect(bar.width, 360);
    expect(tester.getRect(find.byType(Scaffold)).bottom, bar.top);
    expect(tester.renderObject<RenderParagraph>(find.textContaining('libav')).didExceedMaxLines, isFalse);
    expect(tester.getRect(find.text('Dismiss')).right, lessThan(360));
    await tester.tap(find.text('Dismiss'));
    await settle(tester);
    expect(find.byType(NoticeBar), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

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

  group('in the wide layout', () {
    const other = '${Config.mediaUrl}/abcdefg.webm';
    const platforms = TargetPlatformVariant({TargetPlatform.linux, TargetPlatform.android});

    Future<void> pumpWide(WidgetTester tester, List<Widget> children) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          builder: (_, child) => CodecsBar(child: child!),
          home: Scaffold(body: ListView(children: children)),
        ),
      );
    }

    // the player holds a timer while it plays
    Future<void> end(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(player.playing, isEmpty);
    }

    testWidgets('a video plays in its place, and goes on in a window', (tester) async {
      await pumpWide(tester, const [MessageView('[video]$url[/video]')]);
      await tester.tap(find.byType(MediaVideo));
      await settle(tester);
      expect(find.byType(VideoPage), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(player.playing, {1});
      expect(tester.getSize(find.byType(VideoPlayer)).height, 420);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.byType(VideoPlayer)));
      await settle(tester);
      final bar = tester.getRect(find.byType(VideoProgressIndicator));
      await tester.dragFrom(Offset(bar.left + 5, bar.center.dy), Offset(bar.width / 2, 0));
      await settle(tester);
      expect(player.calls, contains('seek 4'));
      await tester.tap(find.byTooltip('Mute'));
      await settle(tester);
      expect(player.calls.last, 'volume 0.0');

      await tester.tap(find.byTooltip('Open in a window'));
      await settle(tester);
      final window = find.byType(Dialog);
      expect(find.descendant(of: window, matching: find.byType(VideoPlayer)), findsOneWidget);
      // the same player goes on there, and the post shows the poster again
      expect(find.byType(VideoPlayer), findsOneWidget);
      expect(player.calls.where((c) => c.startsWith('create')), hasLength(1));
      expect(player.playing, {1});
      await tester.tap(find.descendant(of: window, matching: find.byTooltip('Close')));
      await settle(tester);
      expect(window, findsNothing);
      expect(find.byType(VideoPlayer), findsNothing);
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(player.playing, isEmpty);
      // from the post again
      await tester.tap(find.byType(MediaVideo));
      await settle(tester);
      expect(find.byType(VideoPlayer), findsOneWidget);
      expect(player.playing, {2});
      await mouse.removePointer();
      await end(tester);
    }, variant: platforms);

    testWidgets('a video file of another host plays in its place too, and from a link in a window', (tester) async {
      codecs(tester, installed: true);
      const file = 'https://files.example.com/pcb4l9.mp4';
      await pumpWide(tester, const [MessageView('[video]$file[/video]\n\n[video]$url[/video]')]);
      // twice: one player
      await tester.tap(find.byType(VideoFile));
      await tester.tap(find.byType(VideoFile));
      await settle(tester);
      expect(find.byType(Dialog), findsNothing);
      expect(find.descendant(of: find.byType(VideoFile), matching: find.byType(VideoPlayer)), findsOneWidget);
      expect(player.calls.where((c) => c.startsWith('create')), ['create $file']);
      expect(player.playing, {1});

      // one at a time, with the ones of the media host
      await tester.tap(find.byType(MediaVideo));
      await settle(tester);
      expect(player.playing, {2});

      unawaited(openUrl(tester.element(find.byType(VideoFile)), file));
      await settle(tester);
      expect(find.byType(Dialog), findsOneWidget);
      expect(player.playing, {3});
      await end(tester);
    }, variant: platforms);

    testWidgets('without its decoders it opens in the browser, and a bar says why until dismissed', (tester) async {
      SharedPreferences.setMockInitialValues({});
      codecs(tester, installed: false);
      final browser = _FakeBrowser();
      final before = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = browser;
      addTearDown(() => UrlLauncherPlatform.instance = before);
      const file = 'https://files.example.com/pcb4l9.mp4';
      await pumpWide(tester, const [MessageView('[video]$file[/video]\n\n[video]$url[/video]')]);
      final bar = find.byType(NoticeBar);
      expect(bar, findsNothing);

      await tester.tap(find.byType(VideoFile));
      await settle(tester);
      expect(browser.opened, [file]);
      expect(player.calls, isEmpty);
      expect(bar, findsOneWidget);

      await tester.tap(find.text('Dismiss'));
      await settle(tester);
      expect(bar, findsNothing);
      await tester.tap(find.byType(VideoFile));
      await settle(tester);
      expect(browser.opened, [file, file]);
      expect(bar, findsNothing);

      // the ones of the media host play all the same
      await tester.tap(find.byType(MediaVideo));
      await settle(tester);
      expect(player.playing, {1});
      await end(tester);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('only one plays, and only in sight', (tester) async {
      await pumpWide(tester, const [
        MessageView('[video]$url[/video]'),
        MessageView('[video]$other[/video]'),
        SizedBox(height: 3000),
      ]);
      await tester.tap(find.byType(MediaVideo).first);
      await settle(tester);
      await tester.tap(find.byType(MediaVideo).last);
      await settle(tester);
      expect(player.playing, {2});
      final list = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
      final bottom = tester.getBottomLeft(find.byType(VideoPlayer).last).dy;
      list.jumpTo(bottom - 20);
      await settle(tester);
      expect(player.playing, {2});
      list.jumpTo(bottom + 1);
      await settle(tester);
      expect(player.playing, isEmpty);
      await end(tester);
    }, variant: platforms);

    testWidgets('a cut post shows the whole video when it plays', (tester) async {
      await pumpWide(tester, const [MessageView('[video]$url[/video]\n\nafter', collapsedHeight: 120)]);
      await settle(tester);
      expect(find.text('Show more'), findsOneWidget);
      await tester.tapAt(tester.getTopLeft(find.byType(MediaVideo)) + const Offset(40, 40));
      await settle(tester);
      expect(find.text('Show more'), findsNothing);
      expect(player.playing, {1});
      expect(player.calls.where((c) => c.startsWith('create')), hasLength(1));
      await end(tester);
    }, variant: platforms);

    testWidgets('a video that cannot be played can be retried', (tester) async {
      player.fails = true;
      await pumpWide(tester, const [MessageView('[video]$url[/video]')]);
      await tester.tap(find.byType(MediaVideo));
      await settle(tester);
      expect(find.text('Cannot play this video'), findsOneWidget);
      expect(find.text('Open in the browser'), findsOneWidget);
      player.fails = false;
      await tester.tap(find.text('Retry'));
      await settle(tester);
      expect(player.playing, hasLength(1));
      await end(tester);
    }, variant: platforms);
  });
}
