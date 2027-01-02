import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/account_fakes.dart';
import 'support/slow_account_harness.dart';

void main() {
  test(
    'Late reset failures are handled without overwriting the timeout or blocking retry',
    () async {
      final h = SlowAccountHarness();
      addTearDown(h.close);
      await settleAccount();
      final source = h.hold();
      h.auth.failure = FirebaseAuthException(code: 'network-request-failed');
      expect(await h.account.sendPasswordReset('a@example.com'), false);
      final timeout = h.account.resetError;
      source.complete();
      await settleAccount();
      expect(h.account.resetError, timeout);
      expect(h.account.resettingPassword, false);
      h.auth.failure = null;
      h.auth.operation = null;
      expect(await h.account.sendPasswordReset('a@example.com'), true);
      expect(h.auth.resetCalls, 2);
      expect(h.repository.data, isEmpty);
    },
  );
}
