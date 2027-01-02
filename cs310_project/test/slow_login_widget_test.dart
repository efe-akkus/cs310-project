import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/slow_account_harness.dart';

void main() {
  testWidgets(
    'Timed-out login keeps inputs, unlocks controls and safely retries',
    (tester) async {
      final h = SlowAccountHarness(timeout: const Duration(seconds: 2));
      addTearDown(() => h.close(tester));
      await h.launch(tester);
      final source = h.hold();
      await tester.enterText(
        find.byKey(const ValueKey('auth_email')),
        'a@example.com',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_password')),
        'password123',
      );
      await tapAccountButton(tester, 'Log in', settle: false);
      expect(h.account.busy, true);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(
        find.text('The connection is taking too long. Please try again.'),
        findsOneWidget,
      );
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('auth_email')))
            .controller!
            .text,
        'a@example.com',
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('auth_password')))
            .controller!
            .text,
        'password123',
      );
      await tapAccountButton(tester, 'Log in');
      expect(h.auth.signInCalls, 1);
      source.complete();
      await tester.pumpAndSettle();
      expect(find.text('Your groups'), findsNothing);
      h.auth.operation = null;
      await tapAccountButton(tester, 'Log in');
      expect(find.text('Your groups'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
