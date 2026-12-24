import 'package:flutter_test/flutter_test.dart';
import 'package:nerdz/state/notification_center.dart';
import 'package:nerdz/state/push_device.dart';

void main() {
  group('pushNotificationId', () {
    final comment = {'type': 'user_comment', 'username': 'ada', 'profile': 'tester', 'pid': '5', 'message': 'one'};

    test('the comments on a post replace each other', () {
      final other = {...comment, 'username': 'bob', 'message': 'two'};
      expect(pushNotificationId(comment), pushNotificationId(other));
    });

    test('other posts, boards and kinds get their own', () {
      final ids = {
        pushNotificationId(comment),
        pushNotificationId({...comment, 'pid': '6'}),
        pushNotificationId({...comment, 'profile': 'ada'}),
        pushNotificationId({...comment, 'type': 'user_mention'}),
        pushNotificationId({'type': 'project_comment', 'project': 'tester', 'pid': '5'}),
        pushNotificationId({'type': 'pm', 'username': 'ada'}),
        pushNotificationId({'type': 'pm', 'username': 'bob'}),
        pushNotificationId({'type': 'follower', 'username': 'ada'}),
        pushNotificationId({'type': 'pm_reaction', 'username': 'ada'}),
        pushNotificationId({'type': 'pm_reaction', 'username': 'bob'}),
        pushNotificationId({'type': 'user_votes', 'profile': 'tester', 'pid': '5'}),
        pushNotificationId({'type': 'user_votes', 'profile': 'tester', 'pid': '5', 'hcid': '1'}),
      };
      expect(ids, hasLength(12));
    });

    test('the same in every run, above the ids of the other notifications', () {
      // FNV-1a of "pm:ada": a change of the function would leave old notifications behind
      expect(pushNotificationId({'type': 'pm', 'username': 'ada'}), 0x10000000 | (0xdfd3ebd0 & 0x0fffffff));
      for (final data in [
        comment,
        <String, dynamic>{'type': 'follower'},
      ]) {
        expect(pushNotificationId(data), greaterThanOrEqualTo(0x10000000));
        expect(pushNotificationId(data), lessThan(0x20000000));
      }
    });
  });

  test('PushDevice: the keys only when there are', () {
    expect(const PushDevice(token: 't', platform: 'android').toJson(), {'token': 't', 'platform': 'android'});
    expect(const PushDevice(token: 'https://up/x', platform: 'unifiedpush', p256dh: 'k', auth: 'a').toJson(), {
      'token': 'https://up/x',
      'platform': 'unifiedpush',
      'p256dh': 'k',
      'auth': 'a',
    });
  });
}
