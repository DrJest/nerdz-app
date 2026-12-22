import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/deck.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/title_bar.dart';

/// The settings changed since the app started that apply only after a restart.
class RestartNotice extends ChangeNotifier {
  /// The value the running app started with, and the one it will start with, by setting.
  final _changes = <String, (Object, Object)>{};

  /// A setting back to the value in use needs no restart.
  bool get needed => _changes.values.any((c) => c.$1 != c.$2);

  void changed(String setting, {required Object from, required Object to}) {
    _changes[setting] = (_changes[setting]?.$1 ?? from, to);
    notifyListeners();
  }
}

final restartNotice = RestartNotice();

/// Shows a bar below the whole app, on the desktops, until the app restarts to apply the
/// settings. It can't be dismissed: the settings would look broken.
class RestartBar extends StatelessWidget {
  const new({super.key, required this.child});
  final Widget child;

  static const _color = Color(0xff3256a8);

  Future<void> _restart() async {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    if (writing && !await confirm(context, 'Restart and discard what you are writing?', action: 'Restart')) return;
    try {
      await windowChannel.invokeMethod<void>('restart');
    } on PlatformException catch (e) {
      if (context.mounted) showError(context, e.message ?? e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final desktop = switch (defaultTargetPlatform) {
      TargetPlatform.linux || TargetPlatform.macOS || TargetPlatform.windows => true,
      _ => false,
    };
    if (!desktop) return child;
    return Column(
      children: [
        Expanded(child: child),
        ListenableBuilder(
          listenable: restartNotice,
          builder: (_, _) => restartNotice.needed ? _bar() : const SizedBox(),
        ),
      ],
    );
  }

  Widget _bar() => Material(
    color: _color,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.restart_alt, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: const Text(
                'Restart the app to apply the new settings',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              backgroundColor: _color,
              foregroundColor: Colors.white,
              side: const BorderSide(color: Colors.white),
            ),
            onPressed: () => unawaited(_restart()),
            child: const Text('Restart'),
          ),
        ],
      ),
    ),
  );
}
