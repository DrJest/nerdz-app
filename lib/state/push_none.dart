// Push notifications in the builds without Firebase (F-Droid): tool/fdroid-prepare.sh copies
// this file over push.dart. The app shows the notifications through the websocket in
// foreground and the periodic checks in background.
//
// The parameters are those of startPush in push.dart, unused here.
// ignore_for_file: avoid-unused-parameters

/// Whether this build can receive push notifications.
const pushAvailable = false;

/// Does nothing: this build cannot receive push notifications.
Future<void> startPush({
  required Future<void> Function(String token) onToken,
  required Future<void> Function(String token) onTokenRefresh,
  required void Function(Map<String, dynamic> data) onOpen,
  required bool Function() listen,
}) => Future.value();
