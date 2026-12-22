import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/bbcode/bbcode.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/widgets/selectable_message.dart';

/// Makes a post draggable to a new column, in the wide layout: with the mouse at once, with a
/// finger after a long press, since a swipe scrolls. The mouse selects the text, where it can be.
class PostDrag extends StatelessWidget {
  const new({super.key, required this.post, required this.child});
  final Post post;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final deck = deckOf(context);
    // always there, or the card would lose its state when the layout changes
    final max = deck == null ? 0 : 1;
    void started() => deck?.setDragging(dragging: true);
    void ended() => deck?.setDragging(dragging: false);
    final feedback = _Feedback(post);
    return _TouchDrag(
      data: post,
      maxSimultaneousDrags: max,
      onDragStarted: started,
      onDragEnd: (_) => ended(),
      feedback: feedback,
      child: _MouseDrag(
        data: post,
        maxSimultaneousDrags: max,
        onDragStarted: started,
        onDragEnd: (_) => ended(),
        feedback: feedback,
        child: child,
      ),
    );
  }
}

class _MouseDrag extends Draggable<Post> {
  const new({
    required super.child,
    required super.feedback,
    required Post super.data,
    required int super.maxSimultaneousDrags,
    required VoidCallback super.onDragStarted,
    required DragEndCallback super.onDragEnd,
  }) : super(dragAnchorStrategy: pointerDragAnchorStrategy, rootOverlay: true);

  @override
  MultiDragGestureRecognizer createRecognizer(GestureMultiDragStartCallback onStart) => _MouseDragRecognizer(
    supportedDevices: const {PointerDeviceKind.mouse},
    allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
  )..onStart = onStart;
}

class _MouseDragRecognizer extends ImmediateMultiDragGestureRecognizer {
  new({super.supportedDevices, super.allowedButtonsFilter});

  @override
  bool isPointerAllowed(PointerDownEvent event) => !SelectableMessage.startedOn(event) && super.isPointerAllowed(event);
}

class _TouchDrag extends LongPressDraggable<Post> {
  const new({
    required super.child,
    required super.feedback,
    required Post super.data,
    required int super.maxSimultaneousDrags,
    required VoidCallback super.onDragStarted,
    required DragEndCallback super.onDragEnd,
  }) : super(dragAnchorStrategy: pointerDragAnchorStrategy, rootOverlay: true);

  @override
  DelayedMultiDragGestureRecognizer createRecognizer(GestureMultiDragStartCallback onStart) =>
      DelayedMultiDragGestureRecognizer(supportedDevices: const {PointerDeviceKind.touch, PointerDeviceKind.stylus})
        ..onStart = onStart;
}

/// What follows the pointer.
class _Feedback extends StatelessWidget {
  const new(this.post);
  final Post post;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: .9,
    child: SizedBox(
      width: 280,
      child: Card(
        elevation: 6,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(post.from.username, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                plainText(post.message, max: 120),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: context.nc.muted),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
