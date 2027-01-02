import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'support/account_fakes.dart';
import 'support/slow_account_harness.dart';

void main() {
  test(
    'Login timeout releases loading, rejects late sessions and cleans up before retry',
    () async {
      final h = SlowAccountHarness();
      addTearDown(h.close);
      await settleAccount();
      final source = h.hold();
      expect(await h.account.signIn('a@example.com', 'password123'), false);
      expect(h.account.busy, false);
      expect(h.account.authError, contains('taking too long'));
      expect(await h.account.signIn('b@example.com', 'password123'), false);
      expect(h.auth.signInCalls, 1);
      h.auth.emit(const AuthIdentity(uid: 'stale', email: 'stale@example.com'));
      await settleAccount();
      expect(h.account.user, isNull);
      source.complete();
      await settleAccount();
      expect(h.auth.current, isNull);
      expect(h.account.user, isNull);
      h.auth.operation = null;
      expect(await h.account.signIn('b@example.com', 'password123'), true);
      await settleAccount();
      expect(h.account.user?.email, 'b@example.com');
      expect(h.account.authError, isNull);
    },
  );
}
