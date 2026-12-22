import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Ctrl+Enter (or Cmd+Enter) in the text field [child] sends what is written.
class SubmitShortcut extends StatelessWidget {
  const new({super.key, required this.onSubmit, required this.child});
  final VoidCallback onSubmit;
  final Widget child;

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter]) ...{
        SingleActivator(key, control: true, includeRepeats: false): onSubmit,
        SingleActivator(key, meta: true, includeRepeats: false): onSubmit,
      },
    },
    child: child,
  );
}

/// The scroll of a list above a field that grows as the user writes: what is at the bottom of the
/// list stays right above the field, instead of going under it.
class AboveFieldScrollController extends ScrollController {
  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _AboveFieldPosition(physics: physics, context: context, oldPosition: oldPosition);
}

class _AboveFieldPosition extends ScrollPositionWithSingleContext {
  new({required super.physics, required super.context, super.oldPosition});

  /// The height the offset was last adjusted for: the layout can ask more than once.
  double? _height;

  @override
  bool correctForNewDimensions(ScrollMetrics oldPosition, ScrollMetrics newPosition) {
    final before = _height ?? oldPosition.viewportDimension;
    final now = _height = newPosition.viewportDimension;
    if (before == now) return super.correctForNewDimensions(oldPosition, newPosition);
    final target = (pixels + before - now).clamp(newPosition.minScrollExtent, newPosition.maxScrollExtent);
    if (target == pixels) return true;
    correctPixels(target);
    return false;
  }
}
