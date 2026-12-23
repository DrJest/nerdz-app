import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/page_spec.dart';
import 'package:nerdz/util.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The window is large enough for the layout with the columns. The height leaves out the phones
/// held sideways.
bool isWide(BuildContext context) {
  final size = MediaQuery.maybeSizeOf(context) ?? Size.zero;
  return size.width >= 840 && size.height >= 480;
}

/// The window is, or can get, large enough for [isWide]: not on a phone.
bool canBeWide(BuildContext context) {
  if (isDesktop || isWide(context)) return true;
  final display = View.of(context).display;
  final size = display.size / display.devicePixelRatio;
  return size.longestSide >= 840 && size.shortestSide >= 480;
}

/// What takes the space next to the bar of the wide layout.
enum DeckView { feed, settings }

/// The temporary pane on the left of the home.
enum DeckPane { search, notifications, messages, me }

/// A column on the right of the home, with its own history.
class DeckColumn {
  new(this.initial, {this.persistent = false}) : spec = initial.last.spec;

  final navigator = GlobalKey<NavigatorState>();
  final routes = RouteStack();

  /// The pages it opens with.
  final List<SpecRoute<dynamic>> initial;

  /// What a persistent column shows the next time the app starts.
  PageSpec spec;

  /// It stays, also when the app starts again. If it is not, the next page opened by a tap takes
  /// its place, and its title is in italics.
  bool persistent;

  /// Bumped to show the user where the column is.
  int reveals = 0;
  final drafts = <DraftHolder>{};
  final _result = Completer<Object?>();

  SpecRoute<dynamic> get top => routes.routes.whereType<SpecRoute<dynamic>>().lastOrNull ?? initial.last;
  bool get hasDraft => drafts.any((d) => d.hasDraft);
}

/// The state of the wide layout: the home, and what is open around it.
class Deck extends ChangeNotifier {
  DeckView view = DeckView.feed;
  DeckPane? pane;
  final columns = <DeckColumn>[];

  /// A post is being dragged: it can become a column.
  PageSpec? dragged;
  bool get dragging => dragged != null;

  /// The post being dragged has a column: it can't have another.
  bool get draggedIsOpen => dragging && _find(dragged!) != null;

  /// The column whose header is being dragged.
  DeckColumn? moving;

  /// The column to scroll to.
  DeckColumn? revealed;

  /// Bumped to scroll back to the first column.
  int startReveals = 0;
  Future<void>? _restoring;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  /// The column of the pages opened by a tap.
  DeckColumn? get reusable => columns.where((c) => !c.persistent).firstOrNull;

  void show(DeckView v) {
    view = v;
    notifyListeners();
  }

  void revealStart() {
    startReveals++;
    notifyListeners();
  }

  /// Opens [p], or closes it when it is open.
  void togglePane(DeckPane? p) {
    pane = view == DeckView.feed && pane == p ? null : p;
    view = DeckView.feed;
    notifyListeners();
  }

  void setDragged(PageSpec? post) {
    dragged = post;
    notifyListeners();
  }

  /// Opens a page asked for by the column [from] (null: the home, or a pane). There is one column
  /// for the pages opened by a tap: the next one takes its place, unless it is
  /// persistent, or the user is writing in it. The pages opened from that column stay in it, so back works.
  Future<T?> open<T>(PageSpec spec, {KeyedPage? page, DeckColumn? from, void Function(Object? state)? onExisting}) {
    view = DeckView.feed;
    final existing = _find(spec);
    if (existing != null) {
      _reveal(existing);
      onExisting?.call(existing.top.pageKey.currentState);
      return Future<T?>.value();
    }
    final route = SpecRoute<T>(spec, page ?? spec.build);
    final navigator = from?.navigator.currentState;
    if (from != null && !from.persistent && navigator != null) {
      _reveal(from);
      return navigator.push<T>(route);
    }
    final column = DeckColumn([route]);
    final i = columns.indexWhere((c) => !c.persistent);
    if (i < 0) {
      columns.add(column);
    } else if (columns[i].hasDraft) {
      _keep(columns[i]);
      columns.add(column);
    } else {
      columns[i] = column;
    }
    _reveal(column);
    return column._result.future.then((r) => r is T ? r : null);
  }

