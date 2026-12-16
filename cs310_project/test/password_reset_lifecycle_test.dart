import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/state/account_state.dart';
import 'support/account_fakes.dart';

void main() {
  test(
    'A reset completing after disposal cannot report success or notify listeners',
    () async {
      for (final fails in [false, true]) {
        final auth = FakeAuthService()..operation = Completer<void>();
        final repository = FakeProfileRepository();
        final state = AccountState(auth: auth, repository: repository);
        await settleAccount();
        var notifications = 0;
        state.addListener(() => notifications++);
        final pending = state.sendPasswordReset('efe@example.com');
        expect(state.resettingPassword, true);
        expect(auth.resetCalls, 1);
        final notificationsBeforeDisposal = notifications;
        state.dispose();
        try {
          if (fails) {
            auth.failure = FirebaseAuthException(
              code: 'network-request-failed',
            );
          }
          auth.operation!.complete();
          expect(await pending, false);
          expect(notifications, notificationsBeforeDisposal);
          expect(state.resetError, isNull);
          expect(await state.sendPasswordReset('efe@example.com'), false);
          expect(auth.resetCalls, 1);
        } finally {
          await auth.close();
          await repository.close();
        }
      }
    },
  );
}
