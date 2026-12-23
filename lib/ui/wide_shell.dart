import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/post_page.dart';
import 'package:nerdz/ui/settings_page.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/mouse_back.dart';
import 'package:nerdz/widgets/primary_selection.dart';
import 'package:nerdz/widgets/title_bar.dart';
import 'package:provider/provider.dart';

/// The pages that the narrow and the wide layout share. Their keys move them from one to the
/// other as they are.
typedef ShellPages = ({Widget feed, Widget search, Widget notifications, Widget messages, Widget me});

const _paneWidth = 340.0;

/// Below this the buttons of the editor go under its preview switch.
const _minHome = 725.0;
const _maxHome = 780.0;

/// The space on the left of the home when nothing is open around it.
const _homeInset = 24.0;
const _maxColumn = 600.0;
const _minColumn = 360.0;

/// The bar that scrolls the columns, for the mouse.
const _barThickness = 8.0;
const _barMargin = 2.0;

/// The same, for a touch screen.
const _thinBar = 4.0;

/// The logged in app on a large window: a bar on the left, the home, and the columns opened from
/// it. The settings cover them.
class WideShell extends StatefulWidget {
  const new({super.key, required this.pages, required this.onHome});
  final ShellPages pages;

  /// The home is tapped while it is on screen.
  final VoidCallback onHome;

  @override
  State<WideShell> createState() => _WideShellState();
}

class _WideShellState extends State<WideShell> {
  final GlobalKey<NavigatorState> _home = GlobalKey();
  final GlobalKey<NavigatorState> _settings = GlobalKey();
  final Map<DeckPane, GlobalKey<NavigatorState>> _panes = {
    for (final p in DeckPane.values) p: GlobalKey<NavigatorState>(),
  };

  /// The settings load when they are opened, then stay as they are left.
  bool _settingsOpened = false;

