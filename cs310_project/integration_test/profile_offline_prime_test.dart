import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:cs310_project/firebase_options.dart';
import 'package:cs310_project/main.dart' as entry;
import 'support/account_helpers.dart';
import 'support/offline_profile_helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Prime real Firestore profile cache and leave a persisted demo session',
    (tester) async {
      expect(testEmail, isNotEmpty);
      expect(testPassword, isNotEmpty);
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await FirebaseFirestore.instance.enableNetwork();
      await FirebaseAuth.instance.signOut();
      await entry.main();
      await waitFor(tester, find.text('Log in'));
      await tester.enterText(
        find.byKey(const ValueKey('auth_email')),
        testEmail,
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_password')),
        testPassword,
      );
      await tapLabel(tester, 'Log in');
      await waitFor(tester, find.text('Your groups'));
      final app = tester.widget<entry.SplitMateApp>(
        find.byType(entry.SplitMateApp),
      );
      final account = app.account!;
      await waitUntil(
        tester,
        () =>
            account.profile != null &&
            !account.profile!.fromCache &&
            !app.state.groupsLoading,
      );
      final cached = await FirebaseFirestore.instance
          .collection('users')
          .doc(account.user!.uid)
          .get(const GetOptions(source: Source.cache));
      expect(cached.exists, true);
      expect(cached.data()?['email'], testEmail);
      expect(cached.data()?['fullName'], account.profile!.fullName);
      await tester.tap(find.byTooltip('My profile'));
      await settleProfileScreen(tester);
      expect(find.text('Showing saved profile'), findsNothing);
      await binding.takeScreenshot('step5_profile_01_online');
      expect(tester.takeException(), isNull);
      // Run profile_offline_reconnect_test.dart in a new native process next.
      // Retain the installed app with --keep-app-running; do not uninstall.
    },
  );
}
