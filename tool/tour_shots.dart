// The screenshots of lib/widgets/tour.dart: run by tool/tour-shots.sh.
// ignore_for_file: invalid_use_of_visible_for_testing_member, it is a test that is not in test/
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/feed_page.dart';
import 'package:nerdz/ui/shell.dart';
import 'package:nerdz/widgets/post_card.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Home and one column.
const _size = Size(1152, 648);
const _scale = 1.25;

const _names = ['you', 'ada', 'linus', 'grace', 'dennis', 'margaret'];

Map<String, dynamic> _info(int id) => {
  'id': id,
  'name': _names[id],
  'username': _names[id],
  'website': '',
  'image': '',
  'closed': false,
  'type': 'user',
};

String _ago(int minutes) => DateTime.now().subtract(Duration(minutes: minutes, seconds: 5)).toUtc().toIso8601String();

const List<({int from, String text, int votes})> _posts = [
  (from: 1, text: 'Does anybody still write programs on paper? Asking for a friend.', votes: 4),
  (from: 2, text: 'It compiles. I am not touching it ever again.', votes: 12),
  (from: 3, text: 'Found an actual bug in the computer. It had wings.', votes: 27),
  (from: 4, text: 'Hello, world', votes: 7),
];

const List<({int from, String text})> _comments = [
  (from: 3, text: 'Only on punched cards.'),
  (from: 4, text: 'Paper has great battery life.'),
  (from: 5, text: 'Mine is as tall as I am.'),
  (from: 1, text: 'I knew I was not alone.'),
];

Post _post(int i) => Post.fromJson({
  'hpid': i + 1,
  'pid': i + 1,
  'message': _posts[i].text,
  'time': _ago(12 + i * 25),
  'from': _info(_posts[i].from),
  'to': _info(_posts[i].from),
  'type': 'user',
  'canComment': true,
  'canBookmark': true,
  'canLurk': true,
  'comments': _comments.length,
  'rate': _posts[i].votes,
});

class _Api extends NerdzApi {
  @override
  Future<UserProfile> me() async => UserProfile.fromJson({'info': _info(0), 'personal': <String, Object>{}});

  @override
  Future<Settings> settings() async => Settings.fromJson({
    'boardLang': 'en',
    'languages': ['en', 'it'],
  });

  @override
  Future<List<Post>> home({Post? older, bool following = false, String? lang, int n = 20}) async =>
      older == null ? [for (var i = 0; i < _posts.length; i++) _post(i)] : [];

  @override
  Future<Post> postOf(BoardType type, int boardId, int pid) async => _post(pid - 1);

  @override
  Future<List<Info>> mutedUsers(Post p) async => [];

  @override
  Future<List<Comment>> comments(Post p, {int? older, int n = 20}) async => [
    if (older == null)
      for (final (i, c) in _comments.indexed)
        Comment.fromJson({
          'hcid': p.pid * 100 + i,
          'hpid': p.hpid,
          'message': c.text,
          'time': _ago(9 - i * 2),
          'from': _info(c.from),
          'to': _info(p.from.id),
        }),
  ];

  @override
  Future<Counts> counts() async => const Counts(0, 1);

  @override
  Future<Counts> markRead({Post? post}) => counts();

  @override
  Future<List<Conversation>> conversations() async => [
    for (final (i, text) in ['See you at the meetup!', 'It works on my machine', 'Thanks!'].indexed)
      Conversation.fromJson({
        'from': _info(i + 3),
        'to': _info(0),
        'lastMessage': text,
        'time': _ago(4 + i * 90),
        'toRead': i == 1,
      }),
  ];

  @override
  Future<List<Pm>> conversation(int other, {int? older, int n = 30}) async => [
    if (older == null)
      for (final (i, text) in [
        'Are you coming on Friday?',
        'Of course. Who brings the pizza?',
        'I do, if you bring the cables',
        'Deal',
        'See you at the meetup!',
      ].indexed)
        Pm.fromJson({
          'pmid': i + 1,
          'from': _info(i.isEven ? other : 0),
          'to': _info(i.isEven ? 0 : other),
          'message': text,
          'time': _ago(20 - i * 4),
        }),
  ];
}

class _Center extends NotificationCenter {
  new(super.api);

  @override
  Stream<LiveEvent> get events => const Stream.empty();

  @override
  Future<void> start({required bool enabled}) => refresh();
}

typedef _Marks = ({List<Rect> rects, Offset? pointer, (Offset, Offset)? drag});

