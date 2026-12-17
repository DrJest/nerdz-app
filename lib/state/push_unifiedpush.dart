// Push notifications through UnifiedPush, in the builds without Firebase (F-Droid):
// tool/fdroid-prepare.sh copies this file over push.dart.
//
// The messages reach the app through the distributor installed on the device (ntfy, for
// instance): the API sends them as Web Push, encrypted for the app and signed with its VAPID
// key, and the connector library decrypts them. Without a distributor the app falls back to
// the periodic checks.

import 'dart:convert';

import 'package:nerdz/state/push_device.dart';
import 'package:unifiedpush_platform_interface/data/failed_reason.dart';
import 'package:unifiedpush_platform_interface/unifiedpush_platform_interface.dart';

/// Whether this build can receive push notifications.
const pushAvailable = true;

/// Push notifications need no build configuration here.
const pushConfigured = true;

/// The argument of main in the engine that the connector starts when the app is not running.
const _backgroundArgument = '--unifiedpush-bg';

/// The only registration of the app.
const _instance = 'default';

/// Install one of these to get instant notifications.
const _help = 'Install a UnifiedPush distributor, such as ntfy, for instant notifications';

UnifiedPushPlatform get _up => UnifiedPushPlatform.instance;

/// Registers the device with the distributor: [PushHandlers.onDevice] receives the endpoint,
/// now or later. Throws [PushUnavailable] without a distributor.
Future<void> startPush(PushHandlers h) async {
  await _initialize(h);
  if (!await _up.tryUseCurrentOrDefaultDistributor()) {
    final distributors = await _up.getDistributors([]);
    if (distributors.isEmpty) throw const PushUnavailable(_help);
    // more than one and none is the default: the first one
    await _up.saveDistributor(distributors.first);
  }
  await _up.register(_instance, [], 'NERDZ notifications', await h.vapidKey());
}

/// Unregisters the device from the distributor.
Future<void> stopPush() async {
  try {
    await _up.unregister(_instance);
  } on Object catch (_) {
    // not registered
  }
}

/// Handles the messages when main runs with [args] in the engine that the connector starts
/// for them: returns false, doing nothing, in the app.
Future<bool> backgroundPush(List<String> args, PushHandlers h) async {
  if (!args.contains(_backgroundArgument)) return false;
  await _initialize(h);
  return true;
}

Future<void> _initialize(PushHandlers h) => _up.initializeCallback(
  onNewEndpoint: (endpoint, _) {
    final keys = endpoint.pubKeySet;
    if (keys == null) {
      h.onFailed(const PushUnavailable('The distributor did not give the keys of the messages'));
      return;
    }
    h.onDevice(PushDevice(token: endpoint.url, platform: 'unifiedpush', p256dh: keys.pubKey, auth: keys.auth));
  },
  onRegistrationFailed: (reason, _) => h.onFailed(
    PushUnavailable(switch (reason) {
      FailedReason.network => 'No network: instant notifications will start when it is back',
      FailedReason.actionRequired => 'Open the UnifiedPush distributor: it needs you to finish its setup',
      FailedReason.vapidRequired || FailedReason.internalError => 'The UnifiedPush distributor refused the app',
    }),
  ),
  onUnregistered: (_) => h.onFailed(const PushUnavailable('The UnifiedPush distributor unregistered the app')),
  onMessage: (message, _) {
    if (!message.decrypted) return;
    try {
      final data = jsonDecode(utf8.decode(message.content));
      if (data is Map<String, dynamic>) h.onMessage(data);
    } on Object catch (_) {
      // not a message of the API
    }
  },
);
