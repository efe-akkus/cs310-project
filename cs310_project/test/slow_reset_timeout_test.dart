import 'package:flutter_test/flutter_test.dart';
import 'support/account_fakes.dart';
import 'support/slow_account_harness.dart';

void main() {
  test(
    'Reset timeout stops loading and prevents a duplicate request until late success settles',
    () async {
      final h = SlowAccountHarness();
      addTearDown(h.close);
      await settleAccount();
      final source = h.hold();
      expect(await h.account.sendPasswordReset('a@example.com'), false);
      expect(h.account.resettingPassword, false);
      expect(h.account.resetError, contains('may still arrive'));
      expect(await h.account.sendPasswordReset('a@example.com'), false);
      expect(h.auth.resetCalls, 1);
      final message = h.account.resetError;
      source.complete();
      await settleAccount();
      expect(h.account.resetError, message);
      expect(h.account.user, isNull);
      h.auth.operation = null;
      expect(await h.account.sendPasswordReset('a@example.com'), true);
      expect(h.auth.resetCalls, 2);
      expect(h.account.resetError, isNull);
    },
  );
}
