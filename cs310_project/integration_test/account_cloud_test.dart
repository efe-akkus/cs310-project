import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cs310_project/firebase_options.dart';
import 'package:cs310_project/main.dart';
import 'support/account_helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Real Firebase registration, profile update and theme persistence', (
    tester,
  ) async {
    expect(
      testEmail,
      isNotEmpty,
      reason: 'Pass private test credentials with --dart-define-from-file.',
    );
    expect(testPassword, isNotEmpty);
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    await FirebaseAuth.instance.signOut();
    final account = await launchAccount(tester);
    await waitFor(tester, find.text('Log in'));
    await tapLabel(tester, 'New here? Create an account');
    await tester.pumpAndSettle();
    expect(find.byType(TextFormField), findsNWidgets(3));
    await tester.enterText(find.byKey(const ValueKey('auth_name')), 'Efe Demo');
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('auth_email')), testEmail);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth_password')),
      testPassword,
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).first)
          .controller!
          .text,
      'Efe Demo',
    );
    await tapLabel(tester, 'Create account');
    await tapLabel(tester, 'Create account');
    try {
      await waitFor(tester, find.text('Your groups'));
    } catch (_) {
      debugPrint(
        'Registration diagnostic: signedIn=${account.user != null}; authError=${account.authError}; profileError=${account.profileError}',
      );
      await binding.takeScreenshot('step3_debug_registration');
      rethrow;
    }
    expect(account.profile?.fullName, 'Efe Demo');
    expect(find.text('Weekend trip'), findsNothing);
    await tester.pumpAndSettle();
    await binding.takeScreenshot('step3_01_empty_groups');
    await tester.tap(find.byTooltip('My profile'));
    await tester.pumpAndSettle();
    await tapLabel(tester, 'Edit profile');
    await tester.enterText(
      find.byType(TextFormField).first,
      'Efe Demo Updated',
    );
    await tapLabel(tester, 'Save profile');
    await tapLabel(tester, 'Save profile');
    await waitFor(tester, find.text('Profile updated.'));
    expect(account.profile?.fullName, 'Efe Demo Updated');
    final stored = await FirebaseFirestore.instance
        .collection('users')
        .doc(account.user!.uid)
        .get(const GetOptions(source: Source.server));
    expect(stored.data()?['fullName'], 'Efe Demo Updated');
    expect(stored.data()?['email'], testEmail);
    expect(stored.data()?['uid'], account.user!.uid);
    expect(stored.data()?['iban'], '');
    final switchFinder = find.byType(SwitchListTile);
    await tester.ensureVisible(switchFinder);
    await tester.pumpAndSettle();
    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    await tester.widget<SplitMateApp>(find.byType(SplitMateApp)).state.save();
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    expect(prefs.getBool('splitmate.theme.dark'), true);
    await tester.pump(const Duration(seconds: 5));
    await binding.takeScreenshot('step3_02_cloud_profile_dark');
    expect(tester.takeException(), isNull);
    // Deliberately leave the session signed in for the separate process restart test.
  });
}
