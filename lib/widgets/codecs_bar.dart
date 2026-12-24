import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/widgets/notice_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On Linux, a video opened in the browser because GStreamer has no decoder for it: said until the
/// user dismisses it, then never again.
class CodecsNotice extends ChangeNotifier {
  static const _dismissedKey = 'codecs_notice_dismissed';

  bool _shown = false;
  bool get shown => _shown;

  Future<void> show() async {
    if (_shown || ((await SharedPreferences.getInstance()).getBool(_dismissedKey) ?? false)) return;
    _shown = true;
    notifyListeners();
  }

  Future<void> dismiss() async {
    _shown = false;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool(_dismissedKey, true);
  }
}

final codecsNotice = CodecsNotice();

/// Shows [codecsNotice] below the whole app.
class CodecsBar extends StatelessWidget {
  const new({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(child: child),
      ListenableBuilder(
        listenable: codecsNotice,
        builder: (_, _) => codecsNotice.shown
            ? NoticeBar(
                color: const Color(0xffffca28),
                foreground: Colors.black,
                icon: Icons.warning_amber_rounded,
                text:
                    'Some videos can only play in the browser. To play them here, install '
                    'the “libav” plugin of GStreamer and restart the app',
                action: 'Dismiss',
                onAction: () => unawaited(codecsNotice.dismiss()),
              )
            : const SizedBox(),
      ),
    ],
  );
}
