import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/state/notification_center.dart';

void main() {
  test('the stream asks to keep the user online only when told', () {
    expect(NotificationCenter.streamProtocols(online: true), ['nerdz', 'nerdz.read', 'nerdz.online']);
    expect(NotificationCenter.streamProtocols(online: false), ['nerdz', 'nerdz.read']);
  });

  test('the app is on screen when resumed or inactive', () {
    expect(NotificationCenter.isVisible(AppLifecycleState.resumed), isTrue);
    expect(NotificationCenter.isVisible(AppLifecycleState.inactive), isTrue);
    expect(NotificationCenter.isVisible(AppLifecycleState.hidden), isFalse);
    expect(NotificationCenter.isVisible(AppLifecycleState.paused), isFalse);
    expect(NotificationCenter.isVisible(AppLifecycleState.detached), isFalse);
  });
}
