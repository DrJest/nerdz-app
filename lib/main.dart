import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'api/client.dart';
import 'nav.dart';
import 'state/app_state.dart';
import 'state/notification_center.dart';
import 'theme.dart';
import 'ui/login_page.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationCenter.initialize();
  final api = NerdzApi();
  final app = AppState(api);
  final center = NotificationCenter(api);
  app.start();
  runApp(MultiProvider(
    providers: [
      Provider<NerdzApi>.value(value: api),
      ChangeNotifierProvider<AppState>.value(value: app),
      ChangeNotifierProvider<NotificationCenter>.value(value: center),
    ],
    child: const NerdzApp(),
  ));
}

class NerdzApp extends StatelessWidget {
  const NerdzApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return MaterialApp(
      title: 'NERDZ',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: app.themeMode,
      home: switch (app.status) {
        SessionStatus.starting => const Scaffold(body: Center(child: CircularProgressIndicator())),
        SessionStatus.loggedOut => const LoginPage(),
        SessionStatus.loggedIn => const Shell(),
      },
    );
  }
}