  DeckColumn? _find(PageSpec spec) {
    final name = spec.name;
    return name == null ? null : columns.where((c) => c.top.spec.name == name).firstOrNull;
  }

  void _reveal(DeckColumn column) {
    column.reveals++;
    revealed = column;
    notifyListeners();
  }

  /// Puts a new column with [spec] at [index], unless it is already open.
  void drop(PageSpec spec, int index, {required KeyedPage page}) {
    dragged = null;
    if (_find(spec) != null) {
      notifyListeners();
      return;
    }
    final column = DeckColumn([SpecRoute<void>(spec, page)], persistent: true);
    columns.insert(index.clamp(0, columns.length), column);
    _reveal(column);
    unawaited(_save());
  }

  /// Takes the header of [column] to move it, or leaves it (null).
  void setMoving(DeckColumn? column) {
    moving = column;
    notifyListeners();
    if (column == null) unawaited(_save());
  }

  /// Puts the column being moved at [index].
  void moveTo(int index) {
    final column = moving;
    if (column == null || columns.indexOf(column) == index || !columns.remove(column)) return;
    columns.insert(index.clamp(0, columns.length), column);
    notifyListeners();
  }

  /// Makes [column] persistent.
  void persist(DeckColumn column) {
    if (column.persistent) return;
    _keep(column);
    notifyListeners();
  }

  void _keep(DeckColumn column) {
    column
      ..persistent = true
      ..spec = column.top.spec;
    unawaited(_save());
  }

  /// The page of [column] shows something else now (another search).
  void respec(DeckColumn column, PageSpec spec) {
    column.top.spec = spec;
    if (!column.persistent) return;
    column.spec = spec;
    unawaited(_save());
  }

  void close(DeckColumn column, [Object? result]) {
    if (!columns.remove(column)) return;
    column._result.complete(result);
    notifyListeners();
    unawaited(_save());
  }

  /// Takes the pages open in the narrow layout.
  void adopt(List<SpecRoute<dynamic>> pages) {
    final old = reusable;
    final column = DeckColumn(pages);
    if (old == null) {
      columns.add(column);
    } else if (old.hasDraft) {
      _keep(old);
      columns.add(column);
    } else {
      columns[columns.indexOf(old)] = column;
    }
    notifyListeners();
  }

  /// Gives the pages of the column opened by a tap to the narrow layout. None if something that
  /// is not a page of its own is open in it (an edit): the column waits as it is.
  List<SpecRoute<dynamic>> release() {
    final column = reusable;
    final pages = column?.routes.pages.toList() ?? const [];
    final specs = pages.whereType<SpecRoute<dynamic>>().toList();
    if (column == null || specs.isEmpty || specs.length != pages.length) return const [];
    columns.remove(column);
    notifyListeners();
    return specs;
  }

  /// Adds the persistent columns, the first time only.
  Future<void> restore() => _restoring ??= _restore();

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final specs = (prefs.getStringList(savedColumnsKey) ?? const []).map(PageSpec.decode).nonNulls;
    if (_disposed) return;
    columns.insertAll(0, [
      for (final spec in specs) DeckColumn([SpecRoute<void>(spec, spec.build)], persistent: true),
    ]);
    notifyListeners();
  }

  Future<void> _save() async {
    await restore();
    final prefs = await SharedPreferences.getInstance();
    if (_disposed) return;
    await prefs.setStringList(savedColumnsKey, [
      for (final c in columns)
        if (c.persistent && c.spec.canSave) c.spec.encode(),
    ]);
  }
}

