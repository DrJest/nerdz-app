import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/auth.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/config.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SessionStatus { starting, loggedOut, loggedIn }

/// The session (who is logged in) and the preferences of the app.
class AppState extends ChangeNotifier {
  new(this.api) {
    api.onUnauthorized = () {
      me = null;
      status = SessionStatus.loggedOut;
      error = 'Your session expired, please log in again';
      notifyListeners();
    };
  }

  final NerdzApi api;
  SessionStatus status = SessionStatus.starting;
  UserProfile? me;
  String? error;
  bool busy = false;
  ThemeMode themeMode = ThemeMode.dark;
  bool notificationsEnabled = true;

  int get myId => me?.info.id ?? 0;

  Future<void> start() async {
    final prefs = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values.firstWhere((m) => m.name == prefs.getString('theme'), orElse: () => ThemeMode.dark);
    notificationsEnabled = prefs.getBool('notifications') ?? true;

    if (Config.devAccessToken.isNotEmpty && !await api.restore()) {
      await api.setTokens(
        Tokens(Config.devAccessToken, Config.devRefreshToken, DateTime.now().add(const Duration(minutes: 55))),
      );
    }
    if (await api.restore()) {
      try {
        me = await api.me();
        status = SessionStatus.loggedIn;
      } on UnauthorizedException {
        status = SessionStatus.loggedOut;
      } on Object catch (e) {
        // offline: keep the session, the pages show the error and retry
        status = SessionStatus.loggedIn;
        error = '$e';
      }
    } else {
      status = SessionStatus.loggedOut;
    }
    notifyListeners();
  }

  Future<void> login() async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      await api.login();
      me = await api.me();
      status = SessionStatus.loggedIn;
    } on Object catch (e) {
      final msg = '$e';
      // the user closed the browser
      error = msg.contains('CANCELED') || msg.contains('canceled') ? null : msg;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshMe() async {
    try {
      me = await api.me();
      notifyListeners();
    } on Object catch (_) {}
  }

  Future<void> logout() async {
    await api.logout();
    me = null;
    status = SessionStatus.loggedOut;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('theme', mode.name);
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    notificationsEnabled = enabled;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('notifications', enabled);
  }
}
