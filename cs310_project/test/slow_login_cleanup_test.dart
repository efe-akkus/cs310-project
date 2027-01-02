import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'support/account_fakes.dart';
import 'support/slow_account_harness.dart';

void main() {
  test(
    'Failed late-session cleanup keeps protected state hidden and blocks unsafe retry',
    () async {
      final h = SlowAccountHarness();
      addTearDown(h.close);
      await settleAccount();
      final source = h.hold();
      expect(await h.account.signIn('a@example.com', 'password123'), false);
      h.auth.emit(const AuthIdentity(uid: 'stale', email: 'stale@example.com'));
      h.auth.failure = FirebaseAuthException(code: 'network-request-failed');
      source.complete();
      await settleAccount();
      expect(h.account.user, isNull);
      expect(h.account.profile, isNull);
      expect(h.account.authError, contains('Restart the app'));
      h.auth.failure = null;
      h.auth.operation = null;
      expect(await h.account.signIn('new@example.com', 'password123'), false);
      expect(h.account.authError, contains('Restart the app'));
      expect(h.auth.signInCalls, 1);
      expect(h.account.user, isNull);
    },
  );
}
