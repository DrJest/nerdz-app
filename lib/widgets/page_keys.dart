import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/nav.dart';

/// Page up and page down scroll the lists of the app [child] by a page, up and down by a click of
/// the mouse wheel: the list next to the field the user is writing in (only by a page: the arrows
/// are of the field), or else the one under the mouse, whatever has the focus. Esc leaves the field.
class PageKeys extends StatefulWidget {
  const new({super.key, required this.child});
  final Widget child;

  @override
  State<PageKeys> createState() => _PageKeysState();
}

class _PageKeysState extends State<PageKeys> {
  /// What stays in sight of the page before.
  static const _overlap = 40.0;

  /// A click of the mouse wheel, as Flutter has it on Linux.
  static const _line = 53.0;

  Offset? _mouse;

  /// Where the last key scrolls to: the next one, if it comes before the end, starts from there.
  ScrollPosition? _position;
  double _target = 0;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.escape) return _onEscape(event);
    final (known, up, line) = switch (event.logicalKey) {
      LogicalKeyboardKey.pageUp => (true, true, false),
      LogicalKeyboardKey.pageDown => (true, false, false),
      LogicalKeyboardKey.arrowUp => (true, true, true),
      LogicalKeyboardKey.arrowDown => (true, false, true),
      _ => (false, false, false),
    };
    final keys = HardwareKeyboard.instance;
    if (!known ||
        event is KeyUpEvent ||
        keys.isShiftPressed ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final focus = FocusManager.instance.primaryFocus?.context;
    final field = focus?.findAncestorStateOfType<EditableTextState>();
    // a long text scrolls in its field, and the arrows move its cursor
    if (field != null && (line || field.renderEditable.maxScrollExtent > 0)) return KeyEventResult.ignored;
    final popup = _popup(focus);
    // the arrows choose in a menu, and among the buttons of a dialog
    if (line && popup != null && popup is! ModalBottomSheetRoute) return KeyEventResult.ignored;
    final position = _list(focus, popup, writing: field != null);
    if (position == null) return KeyEventResult.ignored;
    _scroll(position, line ? _line : position.viewportDimension - _overlap, up: up);
    return KeyEventResult.handled;
  }

  KeyEventResult _onEscape(KeyEvent event) {
    final node = FocusManager.instance.primaryFocus;
    final focus = node?.context;
    if (event is! KeyDownEvent || focus?.findAncestorStateOfType<EditableTextState>() == null) {
      return KeyEventResult.ignored;
    }
    // there it closes the dialog
    if (_popup(focus) != null) return KeyEventResult.ignored;
    node!.unfocus();
    return KeyEventResult.handled;
  }

  void _scroll(ScrollPosition position, double by, {required bool up}) {
    final from = position == _position && position.isScrollingNotifier.value ? _target : position.pixels;
    // the conversations start from the bottom
    final back = up != (position.axisDirection == AxisDirection.up);
    _position = position;
    _target = (from + (back ? -by : by)).clamp(position.minScrollExtent, position.maxScrollExtent);
    if (_target == position.pixels) return;
    unawaited(position.animateTo(_target, duration: const Duration(milliseconds: 150), curve: Curves.easeOut));
  }

  /// The menu, dialog or sheet that is open, over the whole app or in a column.
  static ModalRoute<Object?>? _popup(BuildContext? focus) {
    final route = focus == null ? null : ModalRoute.of(focus);
    if (route is PopupRoute) return route;
    final top = rootRoutes.routes.lastOrNull;
    return top is PopupRoute ? top as ModalRoute<Object?> : null;
  }

  ScrollPosition? _list(BuildContext? focus, ModalRoute<Object?>? popup, {required bool writing}) {
    // not what is behind it
    if (popup != null) {
      final shown = popup.subtreeContext?.findRenderObject();
      return shown == null ? null : _inside(shown);
    }
    final mouse = _mouse;
    if (mouse != null && !writing) {
      final hits = HitTestResult();
      WidgetsBinding.instance.hitTestInView(hits, mouse, View.of(context).viewId);
      return _around(hits.path.map((e) => e.target).whereType<RenderObject>());
    }
    return _around(_ancestors(focus?.findRenderObject()));
  }

  static Iterable<RenderObject> _ancestors(RenderObject? from) sync* {
    for (var o = from; o != null; o = o.parent) {
      yield o;
    }
  }

  /// The list that is, or that is in, the first of [objects] (from the inside) to have one: on a
  /// header or on a field, it is the one of their page.
  static ScrollPosition? _around(Iterable<RenderObject> objects) {
    RenderObject? done;
    for (final o in objects) {
      final position = _inside(o, except: done);
      if (position != null) return position;
      done = o;
    }
    return null;
  }

  /// The first list of [object] that is shown.
  static ScrollPosition? _inside(RenderObject object, {RenderObject? except}) {
    if (object is RenderViewportBase && object.axis == Axis.vertical) {
      if (object.offset case final ScrollPosition p when p.hasContentDimensions) return p;
    }
    ScrollPosition? found;
    // without the hidden ones
    object.visitChildrenForSemantics((child) {
      if (child != except) found ??= _inside(child);
    });
    return found;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _onKey,
    child: MouseRegion(onHover: (e) => _mouse = e.position, onExit: (_) => _mouse = null, child: widget.child),
  );
}