/// Tells a page the column, or the pane, it is in.
class ColumnScope extends InheritedWidget {
  new({super.key, required this.deck, required super.child, this.column, this.pane})
    : _persistent = column?.persistent ?? false;

  final Deck deck;
  final DeckColumn? column;
  final DeckPane? pane;
  final bool _persistent;

  /// Without depending on it: for the callbacks.
  static ColumnScope? read(BuildContext context) => context.getInheritedWidgetOfExactType<ColumnScope>();

  @override
  bool updateShouldNotify(ColumnScope old) =>
      column != old.column || pane != old.pane || _persistent != old._persistent;
}

/// The column that shows the page of [context].
DeckColumn? columnOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<ColumnScope>()?.column;

/// The title of a page that can be in a column: in italics while the next page takes the place of
/// the column, until a double tap makes it persistent.
class ColumnTitle extends StatelessWidget {
  const new(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final column = columnOf(context);
    if (column == null) return Text(text);
    if (column.persistent) return SizedBox(width: double.infinity, child: Text(text));
    return Tooltip(
      message: 'Double-click to keep this column',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => ColumnScope.read(context)?.deck.persist(column),
        child: Container(
          height: kToolbarHeight,
          width: double.infinity,
          alignment: AlignmentDirectional.centerStart,
          child: Text(text, style: const TextStyle(fontStyle: FontStyle.italic)),
        ),
      ),
    );
  }
}

/// Closes [column], after asking if the user is writing in it.
Future<void> closeColumn(BuildContext context, Deck deck, DeckColumn column) async {
  if (column.hasDraft && !await confirm(context, 'Discard what you are writing?', action: 'Discard')) return;
  deck.close(column);
}

/// The buttons of the column (close) or of the pane (close) that shows a page, for its bar.
/// None in the narrow layout.
List<Widget> columnActions(BuildContext context) {
  final scope = context.dependOnInheritedWidgetOfExactType<ColumnScope>();
  if (scope == null) return const [];
  final ColumnScope(:deck, :column, :pane) = scope;
  if (pane != null) {
    return [IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: () => deck.togglePane(null))];
  }
  if (column == null) return const [];
  return [
    IconButton(
      tooltip: 'Close column',
      icon: const Icon(Icons.close),
      onPressed: () => closeColumn(context, deck, column),
    ),
  ];
}

final _writers = <DraftHolder>{};

/// The user is writing something, anywhere in the app.
bool get writing => _writers.any((d) => d.hasDraft);

/// A page where the user writes: its column is not replaced while [draftFields] hold something.
mixin DraftHolder<T extends StatefulWidget> on State<T> {
  DeckColumn? _column;

  Iterable<TextEditingController> get draftFields;
  bool get hasDraft => draftFields.any((c) => c.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    _writers.add(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final column = columnOf(context);
    if (column == _column) return;
    _column?.drafts.remove(this);
    _column = column?..drafts.add(this);
  }

  @override
  void dispose() {
    _column?.drafts.remove(this);
    _writers.remove(this);
    super.dispose();
  }
}

/// A page that must know when it is on screen: not under another page, nor in a hidden part of
/// the wide layout.
mixin OnScreen<T extends StatefulWidget> on State<T> {
  bool _onScreen = false;
  bool get onScreen => _onScreen;

  /// [onScreen] changed. Called while the page builds.
  void onScreenChanged();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = TickerMode.valuesOf(context).enabled;
    if (now == _onScreen) return;
    _onScreen = now;
    onScreenChanged();
  }
}

/// An [IndexedStack] whose hidden children know they are hidden ([OnScreen]).
class LiveStack extends StatelessWidget {
  const new({super.key, required this.index, required this.children});
  final int? index;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => IndexedStack(
    index: index,
    sizing: StackFit.expand,
    children: [for (final (i, child) in children.indexed) TickerMode(enabled: i == index, child: child)],
  );
}
