import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nerdz/util.dart';
import 'package:nerdz/widgets/restart_bar.dart';

/// The window of the desktop app (linux/runner).
const windowChannel = OptionalMethodChannel('eu.nerdz.app/window');

/// Only there the app draws the title bar.
bool get hasTitleBar => defaultTargetPlatform == TargetPlatform.linux;

/// Makes the window wider by [width], if it can: not when it is maximized, nor on a tablet.
Future<void> growWindow(double width) async {
  if (hasTitleBar) await windowChannel.invokeMethod<void>('grow', width.ceil());
}

/// Keeps the title bar of the window, which the app draws on Linux (linux/runner), in the
/// brightness of the theme.
class TitleBarTheme extends StatefulWidget {
  const new({super.key, required this.child});
  final Widget child;

  @override
  State<TitleBarTheme> createState() => _TitleBarThemeState();
}

class _TitleBarThemeState extends State<TitleBarTheme> {
  Brightness? _brightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (!hasTitleBar || brightness == _brightness) return;
    _brightness = brightness;
    unawaited(windowChannel.invokeMethod<void>('setDark', brightness == Brightness.dark));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The setting to have the title bar of the desktop instead of the one of the app. The window
/// keeps it (linux/runner), since it is created before Flutter starts.
class SystemTitleBarTile extends StatefulWidget {
  const new({super.key});

  @override
  State<SystemTitleBarTile> createState() => _SystemTitleBarTileState();
}

class _SystemTitleBarTileState extends State<SystemTitleBarTile> {
  bool _system = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final system = await windowChannel.invokeMethod<bool>('getSystemTitleBar') ?? false;
    if (mounted) setState(() => _system = system);
  }

  Future<void> _set(bool system) async {
    try {
      await windowChannel.invokeMethod<void>('setSystemTitleBar', system);
      restartNotice.changed('system title bar', from: _system, to: system);
      if (mounted) setState(() => _system = system);
    } on PlatformException catch (e) {
      if (mounted) showError(context, e.message ?? e);
    }
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: const Text('System title bar'),
    subtitle: const Text('Use the title bar of the desktop, after a restart'),
    value: _system,
    onChanged: _set,
  );
}
