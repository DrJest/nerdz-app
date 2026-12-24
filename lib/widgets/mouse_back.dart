import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/util.dart';

/// The back button of the mouse, over [child], leaves the page on top of [navigator], as the arrow
/// in its bar does. Only on desktop: Android makes its own "back" of that button.
class MouseBack extends StatelessWidget {
  const new({super.key, required this.navigator, required this.child, this.onlyNarrow = false});
  final GlobalKey<NavigatorState> navigator;
  final Widget child;

  /// For the pages of the whole app: in the wide layout each part has its own.
  final bool onlyNarrow;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) {
      if (!isDesktop || e.buttons != kBackMouseButton || (onlyNarrow && isWide(context))) return;
      final nav = navigator.currentState;
      // the first page has no arrow
      if (nav != null && nav.canPop()) nav.maybePop();
    },
    child: child,
  );
}