/// What is not in the rectangles gets darker; the mouse, and where it dragged, are drawn.
class _MarksPainter extends CustomPainter {
  const new(this.marks);
  final _Marks marks;

  static const _color = Color(0xff6ea2ff);

  @override
  void paint(Canvas canvas, Size size) {
    if (marks.rects.isEmpty) return;
    var shade = Path()..addRect(Offset.zero & size);
    final holes = [for (final r in marks.rects) RRect.fromRectAndRadius(r, const Radius.circular(12))];
    for (final h in holes) {
      shade = Path.combine(PathOperation.difference, shade, Path()..addRRect(h));
    }
    canvas.drawPath(shade, Paint()..color = const Color(0x73000000));
    for (final h in holes) {
      canvas.drawRRect(
        h,
        Paint()
          ..color = _color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    }
    if (marks.drag case (final from, final to)) {
      // curved, and with its point along the end of the curve
      final bend = Offset.lerp(from, to, .5)! + const Offset(0, 70);
      final along = (to - bend) / (to - bend).distance * 22;
      final across = Offset(-along.dy, along.dx) * .6;
      canvas
        ..drawPath(
          Path()
            ..moveTo(from.dx, from.dy)
            ..quadraticBezierTo(bend.dx, bend.dy, to.dx, to.dy),
          Paint()
            ..color = _color
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 6,
        )
        ..drawPath(
          Path()..addPolygon([to + along * .6, to - along * .4 + across, to - along * .4 - across], true),
          Paint()..color = _color,
        );
    }
    final at = marks.pointer;
    if (at == null) return;
    final arrow = Path()
      ..addPolygon([
        for (final (x, y) in [(0, 0), (0, 17), (4, 13.5), (6.7, 19.5), (9.3, 18.3), (6.7, 12.5), (12, 12)])
          at + Offset(x.toDouble(), y.toDouble()) * 2,
      ], true);
    canvas
      ..drawPath(arrow, Paint()..color = Colors.white)
      ..drawPath(
        arrow,
        Paint()
          ..color = Colors.black
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.5,
      );
  }

  @override
  bool shouldRepaint(_MarksPainter old) => marks != old.marks;
}

Future<void> _loadFonts() async {
  final sdk = File(Platform.resolvedExecutable).parent.path.split('/bin/cache/').first;
  final dir = '$sdk/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(File('$dir/$f').readAsBytes().then(ByteData.sublistView));
    }
    return loader.load();
  }

  await load('Roboto', [
    for (final w in ['Regular', 'Italic', 'Medium', 'MediumItalic', 'Bold', 'BoldItalic', 'Black']) 'Roboto-$w.ttf',
  ]);
  await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