  /// Back, on Android: closes what was opened last over the home, and then leaves the app.
  Future<void> _back(Deck deck) async {
    Future<bool> pop(GlobalKey<NavigatorState>? key) async => await key?.currentState?.maybePop() ?? false;
    switch (deck.view) {
      case DeckView.settings:
        if (!await pop(_settings)) deck.show(DeckView.feed);
      case DeckView.feed:
        final pane = deck.pane;
        if (pane != null) {
          if (!await pop(_panes[pane])) deck.togglePane(null);
          return;
        }
        final column = deck.reusable;
        if (await pop(column?.navigator)) return;
        if (column != null && !column.hasDraft) return deck.close(column);
        if (!await pop(_home)) await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = context.watch<Deck>();
    _settingsOpened |= deck.view == DeckView.settings;
    return PopScope(
      // behind the narrow layout it has no say
      canPop: !isWide(context),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_back(deck));
      },
      child: Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              _Rail(deck: deck, onHome: widget.onHome),
              const VerticalDivider(width: 1),
              Expanded(
                child: LiveStack(
                  index: deck.view.index,
                  children: [
                    _feed(deck),
                    if (_settingsOpened)
                      _Nested(navigatorKey: _settings, child: const SettingsPage())
                    else
                      const SizedBox(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The pane is next to the home when there is room, and over it when there is not.
  Widget _feed(Deck deck) => LayoutBuilder(
    builder: (context, box) {
      final beside =
          deck.pane != null && box.maxWidth - _paneWidth >= _minHome + (deck.columns.isEmpty ? 0 : _minColumn);
      return Stack(
        children: [
          Positioned(
            key: const ValueKey('columns'),
            left: beside ? _paneWidth : 0,
            top: 0,
            right: 0,
            bottom: 0,
            child: _Columns(
              deck: deck,
              home: ColumnScope(
                deck: deck,
                child: _Nested(navigatorKey: _home, child: _Shared(widget.pages.feed)),
              ),
            ),
          ),
          Positioned(
            key: const ValueKey('pane'),
            left: 0,
            top: 0,
            bottom: 0,
            width: _paneWidth,
            child: Offstage(
              offstage: deck.pane == null,
              child: Material(
                elevation: beside ? 0 : 12,
                shape: Border(right: BorderSide(color: context.nc.border)),
                child: LiveStack(
                  index: deck.pane?.index,
                  children: [
                    for (final (pane, page) in [
                      (DeckPane.search, widget.pages.search),
                      (DeckPane.notifications, widget.pages.notifications),
                      (DeckPane.messages, widget.pages.messages),
                      (DeckPane.me, widget.pages.me),
                    ])
                      _MiddleClick(
                        onHeader: () => deck.togglePane(null),
                        child: ColumnScope(
                          deck: deck,
                          pane: pane,
                          child: _Nested(navigatorKey: _panes[pane]!, child: _Shared(page)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// A part of the layout with its own pages: what is opened from it stays in it.
class _Nested extends StatelessWidget {
  const new({required this.navigatorKey, required this.child});
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: MouseBack(
      navigator: navigatorKey,
      child: Navigator(
        key: navigatorKey,
        onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => child),
      ),
    ),
  );
}

/// Tells when the header of [child] (the bar on its top) is clicked with the middle button.
class _MiddleClick extends StatelessWidget {
  const new({required this.onHeader, required this.child});
  final VoidCallback onHeader;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTertiaryTapUp: (d) {
      // a text field of the header pastes instead
      if (d.localPosition.dy < kToolbarHeight && pasteTarget(d.globalPosition, View.of(context).viewId) == null) {
        onHeader();
      }
    },
    child: child,
  );
}

/// Tells when the header of [child] is dragged sideways, with the mouse or a finger.
class _HeaderDrag extends StatelessWidget {
  const new({required this.onStart, required this.onMove, required this.onEnd, required this.child});
  final VoidCallback onStart;
  final ValueChanged<Offset> onMove;
  final VoidCallback onEnd;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: {
      _HeaderDragRecognizer: GestureRecognizerFactoryWithHandlers<_HeaderDragRecognizer>(
        _HeaderDragRecognizer.new,
        (r) => r
          ..onStart = ((_) => onStart())
          ..onUpdate = ((d) => onMove(d.globalPosition))
          ..onEnd = ((_) => onEnd())
          ..onCancel = onEnd,
      ),
    },
    child: child,
  );
}

class _HeaderDragRecognizer extends HorizontalDragGestureRecognizer {
  @override
  bool isPointerAllowed(PointerEvent event) =>
      event.localPosition.dy < kToolbarHeight &&
      // there a drag selects
      textFieldAt(event.position, event.viewId) == null &&
      super.isPointerAllowed(event);
}

/// A page of [ShellPages], that leaves when the narrow layout takes it.
class _Shared extends StatelessWidget {
  const new(this.page);
  final Widget page;

  @override
  Widget build(BuildContext context) => isWide(context) ? page : const SizedBox();
}

class _Rail extends StatelessWidget {
  const new({required this.deck, required this.onHome});
  final Deck deck;
  final VoidCallback onHome;

  void _select(int i) {
    switch (i) {
      case 0 when deck.view != DeckView.feed:
        deck.show(DeckView.feed);
      case 0 when deck.pane != null:
        deck.togglePane(null);
      case 0:
        onHome();
      case 1:
        deck.togglePane(DeckPane.search);
      case 2:
        deck.togglePane(DeckPane.notifications);
      case 3:
        deck.togglePane(DeckPane.messages);
      case 4:
        deck.togglePane(DeckPane.me);
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = context.watch<NotificationCenter>().counts;
    final scheme = Theme.of(context).colorScheme;
    NavigationRailDestination item(String label, IconData icon, IconData selected, [int count = 0]) {
      Widget badge(IconData i) => Tooltip(
        message: label,
        child: Badge(isLabelVisible: count > 0, label: Text('$count'), child: Icon(i)),
      );
      return NavigationRailDestination(icon: badge(icon), selectedIcon: badge(selected), label: Text(label));
    }

    final settings = deck.view == DeckView.settings;
    return NavigationRail(
      backgroundColor: scheme.surface,
      minWidth: 64,
      selectedIndex: switch ((deck.view, deck.pane)) {
        (DeckView.settings, _) => null,
        (_, DeckPane.search) => 1,
        (_, DeckPane.notifications) => 2,
        (_, DeckPane.messages) => 3,
        (_, DeckPane.me) => 4,
        (_, null) => 0,
      },
      onDestinationSelected: _select,
      destinations: [
        item('Home', Icons.home_outlined, Icons.home),
        item('Search', Icons.search, Icons.search),
        item('Notifications', Icons.notifications_outlined, Icons.notifications, counts.notifications),
        item('Messages', Icons.mail_outline, Icons.mail, counts.pms),
        item('Me', Icons.person_outline, Icons.person),
      ],
      trailingAtBottom: true,
      trailing: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: IconButton(
          tooltip: 'Settings',
          isSelected: settings,
          icon: const Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings, color: scheme.primary),
          onPressed: () => deck.show(DeckView.settings),
        ),
      ),
    );
  }
}

/// The home, and the columns on its right.
class _Columns extends StatefulWidget {
  const new({required this.deck, required this.home});
  final Deck deck;
  final Widget home;

  @override
  State<_Columns> createState() => _ColumnsState();
}

class _ColumnsState extends State<_Columns> {
  final _scroll = ScrollController();
  final GlobalKey _area = GlobalKey();
  DeckColumn? _revealed;
  int _reveals = 0;
  int _startReveals = 0;
  bool _dragging = false;

  /// Where the dragged post would become a column: null when it is not over the columns.
  int? _hover;

  /// The last [_hover] of this drag: the space for the post waits there when it leaves.
  int? _space;

  /// Scrolls the columns while one, or a post, is dragged to their edge.
  EdgeDraggingAutoScroller? _edges;
  Offset _pointer = Offset.zero;

  @override
  void dispose() {
    _edges?.stopAutoScroll();
    _scroll.dispose();
    super.dispose();
  }

  /// Once it is laid out, scrolls to what was just opened: a column, or the space for the post
  /// being dragged. After a change of layout, to the first column. [missing] is how much wider
  /// the window should be to show the home and a column.
  void _reveal(double width, double missing) {
    final deck = widget.deck;
    final column = deck.revealed;
    final opened = column != null && (column != _revealed || column.reveals != _reveals);
    final dragged = deck.dragging && !_dragging;
    final start = deck.startReveals != _startReveals;
    _revealed = column;
    _reveals = column?.reveals ?? 0;
    _startReveals = deck.startReveals;
    _dragging = deck.dragging;
    if (!_dragging) _space = null;
    if (!opened && !dragged && !start) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final i = opened ? deck.columns.indexOf(column) : deck.columns.length;
      if (opened && i >= 0 && missing > 0) unawaited(growWindow(missing));
      if (i < 0 || !_scroll.hasClients) return;
      final pos = _scroll.position;
      final left = i * width;
      final to = start && !opened
          ? 0.0
          : pos.pixels.clamp(min(left, max(0, left + width - pos.viewportDimension)), left).toDouble();
      final target = min(to, pos.maxScrollExtent);
      if (target != pos.pixels) {
        _scroll.animateTo(target, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  void _startMove(DeckColumn column, double width, double room) {
    _edges = _edgeScroller(() => _move(_pointer, width, room));
    widget.deck.setMoving(column);
  }

  /// It scrolls a bit each time, and then calls [onScrolled]: what is below the pointer changed.
  EdgeDraggingAutoScroller _edgeScroller(VoidCallback onScrolled) => EdgeDraggingAutoScroller(
    Scrollable.of(_area.currentContext!, axis: Axis.horizontal),
    velocityScalar: 50,
    onScrollViewScrolled: onScrolled,
  );

  void _scrollAtEdge(double room) =>
      _edges?.startAutoScrollIfNecessary(Rect.fromCenter(center: _pointer, width: min(120, room / 2), height: 1));

  void _stopEdges() {
    _edges?.stopAutoScroll();
    _edges = null;
  }

  /// A post is dragged over the columns.
  void _hoverAt(Offset global, double width, double room) {
    if (!mounted) return;
    _pointer = global;
    final i = _indexAt(global, width);
    if (i != _hover) setState(() => _hover = _space = i);
    _edges ??= _edgeScroller(() {
      // not after it left
      if (_hover != null) _hoverAt(_pointer, width, room);
    });
    _scrollAtEdge(room);
  }

  void _endHover() {
    _stopEdges();
    setState(() => _hover = null);
  }

  void _move(Offset global, double width, double room) {
    if (!mounted) return;
    _pointer = global;
    widget.deck.moveTo(min(_indexAt(global, width), widget.deck.columns.length - 1));
    _scrollAtEdge(room);
  }

  void _endMove() {
    _stopEdges();
    widget.deck.setMoving(null);
  }

  int _indexAt(Offset global, double width) {
    final area = _area.currentContext!.findRenderObject()! as RenderBox;
    return (area.globalToLocal(global).dx / width).floor().clamp(0, widget.deck.columns.length);
  }

  @override
  Widget build(BuildContext context) {
    final deck = widget.deck;
    return LayoutBuilder(
      builder: (context, box) {
        final count = deck.columns.length + (deck.dragging ? 1 : 0);
        final alone = count == 0;
        final inset = alone && deck.pane == null ? _homeInset : 0.0;
        final missing = alone ? 0.0 : _minHome + _minColumn - box.maxWidth;
        // never wider than the window: this is laid out behind the narrow layout too
        final width = min(box.maxWidth, alone ? _maxHome + inset : (box.maxWidth * .43).clamp(_minHome, _maxHome));
        final home = SizedBox(
          width: width,
          height: box.maxHeight,
          child: AnimatedPadding(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            padding: EdgeInsets.only(left: inset),
            child: _Edge(child: widget.home),
          ),
        );
        final rest = box.maxWidth - width;
        final column = alone ? _minColumn : min(max(rest / count, _minColumn), _maxColumn);
        _reveal(column, missing);
        return Row(
          children: [
            home,
            Expanded(
              child: _target(
                column,
                rest,
                (_) => _scrolling(
                  Row(key: _area, children: _row(column, Size(rest, box.maxHeight))),
                  overflows: column * count > rest + 1,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The bar is a thin mark on a touch screen, and can be dragged once there is a mouse: Android
  /// has both, and a finger would hit the bar in place of the reply field.
  /// It is below the columns, that get shorter when they do not fit.
  Widget _scrolling(Widget child, {required bool overflows}) {
    final mouse = RendererBinding.instance.mouseTracker;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerSignal: _onWheel,
      child: ListenableBuilder(
        listenable: mouse,
        builder: (_, child) {
          final interactive = isDesktop || mouse.mouseIsConnected;
          final space = interactive ? _barThickness + _barMargin * 2 : _thinBar;
          return ScrollbarTheme(
            data: ScrollbarTheme.of(context).copyWith(crossAxisMargin: interactive ? _barMargin : 0),
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              interactive: interactive,
              thickness: interactive ? _barThickness : _thinBar,
              radius: interactive ? const Radius.circular(_barThickness) : null,
              child: Padding(
                padding: EdgeInsets.only(bottom: overflows ? space : 0),
                child: child,
              ),
            ),
          );
        },
        child: SingleChildScrollView(controller: _scroll, scrollDirection: Axis.horizontal, child: child),
      ),
    );
  }

  /// The wheel scrolls the columns sideways over their headers and the bar, where nothing else
  /// scrolls. Elsewhere it does with shift, as in any list.
  void _onWheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_scroll.hasClients) return;
    final y = event.localPosition.dy;
    if (y >= kToolbarHeight && y < context.size!.height - _barThickness - _barMargin * 2) return;
    final delta = event.scrollDelta.dy;
    final pos = _scroll.position;
    if ((pos.pixels + delta).clamp(pos.minScrollExtent, pos.maxScrollExtent) == pos.pixels) return;
    // what is under the pointer comes first
    GestureBinding.instance.pointerSignalResolver.register(event, (_) => pos.pointerScroll(delta));
  }

  /// The column at [i] can be read: most of it, or of the [room] if it is less, is in sight.
  bool _inSight(int i, double width, double room) {
    final left = i * width - (_scroll.hasClients ? _scroll.offset : 0);
    return min(left + width, room) - max(left, 0) >= min(width, room) / 2;
  }

  /// Takes the posts dropped on [columns]. Around what scrolls: inside, the pointer is ignored
  /// while it moves, as if the post left. [room] is the width of the space where they scroll.
  Widget _target(double width, double room, WidgetBuilder columns) {
    final deck = widget.deck;
    return DragTarget<Post>(
      onMove: (d) => _hoverAt(d.offset, width, room),
      onLeave: (_) => _endHover(),
      onAcceptWithDetails: (d) {
        final post = d.data;
        final i = _indexAt(d.offset, width);
        _endHover();
        deck.drop(
          postSpec(post),
          i,
          page: (key) => PostPage(key: key, post: post),
        );
      },
      builder: (context, _, _) => columns(context),
    );
  }

  /// [room] is the space where the columns scroll.
  List<Widget> _row(double width, Size room) {
    final height = room.height;
    final deck = widget.deck;
    final row = <Widget>[
      for (final (i, c) in deck.columns.indexed)
        SizedBox(
          key: ObjectKey(c),
          width: width,
          height: height,
          // what is scrolled away is not read, and is notified
          child: AnimatedBuilder(
            animation: _scroll,
            builder: (_, child) => TickerMode(enabled: _inSight(i, width, room.width), child: child!),
            child: _HeaderDrag(
              onStart: () => _startMove(c, width, room.width),
              onMove: (at) => _move(at, width, room.width),
              onEnd: _endMove,
              child: _Column(deck: deck, column: c),
            ),
          ),
        ),
    ];
    if (deck.dragging) {
      row.insert(
        min(_space ?? row.length, row.length),
        SizedBox(
          key: const ValueKey('drop'),
          width: width,
          height: height,
          child: _DropSpace(active: _hover != null, refused: deck.draggedIsOpen),
        ),
      );
    }
    return row;
  }
}

/// Where a dragged post becomes a column.
class _DropSpace extends StatelessWidget {
  const new({required this.active, required this.refused});
  final bool active;

  /// The post is already open.
  final bool refused;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = refused ? scheme.error : scheme.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      margin: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: active ? .16 : .04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: active ? 1 : .4), width: 2),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(refused ? Icons.error_outline : Icons.view_column_outlined, size: 40, color: color),
          const SizedBox(height: 8),
          Text(
            refused ? "Can't open a pane twice" : 'Drop here for a new column',
            textAlign: TextAlign.center,
            style: TextStyle(color: color),
          ),
        ],
      ),
    );
  }
}

/// A thin line on the right of the home and of each column, to tell where it ends.
class _Edge extends StatelessWidget {
  const new({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      border: Border(right: BorderSide(color: context.nc.border)),
    ),
    child: child,
  );
}

class _Column extends StatelessWidget {
  const new({required this.deck, required this.column});
  final Deck deck;
  final DeckColumn column;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Stack(
      children: [
        Positioned.fill(
          child: _Edge(
            child: ColumnScope(
              deck: deck,
              column: column,
              child: _MiddleClick(
                onHeader: () => unawaited(closeColumn(context, deck, column)),
                child: ClipRect(
                  child: MouseBack(
                    navigator: column.navigator,
                    child: Navigator(
                      key: column.navigator,
                      observers: [column.routes],
                      onGenerateInitialRoutes: (_, _) => column.initial,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (deck.moving == column)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .08),
                  border: Border.all(color: color, width: 2),
                ),
              ),
            ),
          ),
        // a flash on the column just opened, or that already showed what was tapped
        Positioned.fill(
          child: IgnorePointer(
            child: TweenAnimationBuilder<double>(
              key: ValueKey(column.reveals),
              tween: Tween(begin: column.reveals == 0 ? 0 : 1, end: 0),
              duration: const Duration(milliseconds: 900),
              builder: (_, v, _) => DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: color.withValues(alpha: v), width: 2),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
