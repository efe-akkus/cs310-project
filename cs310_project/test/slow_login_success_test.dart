import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'support/account_fakes.dart';
import 'support/slow_account_harness.dart';

void main() {
  test(
    'Slow login publishes a session only after the request is acknowledged',
    () async {
      final h = SlowAccountHarness(timeout: const Duration(seconds: 2));
      addTearDown(h.close);
      await settleAccount();
      final source = h.hold();
      final pending = h.account.signIn('a@example.com', 'password123');
      expect(h.account.busy, true);
      h.auth.emit(const AuthIdentity(uid: 'uid-a', email: 'a@example.com'));
      await settleAccount();
      expect(h.account.user, isNull);
      expect(h.account.profile, isNull);
      expect(await h.account.signIn('a@example.com', 'password123'), false);
      expect(h.auth.signInCalls, 1);
      source.complete();
      expect(await pending, true);
      await settleAccount();
      expect(h.account.user?.email, 'a@example.com');
      expect(h.account.profile?.uid, 'uid-a');
      expect(h.account.busy, false);
    },
  );
}
