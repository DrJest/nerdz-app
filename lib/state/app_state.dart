import 'package:material_ui/material_ui.dart';
import 'package:nerdz/api/auth.dart';
import 'package:nerdz/api/client.dart';
import 'package:nerdz/api/models.dart';
import 'package:nerdz/config.dart';
import 'package:nerdz/state/release.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The preference with the persistent columns of the wide layout.
const savedColumnsKey = 'columns';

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

  /// The tour comes up the next time the layout gets wide: until the user closes it, or asks for it again.
  bool tourWanted = false;

  /// The running version, once [start] has read it.
  Release? release;

  /// What changed in the version just installed by an update, to show once.
  String? whatsNew;

  int get myId => me?.info.id ?? 0;

  Future<void> start() async {
    try {
      await _start();
    } on Object catch (e) {
      // the preferences or the stored session can't be read: the login page, not a spinner forever
      status = SessionStatus.loggedOut;
      error = '$e';
      notifyListeners();
    }
  }

  Future<void> _start() async {
    final prefs = await SharedPreferences.getInstance();
    themeMode = ThemeMode.values.firstWhere((m) => m.name == prefs.getString('theme'), orElse: () => ThemeMode.dark);
    notificationsEnabled = prefs.getBool('notifications') ?? true;
    tourWanted = prefs.getBool('tour') ?? true;

    if (Config.devAccessToken.isNotEmpty && !await api.restore()) {
      await api.setTokens(
        Tokens(Config.devAccessToken, Config.devRefreshToken, DateTime.now().add(const Duration(minutes: 55))),
      );
    }
    final restored = await api.restore();
    await _loadRelease(prefs, returning: restored);
    if (restored) {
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

  Future<void> _loadRelease(SharedPreferences prefs, {required bool returning}) async {
    try {
      final current = await Release.current();
      release = current;
      whatsNew = await current.notesAfterUpdate(prefs, returning: returning);
    } on Object catch (_) {
      // no version from the platform: no notes, nothing else changes
    }
  }

  /// [whatsNew] was shown.
  void whatsNewShown() => whatsNew = null;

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
    await (await SharedPreferences.getInstance()).remove(savedColumnsKey);
    me = null;
    status = SessionStatus.loggedOut;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString('theme', mode.name);
  }

  Future<void> setTourWanted(bool wanted) async {
    tourWanted = wanted;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('tour', wanted);
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    notificationsEnabled = enabled;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setBool('notifications', enabled);
  }
}
