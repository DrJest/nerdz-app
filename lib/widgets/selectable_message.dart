import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/primary_selection.dart';

/// The text of a message, that can be selected. A drag of the mouse on it selects, so it does not
/// move the post it is in ([startedOn]).
class SelectableMessage extends StatefulWidget {
  const new({super.key, required this.child, this.onTap, this.actions = const {}});
  final Widget child;

  /// A click that hits nothing in the message (a link), and that does not select.
  final VoidCallback? onTap;

  /// More buttons, by label, for the bar that a selection with the finger opens.
  final Map<String, VoidCallback> actions;

  static int? _pointer;

  /// The mouse went down on a text that can be selected.
  static bool startedOn(PointerDownEvent event) => event.pointer == _pointer;

  @override
  State<SelectableMessage> createState() => _SelectableMessageState();
}

class _SelectableMessageState extends State<SelectableMessage> {
  /// The last one used: a selection in another message clears its own.
  static _SelectableMessageState? _last;

  final GlobalKey<SelectionAreaState> _area = GlobalKey();
  final _lines = _Lines();
  // the messages are not stops of the Tab key
  final _focus = FocusNode(skipTraversal: true);
  ContextMenuState? _menu;
  PointerDeviceKind? _kind;

  /// Where the pointer went down, until it moves away: it can be a click.
  Offset? _down;

  /// What scrolls sideways around the message: the columns.
  ScrollableState? _sideways;
  Drag? _swipe;

  String get _selected => _lines.getSelectedContent()?.plainText ?? '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sideways = Scrollable.maybeOf(context, axis: Axis.horizontal);
    _menu = context.findAncestorStateOfType<ContextMenuState>()?.._selection = () => _selected;
  }

  @override
  void dispose() {
    _menu?._selection = null;
    if (_last == this) _last = null;
    _lines.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onDown(PointerDownEvent e) {
    _kind = e.kind;
    if (_last != this) _last?._area.currentState?.selectableRegion.clearSelection();
    _last = this;
    if (e.buttons != kPrimaryButton) return;
    if (e.kind == PointerDeviceKind.mouse) SelectableMessage._pointer = e.pointer;
    // with something selected, a click only clears it
    _down = _selected.isEmpty ? e.position : null;
  }

  void _onMove(PointerMoveEvent e) {
    if (_down case final down? when (e.position - down).distance > computePanSlop(e.kind, null)) _down = null;
  }

  /// The area took the click, or the drag: no link did.
  void _onDone() {
    unawaited(setPrimarySelection(_selected));
    final click = _down != null && _selected.isEmpty;
    _down = null;
    if (click) widget.onTap?.call();
  }

  Widget _toolbar(BuildContext context, SelectableRegionState region) {
    // the mouse has the menu of the message
    if (isDesktop && _kind == PointerDeviceKind.mouse) return const SizedBox.shrink();
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: region.contextMenuAnchors,
      buttonItems: [
        ...region.contextMenuButtonItems,
        for (final MapEntry(key: label, value: action) in widget.actions.entries)
          ContextMenuButtonItem(
            label: label,
            onPressed: () {
              region.hideToolbar();
              action();
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    child: SelectionArea(
      key: _area,
      focusNode: _focus,
      contextMenuBuilder: _toolbar,
      child: _OnSelectionDone(
        onDone: _onDone,
        // the area keeps the swipes of the finger for itself: they scroll the columns
        child: GestureDetector(
          supportedDevices: const {PointerDeviceKind.touch},
          onHorizontalDragStart: _sideways == null
              ? null
              : (d) => _swipe = _sideways!.position.drag(d, () => _swipe = null),
          onHorizontalDragUpdate: _sideways == null ? null : (d) => _swipe?.update(d),
          onHorizontalDragEnd: _sideways == null ? null : (d) => _swipe?.end(d),
          onHorizontalDragCancel: _sideways == null ? null : () => _swipe?.cancel(),
          child: SelectionContainer(delegate: _lines, child: widget.child),
        ),
      ),
    ),
  );
}

/// Calls [onDone] when a gesture on the [SelectionArea] around it ends.
class _OnSelectionDone extends StatefulWidget {
  const new({required this.onDone, required this.child});
  final VoidCallback onDone;
  final Widget child;

  @override
  State<_OnSelectionDone> createState() => _OnSelectionDoneState();
}

class _OnSelectionDoneState extends State<_OnSelectionDone> {
  ValueListenable<SelectableRegionSelectionStatus>? _status;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _status?.removeListener(_onStatus);
    _status = SelectableRegionSelectionStatusScope.maybeOf(context)?..addListener(_onStatus);
  }

  @override
  void dispose() {
    _status?.removeListener(_onStatus);
    super.dispose();
  }

  void _onStatus() {
    if (_status!.value == SelectableRegionSelectionStatus.finalized) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Puts the blocks of a message (paragraphs, quotes, code) on lines of their own when they are
/// copied: by default nothing separates them.
class _Lines extends StaticSelectionContainerDelegate {
  @override
  SelectedContent? getSelectedContent() {
    final text = StringBuffer();
    Rect? last;
    for (final s in selectables) {
      final content = s.getSelectedContent()?.plainText ?? '';
      if (content.isEmpty) continue;
      final box = MatrixUtils.transformRect(s.getTransformTo(null), Offset.zero & s.size);
      // the pieces of a paragraph, around a formula, have its box
      if (last != null && box != last) text.write(box.top < last.bottom && box.left >= last.right ? ' ' : '\n');
      text.write(content);
      last = box;
    }
    return text.isEmpty ? null : SelectedContent(plainText: text.toString());
  }
}

/// On desktop, a right click on [child] opens the menu of a message, that can also copy what is
/// selected in it.
class ContextMenu extends StatefulWidget {
  const new({super.key, required this.items, required this.onSelected, required this.child, this.icons = false});
  final List<PopupMenuEntry<String>> Function() items;
  final ValueChanged<String> onSelected;

  /// The [items] have an icon.
  final bool icons;
  final Widget child;

  @override
  State<ContextMenu> createState() => ContextMenuState();
}

class ContextMenuState extends State<ContextMenu> {
  static const _copy = 'copy-selected';
  String Function()? _selection;

  /// What was selected when the right button went down: the click can clear it.
  String? _selected;

  Future<void> _open(Offset at) async {
    final text = _selected;
    _selected = null;
    if (text == null) return;
    const label = Text('Copy selected text');
    final overlay = Navigator.of(context, rootNavigator: true).overlay!.context.findRenderObject()! as RenderBox;
    final action = await showMenu<String>(
      context: context,
      useRootNavigator: true,
      // the selection stays in sight
      requestFocus: false,
      position: RelativeRect.fromRect(overlay.globalToLocal(at) & Size.zero, Offset.zero & overlay.size),
      items: [
        PopupMenuItem(
          value: _copy,
          enabled: text.isNotEmpty,
          child: widget.icons
              ? ListTile(enabled: text.isNotEmpty, leading: const Icon(Icons.copy), title: label)
              : label,
        ),
        ...widget.items(),
      ],
    );
    if (action == _copy) {
      await Clipboard.setData(ClipboardData(text: text));
    } else if (action != null && mounted) {
      widget.onSelected(action);
    }
  }

  @override
  Widget build(BuildContext context) => Listener(
    // also where there is nothing
    behavior: HitTestBehavior.opaque,
    onPointerDown: (e) => _selected = isDesktop && e.buttons == kSecondaryButton ? _selection?.call() ?? '' : null,
    onPointerUp: (e) => unawaited(_open(e.position)),
    child: widget.child,
  );
}
