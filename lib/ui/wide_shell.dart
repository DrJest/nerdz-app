import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/conversation_page.dart';
import 'package:nerdz/ui/pms_page.dart';
import 'package:nerdz/ui/post_page.dart';
import 'package:nerdz/ui/settings_page.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/title_bar.dart';
import 'package:provider/provider.dart';

/// The pages that the narrow and the wide layout share. Their keys move them from one to the
/// other as they are.
typedef ShellPages = ({Widget feed, Widget search, Widget notifications, Widget me});

const _paneWidth = 340.0;

/// Below this the buttons of the editor go under its preview switch.
const _minHome = 685.0;
const _maxHome = 740.0;

/// The space on the left of the home when nothing is open around it.
const _homeInset = 24.0;
const _maxColumn = 600.0;
const _minColumn = 360.0;

/// The logged in app on a large window: a bar on the left, the home, and the columns opened from
/// it. The messages and the settings cover them.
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

  /// The messages and the settings load when they are opened, then stay as they are left.
  final Set<DeckView> _opened = {DeckView.feed};

  /// Back, on Android: closes what was opened last over the home, and then leaves the app.
  Future<void> _back(Deck deck) async {
    Future<bool> pop(GlobalKey<NavigatorState>? key) async => await key?.currentState?.maybePop() ?? false;
    switch (deck.view) {
      case DeckView.settings:
        if (!await pop(_settings)) deck.show(DeckView.feed);
      case DeckView.messages:
        deck.show(DeckView.feed);
      case DeckView.feed:
        final pane = deck.pane;
        if (pane != null) {
          if (!await pop(_panes[pane])) deck.togglePane(null);
          return;
        }
        final column = deck.columns.where((c) => !c.persistent).firstOrNull;
        if (await pop(column?.navigator)) return;
        if (column != null && !column.hasDraft) return deck.close(column);
        if (!await pop(_home)) await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final deck = context.watch<Deck>();
    _opened.add(deck.view);
    return PopScope(
      canPop: false,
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
                    if (_opened.contains(DeckView.messages)) _Messages(deck: deck) else const SizedBox(),
                    if (_opened.contains(DeckView.settings))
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
                      (DeckPane.me, widget.pages.me),
                    ])
                      ColumnScope(
                        deck: deck,
                        pane: pane,
                        child: _Nested(navigatorKey: _panes[pane]!, child: _Shared(page)),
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
    child: Navigator(
      key: navigatorKey,
      onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => child),
    ),
  );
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
        deck.show(DeckView.messages);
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
        (DeckView.messages, _) => 3,
        (_, DeckPane.search) => 1,
        (_, DeckPane.notifications) => 2,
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

  @override
  void dispose() {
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
              child: _scrolling(
                ConstrainedBox(
                  constraints: BoxConstraints(minWidth: rest),
                  child: _target(column, box.maxHeight),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _scrolling(Widget child) => Scrollbar(
    controller: _scroll,
    thumbVisibility: true,
    child: SingleChildScrollView(controller: _scroll, scrollDirection: Axis.horizontal, child: child),
  );

  Widget _target(double width, double height) {
    final deck = widget.deck;
    return DragTarget<Post>(
      key: _area,
      onMove: (d) {
        final i = _indexAt(d.offset, width);
        if (i != _hover) setState(() => _hover = i);
      },
      onLeave: (_) => setState(() => _hover = null),
      onAcceptWithDetails: (d) {
        final post = d.data;
        final i = _indexAt(d.offset, width);
        setState(() => _hover = null);
        deck.drop(
          postSpec(post),
          i,
          page: (key) => PostPage(key: key, post: post),
        );
      },
      builder: (context, _, _) => Row(children: _row(width, height)),
    );
  }

  List<Widget> _row(double width, double height) {
    final deck = widget.deck;
    final row = <Widget>[
      for (final c in deck.columns)
        SizedBox(
          key: ObjectKey(c),
          width: width,
          height: height,
          child: _Column(deck: deck, column: c),
        ),
    ];
    if (deck.dragging) {
      row.insert(
        min(_hover ?? row.length, row.length),
        SizedBox(
          key: const ValueKey('drop'),
          width: width,
          height: height,
          child: _DropSpace(active: _hover != null),
        ),
      );
    }
    return row;
  }
}

/// Where a dragged post becomes a column.
class _DropSpace extends StatelessWidget {
  const new({required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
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
          Icon(Icons.view_column_outlined, size: 40, color: color),
          const SizedBox(height: 8),
          Text(
            'Drop here for a new column',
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
              child: ClipRect(
                child: Navigator(
                  key: column.navigator,
                  observers: [column.routes],
                  onGenerateInitialRoutes: (_, _) => column.initial,
                ),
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

/// The conversations, and the one chosen next to them.
class _Messages extends StatefulWidget {
  const new({required this.deck});
  final Deck deck;

  @override
  State<_Messages> createState() => _MessagesState();
}

class _MessagesState extends State<_Messages> {
  final GlobalKey<NavigatorState> _list = GlobalKey();
  final ValueNotifier<int> _changes = ValueNotifier(0);

  @override
  void dispose() {
    _changes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final deck = widget.deck;
    final open = deck.conversation;
    return Row(
      children: [
        SizedBox(
          width: _paneWidth,
          child: _Nested(
            navigatorKey: _list,
            // the route does not build again with this widget
            child: Consumer<Deck>(
              builder: (_, d, _) => PmsPage(selected: d.conversation?.other.id, changes: _changes),
            ),
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: open == null
              ? const EmptyState(icon: Icons.forum_outlined, message: 'Choose a conversation')
              : LiveStack(
                  index: deck.conversations.indexOf(open),
                  children: [
                    for (final c in deck.conversations)
                      ConversationPage(
                        key: c.pageKey,
                        other: c.other,
                        onChanged: () => _changes.value++,
                        onDeleted: () {
                          deck.closeConversation(c);
                          _changes.value++;
                        },
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}
