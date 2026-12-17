// What the push implementations (push.dart, push_unifiedpush.dart) share.

/// A device that receives push notifications: the body of POST /me/devices.
class PushDevice {
  const new({required this.token, required this.platform, this.p256dh, this.auth});

  /// The FCM registration token (android, ios) or the endpoint of the distributor (unifiedpush).
  final String token;
  final String platform;

  /// The keys that encrypt the messages for the app (unifiedpush only), base64url.
  final String? p256dh;
  final String? auth;

  Map<String, String> toJson() => {'token': token, 'platform': platform, 'p256dh': ?p256dh, 'auth': ?auth};
}

/// Push notifications can't work on this device, for a reason the user can fix.
class PushUnavailable implements Exception {
  const new(this.message);
  final String message;

  @override
  String toString() => message;
}

/// What a push implementation calls back.
class PushHandlers {
  const new({
    required this.vapidKey,
    required this.onDevice,
    required this.onFailed,
    required this.onMessage,
    required this.onOpen,
  });

  /// The public key of the API that signs the messages (UnifiedPush only).
  final Future<String> Function() vapidKey;

  /// The device to register with the API: the first one, and every one that replaces it.
  final Future<void> Function(PushDevice device) onDevice;

  /// The registration failed after startPush returned (UnifiedPush only).
  final void Function(PushUnavailable reason) onFailed;

  /// A message to show: the data of the notification, with its title and body (UnifiedPush
  /// only: the system shows the FCM ones).
  final void Function(Map<String, dynamic> data) onMessage;

  /// The data of a notification that the user tapped (FCM only: the app shows the UnifiedPush
  /// ones, and their taps come back as its own).
  final void Function(Map<String, dynamic> data) onOpen;
}