void main() {
  final out = Platform.environment['TOUR_SHOTS'];
  final picture = GlobalKey();
  final marks = ValueNotifier<_Marks>((rects: [], pointer: null, drag: null));

  setUpAll(_loadFonts);

  Future<void> start(WidgetTester tester, Size size) async {
    debugDisableShadows = false;
    rootRoutes.routes.clear();
    marks.value = (rects: [], pointer: null, drag: null);
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(tester.view.reset);
    final api = _Api();
    final app = AppState(api)
      ..me = await api.me()
      ..status = SessionStatus.loggedIn;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<NerdzApi>.value(value: api),
          ChangeNotifierProvider<AppState>.value(value: app),
          ChangeNotifierProvider<NotificationCenter>(create: (_) => _Center(api)),
        ],
        child: MaterialApp(
          navigatorKey: navigatorKey,
          navigatorObservers: [rootRoutes],
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.dark),
          builder: (_, child) => RepaintBoundary(
            key: picture,
            child: ValueListenableBuilder(
              valueListenable: marks,
              builder: (_, m, child) => CustomPaint(foregroundPainter: _MarksPainter(m), child: child),
              child: child,
            ),
          ),
          home: const Shell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Saves the right side of the window, as wide as the others.
  Future<void> shoot(
    WidgetTester tester,
    String name,
    List<Rect> rects, {
    Offset? pointer,
    (Offset, Offset)? drag,
  }) async {
    marks.value = (rects: rects, pointer: pointer, drag: drag);
    await tester.pump();
    await tester.runAsync(() async {
      final box = picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final whole = await box.toImage(pixelRatio: _scale);
      final to = Offset.zero & _size * _scale;
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawImageRect(whole, to.shift(Offset(whole.width - to.width, 0)), to, Paint());
      final part = await recorder.endRecording().toImage(to.width.round(), to.height.round());
      final png = await part.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(Uint8List.sublistView(png!));
    });
    debugDisableShadows = true;
  }

  void shot(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, body, skip: out == null);

  Finder card(int i) =>
      find.ancestor(of: find.textContaining(_posts[i].text, findRichText: true), matching: find.byType(PostCard));
  Future<void> openPost(WidgetTester tester, int i) async {
    await tester.tap(find.descendant(of: card(i).first, matching: find.textContaining(_posts[i].text)).first);
    await tester.pumpAndSettle();
    // the flash of the new column
    await tester.pump(const Duration(seconds: 1));
  }

  /// The column with the title [title].
  Rect header(WidgetTester tester, String title) {
    final bar = tester.getRect(find.ancestor(of: find.text(title), matching: find.byType(AppBar)).first);
    return bar.deflate(4);
  }

  Rect icon(WidgetTester tester, String tooltip) =>
      Rect.fromCircle(center: tester.getCenter(find.byTooltip(tooltip).first), radius: 26);

  shot('home', (tester) async {
    await start(tester, _size);
    final home = tester.getRect(find.byType(FeedPage));
    final first = tester.getRect(card(0).first);
    await shoot(tester, 'home', [
      icon(tester, 'Home'),
      Rect.fromLTRB(home.left + 4, home.top + 4, home.right - 4, first.top - 6),
    ]);
  });

  shot('open', (tester) async {
    await start(tester, _size);
    final from = tester.getRect(card(0).first);
    await openPost(tester, 0);
    final column = header(tester, 'ada.1');
    final source = tester.getRect(card(0).first);
    await shoot(tester, 'open', [
      source,
      Rect.fromLTRB(column.left, column.top, column.right, _size.height - 4),
    ], pointer: source.topLeft + Offset(from.width * .4, source.height * .45));
  });

  shot('keep', (tester) async {
    await start(tester, _size);
    await openPost(tester, 0);
    final column = header(tester, 'ada.1');
    await shoot(tester, 'keep', [column], pointer: column.topLeft + const Offset(75, 26));
  });

  shot('drag', (tester) async {
    await start(tester, _size);
    final source = tester.getRect(card(1).first);
    final drag = await tester.startGesture(source.topLeft + const Offset(300, 24), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(40, 0));
    await tester.pumpAndSettle();
    const to = Offset(812, 120);
    await drag.moveTo(to);
    await tester.pumpAndSettle();
    final home = tester.getRect(find.byType(FeedPage));
    await shoot(
      tester,
      'drag',
      [tester.getRect(card(1).first), Rect.fromLTRB(home.right + 5, 5, _size.width - 5, _size.height - 5)],
      pointer: to,
      drag: (source.topLeft + const Offset(300, 50), const Offset(790, 150)),
    );
    await drag.up();
    await tester.pumpAndSettle();
  });

  shot('move', (tester) async {
    await start(tester, const Size(1550, 648));
    for (final (i, title) in [(0, 'ada.1'), (2, 'grace.3')]) {
      await openPost(tester, i);
      await tester.tap(find.text(title));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
    final column = header(tester, 'grace.3');
    final drag = await tester.startGesture(column.topLeft + const Offset(150, 24), kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(-40, 0));
    await tester.pumpAndSettle();
    await drag.moveBy(const Offset(-300, 0));
    await tester.pumpAndSettle();
    final moved = header(tester, 'grace.3');
    const crop = 1550 - 1152;
    final both = moved.expandToInclude(header(tester, 'ada.1'));
    await shoot(
      tester,
      'move',
      [both],
      pointer: Offset(column.left - 190, column.top + 24),
      drag: (Offset(column.left + 150, both.bottom + 24), Offset(moved.left + 190, both.bottom + 40)),
    );
    expect(moved.left, greaterThan(crop));
    expect(moved.left, lessThan(column.left));
    await drag.up();
    await tester.pumpAndSettle();
  });

  shot('messages', (tester) async {
    await start(tester, _size);
    await tester.tap(find.byTooltip('Messages'));
    await tester.pumpAndSettle();
    final chat = find.text('See you at the meetup!');
    final row = tester.getRect(chat);
    await tester.tap(chat);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    final pane = tester.getRect(find.ancestor(of: find.text('Messages'), matching: find.byType(AppBar)).first);
    final column = header(tester, 'grace');
    await shoot(tester, 'messages', [
      icon(tester, 'Messages'),
      Rect.fromLTRB(pane.left + 4, pane.top + 4, pane.right - 4, row.bottom + 190),
      Rect.fromLTRB(column.left, column.top, column.right, _size.height - 4),
    ], pointer: row.centerLeft + const Offset(120, 4));
  });
}
