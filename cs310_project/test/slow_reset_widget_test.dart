import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/slow_account_harness.dart';

void main() {
  testWidgets(
    'Recovery timeout preserves email and late success does not show a false confirmation',
    (tester) async {
      final h = SlowAccountHarness(timeout: const Duration(seconds: 2));
      addTearDown(() => h.close(tester));
      await h.launch(tester);
      await tester.enterText(
        find.byKey(const ValueKey('auth_email')),
        'a@example.com',
      );
      await tapAccountButton(tester, 'Forgot password?');
      final source = h.hold();
      await tapAccountButton(tester, 'Send reset link', settle: false);
      expect(h.account.resettingPassword, true);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('A reset email may still arrive'),
        findsOneWidget,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('reset_email')))
            .controller!
            .text,
        'a@example.com',
      );
      await tapAccountButton(tester, 'Send reset link');
      expect(h.auth.resetCalls, 1);
      source.complete();
      await tester.pumpAndSettle();
      expect(find.text('Check your inbox'), findsNothing);
      h.auth.operation = null;
      await tapAccountButton(tester, 'Send reset link');
      expect(find.text('Check your inbox'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
