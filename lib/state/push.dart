// Push notifications through Firebase Cloud Messaging.
//
// The F-Droid build has no Firebase: tool/fdroid-prepare.sh replaces this file with
// push_unifiedpush.dart, which has the same API, and removes the Firebase packages.
// push_device.dart has the types they share.

import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:nerdz/config.dart';
import 'package:nerdz/state/push_device.dart';

/// Whether this build can receive push notifications.
const pushAvailable = true;

/// Whether the build has the Firebase settings (--dart-define FCM_*).
bool get pushConfigured => Config.pushEnabled;

/// The registration of the device: once the token is registered, [PushHandlers.onDevice]
/// receives every new token and [PushHandlers.onOpen] the data of the notifications the user
/// taps, the one that started the app included. Throws when the device cannot receive them.
Future<void> startPush(PushHandlers h) async {
  _last = h;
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
  if (token != null) await h.onDevice(_device(token));
  // the listeners are added once: startPush runs again when notifications are turned back on
  // or after a new login, and each listener would open the tapped page once more
  if (_listening) return;
  _listening = true;
  // Registration tokens, see getToken above.
  // ignore: deprecated_member_use
  messaging.onTokenRefresh.listen((token) => _handlers.onDevice(_device(token)));
  FirebaseMessaging.onMessageOpenedApp.listen((m) => _handlers.onOpen(m.data));
  // the notification that started the app
  final initial = await messaging.getInitialMessage();
  if (initial != null) Future.delayed(const Duration(milliseconds: 600), () => _handlers.onOpen(initial.data));
}

bool _listening = false;

/// The handlers of the last startPush: the listeners, added once, call them.
PushHandlers get _handlers => _last!;
PushHandlers? _last;

PushDevice _device(String token) => PushDevice(token: token, platform: Platform.isIOS ? 'ios' : 'android');

/// Nothing to do: the API forgets the token.
Future<void> stopPush() => Future.syncValue(null);

/// The system shows the FCM notifications: nothing runs in background.
// The parameters are those of the UnifiedPush implementation.
// ignore: avoid-unused-parameters
Future<bool> backgroundPush(List<String> args, PushHandlers h) => Future.syncValue(false);
