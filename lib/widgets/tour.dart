import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/logo.dart';
import 'package:provider/provider.dart';

/// Shows how the wide layout works, a slide at a time. Once the user closes it, it does not come
/// up by itself anymore. If the window gets narrow, or the session ends, it leaves, and it will.
Future<void> showTour(BuildContext context) async {
  final app = context.read<AppState>();
  final left = await showDialog<bool>(
    context: context,
    // a click that misses the arrow must not end it
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: .75),
    builder: (_) => Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.all(24),
      constraints: const BoxConstraints(maxWidth: 880, maxHeight: 640),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: const _Tour(),
    ),
  );
  if (left ?? false) return;
  await app.setTourWanted(false);
}

/// The entries of the settings about the tour: the last slide names them.
const replayTour = 'Replay the tour';
const tourNextTime = 'Show the tour the next time the app switches to desktop mode';

/// The image is the name of a screenshot, that tool/tour-shots.sh takes.
typedef _Step = ({String image, String title, String text});

/// With the words of the mouse, or of the finger.
List<_Step> get _steps {
  final (click, clicked, twice) = isDesktop ? ('Click', 'clicked', 'Double-click') : ('Tap', 'tapped', 'Double-tap');
  return [
    (
      image: 'home',
      title: 'The home',
      text:
          'It is always here: choose which posts to see at the top, and write yours right below. '
          '$click the house to go back to the newest ones.',
    ),
    (
      image: 'open',
      title: 'Open things next to it',
      text:
          '$click a post, a user or a project, and it opens in a column on the right. '
          'The next one you open takes its place.',
    ),
    (
      image: 'keep',
      title: 'Keep a column',
      text:
          'A title in italics means that the column is temporary. '
          '$twice the title to keep it, even after a restart.',
    ),
    (
      image: 'drag',
      title: 'Drag a post',
      text: isDesktop
          ? 'Drag a post to the right to give it a column of its own, where you want it. It stays until you close it.'
          : 'Hold a post, then drag it to the right to give it a column of its own. It stays until you close it.',
    ),
    (image: 'move', title: 'Reorder the columns', text: 'Drag a column by its header to move it among the others.'),
    (
      image: 'messages',
      title: 'Private messages',
      text: 'The envelope opens your conversations on the left. The one $clicked opens in a column, like the rest.',
    ),
  ];
}

class _Tour extends StatefulWidget {
  const new();

  @override
  State<_Tour> createState() => _TourState();
}

class _TourState extends State<_Tour> {
  final _pages = PageController();
  final _focus = FocusNode(skipTraversal: true);
  final List<_Step> _shown = _steps;
  int _page = 0;

  /// With the welcome and the goodbye.
  int get _count => _shown.length + 2;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final s in _shown) {
      precacheImage(_image(s), context);
    }
    final loggedIn = context.watch<AppState>().status == SessionStatus.loggedIn;
    if (loggedIn && isWide(context)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) Navigator.of(context).removeRoute(route, true);
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _go(int page) {
    if (page < 0 || page >= _count) return;
    _pages.animateToPage(page, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  void _onPage(int page) {
    setState(() => _page = page);
    // an arrow that had the focus is gone, and the keys would not get here
    if (page == 0 || page == _count - 1) _focus.requestFocus();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.escape): _close,
      const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(_page + 1),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(_page - 1),
    },
    child: Focus(
      focusNode: _focus,
      autofocus: true,
      child: Stack(
        children: [
          Positioned.fill(
            child: Column(
              children: [
                Expanded(
                  child: PageView(
                    controller: _pages,
                    onPageChanged: _onPage,
                    children: [
                      const _Welcome(),
                      for (final s in _shown) _Slide(s),
                      _Goodbye(onClose: _close),
                    ],
                  ),
                ),
                _Dots(count: _count, page: _page, onTap: _go),
                const SizedBox(height: 12),
              ],
            ),
          ),
          if (_page > 0)
            Align(
              alignment: Alignment.centerLeft,
              child: _Arrow(tooltip: 'Back', icon: Icons.chevron_left, onPressed: () => _go(_page - 1)),
            ),
          if (_page < _count - 1)
            Align(
              alignment: Alignment.centerRight,
              child: _Arrow(tooltip: 'Next', icon: Icons.chevron_right, onPressed: () => _go(_page + 1), filled: true),
            ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(tooltip: 'Close', icon: const Icon(Icons.close), onPressed: _close),
          ),
        ],
      ),
    ),
  );
}

/// The space at the sides of the slides, for the arrows.
const double _side = 68;

AssetImage _image(_Step step) => AssetImage('assets/tour/${step.image}.webp');

class _Arrow extends StatelessWidget {
  const new({required this.tooltip, required this.icon, required this.onPressed, this.filled = false});
  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: filled
        ? IconButton.filled(tooltip: tooltip, iconSize: 28, icon: Icon(icon), onPressed: onPressed)
        : IconButton.outlined(tooltip: tooltip, iconSize: 28, icon: Icon(icon), onPressed: onPressed),
  );
}

class _Dots extends StatelessWidget {
  const new({required this.count, required this.page, required this.onTap});
  final int count;
  final int page;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Semantics(
      label: 'Slide ${page + 1} of $count',
      child: ExcludeSemantics(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < count; i++)
              GestureDetector(
                key: ValueKey('dot $i'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: i == page ? 20 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == page ? color : context.nc.muted.withValues(alpha: .4),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) => const _Centered([
    NerdzLogo(style: TextStyle(fontSize: 64, fontWeight: FontWeight.w800, letterSpacing: 2)),
    SizedBox(height: 24),
    Text.rich(
      TextSpan(
        children: [
          TextSpan(text: 'Welcome to '),
          TextSpan(
            text: 'NERDZ desktop',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          TextSpan(text: ' (also known as '),
          TextSpan(
            text: 'NERDZdeck',
            style: TextStyle(fontStyle: FontStyle.italic),
          ),
          TextSpan(text: '), our proudly 100% slopcoded app for a next generation NERDZxperience.'),
        ],
      ),
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 18, height: 1.5),
    ),
  ]);
}

class _Goodbye extends StatelessWidget {
  const new({required this.onClose});
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => _Centered([
    const Text(
      'Happy NERDZing!',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 36, fontWeight: FontWeight.w700),
    ),
    const SizedBox(height: 16),
    const Text(
      'You can replay this tour by going to Settings > Desktop layout and selecting “$replayTour”, '
      'or “$tourNextTime”.',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 15, height: 1.5),
    ),
    const SizedBox(height: 32),
    FilledButton(onPressed: onClose, child: const Text('Close')),
  ]);
}

class _Centered extends StatelessWidget {
  const new(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: _side, vertical: 48),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    ),
  );
}

class _Slide extends StatelessWidget {
  const new(this.step);
  final _Step step;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(_side, 16, _side, 8),
    child: Column(
      children: [
        Text(step.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border.all(color: context.nc.border),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  // the text tells the same
                  child: Image(image: _image(step), fit: BoxFit.cover, excludeFromSemantics: true),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // as high in all the slides, or the image would change size
        SizedBox(
          height: 48,
          child: Text(step.text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.5)),
        ),
      ],
    ),
  );
}
