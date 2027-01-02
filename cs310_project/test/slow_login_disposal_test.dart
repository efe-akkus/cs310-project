import 'package:flutter_test/flutter_test.dart';
import 'support/account_fakes.dart';
import 'support/slow_account_harness.dart';

void main() {
  test(
    'A slow login finishing after disposal cannot publish a session or notify widgets',
    () async {
      final h = SlowAccountHarness();
      addTearDown(h.close);
      await settleAccount();
      final source = h.hold();
      var notifications = 0;
      h.account.addListener(() => notifications++);
      final pending = h.account.signIn('a@example.com', 'password123');
      final before = notifications;
      h.dispose();
      source.complete();
      expect(await pending, false);
      await settleAccount();
      expect(notifications, before);
      expect(h.auth.current, isNull);
      expect(h.account.user, isNull);
    },
  );
}
