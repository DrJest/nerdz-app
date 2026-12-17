// Push notifications through Firebase Cloud Messaging.
//
// The F-Droid build has no Firebase: tool/fdroid-prepare.sh replaces this file with
// push_none.dart, which has the same API, and removes the Firebase packages.

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:nerdz/config.dart';

/// Whether this build can receive push notifications.
const pushAvailable = true;

/// Starts push notifications: [onToken] receives the registration token of the device. Then,
/// if [listen] returns true (it is called once the token is registered), [onTokenRefresh]
/// receives every new token and [onOpen] the data of the notifications the user taps, the one
/// that started the app included. Throws when the device cannot receive them.
Future<void> startPush({
  required Future<void> Function(String token) onToken,
  required Future<void> Function(String token) onTokenRefresh,
  required void Function(Map<String, dynamic> data) onOpen,
  required bool Function() listen,
}) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: Config.fcmApiKey,
        appId: Config.fcmAppId,
        messagingSenderId: Config.fcmSenderId,
        projectId: Config.fcmProjectId,
      ),
    );
  }
  final messaging = FirebaseMessaging.instance;
  await messaging.requestPermission();
  // The API sends to registration tokens (the "token" target of FCM HTTP v1): keep
  // getToken until the server supports the installation ids of register()/onRegistered.
  // ignore: deprecated_member_use
  final token = await messaging.getToken();
  if (token != null) await onToken(token);
  if (!listen()) return;
  // Registration tokens, see getToken above.
  // ignore: deprecated_member_use
  messaging.onTokenRefresh.listen(onTokenRefresh);
  FirebaseMessaging.onMessageOpenedApp.listen((m) => onOpen(m.data));
  // the notification that started the app
  final initial = await messaging.getInitialMessage();
  if (initial != null) Future.delayed(const Duration(milliseconds: 600), () => onOpen(initial.data));
}
