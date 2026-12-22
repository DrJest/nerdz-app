import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/widgets/title_bar.dart';

bool get _supported => defaultTargetPlatform == TargetPlatform.linux;

/// Makes [text] the primary selection of Linux: what a click with the middle button pastes.
Future<void> setPrimarySelection(String text) async {
  if (_supported && text.isNotEmpty) await windowChannel.invokeMethod<void>('setPrimary', text);
}

/// The text field where a click with the middle button at [position] pastes. None but on Linux.
EditableTextState? pasteTarget(Offset position, int viewId) {
  final field = _supported ? textFieldAt(position, viewId) : null;
  return field == null || field.widget.readOnly ? null : field;
}

/// The text field at [position], if there is one.
EditableTextState? textFieldAt(Offset position, int viewId) {
  final hits = HitTestResult();
  WidgetsBinding.instance.hitTestInView(hits, position, viewId);
  // all of the field, not only its text
  final field = hits.path.map((e) => e.target).whereType<RenderTapRegion>().where((r) => r.groupId == EditableText);
  RenderEditable? editable;
  void find(RenderObject o) => o is RenderEditable ? editable = o : o.visitChildren(find);
  field.firstOrNull?.visitChildren(find);
  final state = editable?.textSelectionDelegate;
  return state is EditableTextState ? state : null;
}

/// The primary selection for the text fields of the app [child]: what is selected in them goes
/// there, and the middle button pastes it. The messages do their part (SelectableMessage).
class PrimarySelection extends StatefulWidget {
  const new({super.key, required this.child});
  final Widget child;

  @override
  State<PrimarySelection> createState() => _PrimarySelectionState();
}

class _PrimarySelectionState extends State<PrimarySelection> {
  /// The one of the field with the focus.
  TextEditingController? _field;
  TextSelection? _selection;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (_supported) FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    _field?.removeListener(_onChange);
    _timer?.cancel();
    super.dispose();
  }

  void _onFocus() {
    final field = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>()?.widget;
    final controller = field == null || field.obscureText ? null : field.controller;
    if (controller == _field) return;
    _field?.removeListener(_onChange);
    _timer?.cancel();
    _field = controller?..addListener(_onChange);
    _selection = controller?.selection;
  }

  void _onChange() {
    final selection = _field!.selection;
    if (selection == _selection) return;
    _selection = selection;
    _timer?.cancel();
    if (!selection.isValid || selection.isCollapsed) return;
    // once the user stops: a drag changes it at every move
    final text = selection.textInside(_field!.text);
    _timer = Timer(const Duration(milliseconds: 100), () => unawaited(setPrimarySelection(text)));
  }

  Future<void> _paste(PointerDownEvent e) async {
    if (e.buttons != kTertiaryButton) return;
    final field = pasteTarget(e.position, e.viewId);
    if (field == null) return;
    final at = field.renderEditable.getPositionForPoint(e.position).offset;
    final text = await windowChannel.invokeMethod<String>('getPrimary') ?? '';
    if (text.isEmpty || !field.mounted) return;
    field.requestKeyboard();
    final value = field.textEditingValue;
    final offset = at.clamp(0, value.text.length);
    field.userUpdateTextEditingValue(
      TextEditingValue(
        text: value.text.replaceRange(offset, offset, text),
        selection: TextSelection.collapsed(offset: offset + text.length),
      ),
      SelectionChangedCause.toolbar,
    );
  }

  @override
  Widget build(BuildContext context) => Listener(onPointerDown: _paste, child: widget.child);
}
