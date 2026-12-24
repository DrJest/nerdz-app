import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/nav.dart';
import 'package:nerdz/state/app_state.dart';
import 'package:nerdz/state/linux_video.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/state/reaction_set.dart';
import 'package:nerdz/theme.dart';
import 'package:nerdz/ui/login_page.dart';
import 'package:nerdz/ui/shell.dart';
import 'package:nerdz/widgets/codecs_bar.dart';
import 'package:nerdz/widgets/mouse_back.dart';
import 'package:nerdz/widgets/page_keys.dart';
import 'package:nerdz/widgets/primary_selection.dart';
import 'package:nerdz/widgets/restart_bar.dart';
import 'package:nerdz/widgets/title_bar.dart';
import 'package:provider/provider.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  // started by the push service to deliver a notification: no app
  if (await NotificationCenter.runInBackground(args)) return;
  if (hasTitleBar) {
    LinuxVideoPlayer.register();
    installedFonts.addAll(await windowChannel.invokeListMethod<String>('getFonts') ?? const []);
  }
  await NotificationCenter.initialize();
  final api = NerdzApi();
  final app = AppState(api);
  final center = NotificationCenter(api);
  unawaited(app.start());
  runApp(
    MultiProvider(
      providers: [
        Provider<NerdzApi>.value(value: api),
        ChangeNotifierProvider<AppState>.value(value: app),
        ChangeNotifierProvider<NotificationCenter>.value(value: center),
        ChangeNotifierProvider<ReactionSet>(create: (_) => ReactionSet(api.reactionImages)),
      ],
      child: const NerdzApp(),
    ),
  );
}

class NerdzApp extends StatelessWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return MaterialApp(
      title: 'NERDZ',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      navigatorObservers: [rootRoutes],
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: app.themeMode,
      builder: (_, child) => TitleBarTheme(
        child: RestartBar(
          child: CodecsBar(
            child: PrimarySelection(
              child: MouseBack(
                navigator: navigatorKey,
                onlyNarrow: true,
                child: PageKeys(child: child!),
              ),
            ),
          ),
        ),
      ),
      home: switch (app.status) {
        SessionStatus.starting => const Scaffold(body: Center(child: CircularProgressIndicator())),
        SessionStatus.loggedOut => const LoginPage(),
        SessionStatus.loggedIn => const Shell(),
      },
    );
  }
}
