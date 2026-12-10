import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cs310_project/main.dart';
import 'package:cs310_project/services/account_service.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/state/account_state.dart';
import 'package:cs310_project/state/app_state.dart';
import 'support/account_fakes.dart';

void main() {
  const user = AuthIdentity(
    uid: 'uid-a',
    email: 'a@example.com',
    displayName: 'Efe',
  );
  late FakeAuthService auth;
  late FakeProfileRepository repository;
  late AccountState account;
  late AppState app;
  Future<void> launch(WidgetTester tester, {bool signedIn = true}) async {
    auth = FakeAuthService(signedIn ? user : null);
    repository = FakeProfileRepository();
    account = AccountState(
      auth: auth,
      repository: repository,
      photoPicker: FakeProfilePhotoPicker(),
    );
    app = AppState.authenticated(null);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      account.dispose();
      app.dispose();
      await auth.close();
      await repository.close();
    });
    await tester.pumpWidget(SplitMateApp(state: app, account: account));
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find
        .ancestor(
          of: find.text(text),
          matching: find.byWidgetPredicate(
            (widget) => widget is ButtonStyleButton,
          ),
        )
        .last;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Cloud login starts empty, displays Firebase failure and stays signed out',
    (tester) async {
      await launch(tester, signedIn: false);
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).first)
            .controller!
            .text,
        isEmpty,
      );
      auth.failure = FirebaseAuthException(code: 'invalid-credential');
      await tester.enterText(find.byType(TextFormField).first, user.email);
      await tester.enterText(find.byType(TextFormField).last, 'wrongpass123');
      await tapText(tester, 'Log in');
      expect(find.text('The email or password is incorrect.'), findsOneWidget);
      expect(find.text('Your groups'), findsNothing);
    },
  );
  testWidgets(
    'External sign-out removes profile, modal and all protected back routes',
    (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('My profile'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Edit profile');
      expect(find.text('Save profile'), findsOneWidget);
      auth.emit(null);
      await tester.pumpAndSettle();
      expect(find.text('Log in'), findsOneWidget);
      expect(find.text('Save profile'), findsNothing);
      expect(find.text('My profile'), findsNothing);
      expect(app.groups, isEmpty);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      expect(navigator.canPop(), false);
    },
  );
  testWidgets(
    'Invalid IBAN is inline and cancel discards unsaved profile changes',
    (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('My profile'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Edit profile');
      await tester.enterText(find.byType(TextFormField).first, 'Unsaved name');
      await tester.enterText(find.byType(TextFormField).last, 'TR00');
      await tapText(tester, 'Save profile');
      expect(
        find.text('Enter a valid IBAN, or leave it blank.'),
        findsOneWidget,
      );
      expect(repository.writes, 0);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.ensureVisible(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(account.profile?.fullName, 'Efe');
      expect(find.text('Unsaved name'), findsNothing);
    },
  );
  testWidgets(
    'Registration preserves all form values while creating a real-account session',
    (tester) async {
      await launch(tester, signedIn: false);
      await tapText(tester, 'New here? Create an account');
      await tester.enterText(
        find.byKey(const ValueKey('auth_name')),
        'Efe Registered',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_email')),
        user.email,
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth_password')),
        'password123',
      );
      await tapText(tester, 'Create account');
      await tapText(tester, 'Create account');
      expect(auth.signInCalls, 1);
      expect(find.text('Your groups'), findsOneWidget);
      expect(account.profile?.fullName, 'Efe Registered');
      expect(account.profile?.email, user.email);
      expect(repository.data[user.uid]?.fullName, 'Efe Registered');
    },
  );
  testWidgets(
    'Failed cloud save leaves editor open with entered values and a retry message',
    (tester) async {
      await launch(tester);
      repository.writeFailure = const AccountFailure(
        'Could not save. Please retry.',
      );
      await tester.tap(find.byTooltip('My profile'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Edit profile');
      await tester.enterText(find.byType(TextFormField).first, 'Keep my edit');
      await tapText(tester, 'Save profile');
      await tapText(tester, 'Save profile');
      expect(find.text('Could not save. Please retry.'), findsOneWidget);
      expect(find.text('Keep my edit'), findsOneWidget);
      expect(find.text('Save profile'), findsOneWidget);
      expect(account.profile?.fullName, 'Efe');
      expect(find.text('Profile updated.'), findsNothing);
    },
  );
}
