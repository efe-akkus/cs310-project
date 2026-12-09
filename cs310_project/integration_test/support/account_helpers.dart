import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cs310_project/firebase_options.dart';
import 'package:cs310_project/main.dart';
import 'package:cs310_project/services/firebase_account_service.dart';
import 'package:cs310_project/state/account_state.dart';
import 'package:cs310_project/state/app_state.dart';

const testEmail = String.fromEnvironment('STEP3_TEST_EMAIL');
const testPassword = String.fromEnvironment('STEP3_TEST_PASSWORD');

Future<AccountState> launchAccount(WidgetTester tester) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  final preferences = await SharedPreferences.getInstance();
  final account = AccountState(
    auth: FirebaseAuthService(FirebaseAuth.instance),
    repository: FirestoreProfileRepository(FirebaseFirestore.instance),
  );
  await tester.pumpWidget(
    SplitMateApp(state: AppState.authenticated(preferences), account: account),
  );
  return account;
}

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
  }
  fail('Expected screen did not appear: $finder');
}

Future<void> tapLabel(WidgetTester tester, String label) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump(const Duration(milliseconds: 200));
  final finder = find
      .ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      )
      .last;
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}
