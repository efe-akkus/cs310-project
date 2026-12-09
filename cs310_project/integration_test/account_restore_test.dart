import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'support/account_helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Fresh app process restores session and profile, then safely logs out',
    (tester) async {
      final account = await launchAccount(tester);
      await waitFor(tester, find.text('Your groups'));
      expect(account.user?.email, testEmail);
      expect(account.profile?.fullName, 'Efe Demo Updated');
      await tester.tap(find.byTooltip('My profile'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        true,
      );
      await binding.takeScreenshot('step3_03_restored_profile');
      await tapLabel(tester, 'Sign out');
      await tapLabel(tester, 'Sign out');
      await waitFor(tester, find.text('Log in'));
      expect(account.user, isNull);
      expect(account.profile, isNull);
      expect(
        tester.state<NavigatorState>(find.byType(Navigator).first).canPop(),
        false,
      );
      await tester.enterText(find.byType(TextFormField).first, testEmail);
      await tester.enterText(
        find.byType(TextFormField).last,
        'incorrect-password-123',
      );
      await tapLabel(tester, 'Log in');
      await waitFor(tester, find.text('The email or password is incorrect.'));
      await binding.takeScreenshot('step3_04_wrong_password');
      expect(tester.takeException(), isNull);
    },
  );
}
