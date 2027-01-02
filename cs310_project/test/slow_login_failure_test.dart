import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/account_fakes.dart';
import 'support/slow_account_harness.dart';

void main() {
  test(
    'A late login failure cannot replace the timeout and a later retry succeeds',
    () async {
      final h = SlowAccountHarness();
      addTearDown(h.close);
      await settleAccount();
      final source = h.hold();
      h.auth.failure = FirebaseAuthException(code: 'invalid-credential');
      expect(await h.account.signIn('a@example.com', 'password123'), false);
      final timeout = h.account.authError;
      source.complete();
      await settleAccount();
      expect(h.account.authError, timeout);
      expect(h.account.busy, false);
      expect(h.account.user, isNull);
      h.auth.failure = null;
      h.auth.operation = null;
      expect(await h.account.signIn('a@example.com', 'password123'), true);
      await settleAccount();
      expect(h.account.profile?.email, 'a@example.com');
    },
  );
}
