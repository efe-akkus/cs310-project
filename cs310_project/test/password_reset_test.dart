import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/main.dart';
import 'package:cs310_project/state/account_state.dart';
import 'package:cs310_project/state/app_state.dart';
import 'support/account_fakes.dart';
import 'package:cs310_project/services/firebase_account_service.dart';

void main() {
  late FakeAuthService auth;
  late FakeProfileRepository repository;
  late AccountState state;
  setUp(() {
    auth = FakeAuthService();
    repository = FakeProfileRepository();
    state = AccountState(auth: auth, repository: repository);
  });
  tearDown(() async {
    state.dispose();
    await auth.close();
    await repository.close();
  });

  test(
    'Firebase reset trims email, hides unknown accounts and reports network errors',
    () async {
      final firebase = ResetFirebaseAuth();
      final service = FirebaseAuthService(firebase);
      await service.sendPasswordReset('  efe@example.com  ');
      expect(firebase.email, 'efe@example.com');
      firebase.failure = FirebaseAuthException(code: 'user-not-found');
      await service.sendPasswordReset('unknown@example.com');
      firebase.failure = FirebaseAuthException(code: 'network-request-failed');
      await expectLater(
        service.sendPasswordReset('efe@example.com'),
        throwsA(isA<FirebaseAuthException>()),
      );
    },
  );

  test('Reset trims email without creating a session or profile', () async {
    await settleAccount();
    expect(await state.sendPasswordReset('  efe@example.com  '), true);
    expect(auth.resetEmail, 'efe@example.com');
    expect(state.user, isNull);
    expect(state.profile, isNull);
    expect(repository.data, isEmpty);
    expect(auth.signInCalls, 0);
  });
  test('Invalid email never sends a reset request', () async {
    expect(await state.sendPasswordReset('invalid'), false);
    expect(auth.resetCalls, 0);
    expect(state.resetError, 'Enter a valid email address.');
  });
  test(
    'Pending reset blocks duplicates and releases loading after failure for retry',
    () async {
      auth.operation = Completer<void>();
      auth.failure = FirebaseAuthException(code: 'network-request-failed');
      final pending = state.sendPasswordReset('efe@example.com');
      expect(state.resettingPassword, true);
      expect(await state.sendPasswordReset('other@example.com'), false);
      expect(await state.signIn('efe@example.com', 'password123'), false);
      expect(auth.resetCalls, 1);
      auth.operation!.complete();
      expect(await pending, false);
      expect(state.resettingPassword, false);
      expect(state.resetError, contains('Check your internet connection'));
      auth.failure = null;
      expect(await state.sendPasswordReset('efe@example.com'), true);
      expect(state.resetError, isNull);
    },
  );

  test('A password reset cannot interrupt an in-flight login', () async {
    await settleAccount();
    auth.operation = Completer<void>();
    final login = state.signIn('efe@example.com', 'test-password-123');
    expect(state.busy, true);
    expect(auth.signInCalls, 1);

    expect(await state.sendPasswordReset('efe@example.com'), false);
    expect(auth.resetCalls, 0);
    expect(state.resettingPassword, false);
    expect(state.resetError, isNull);
    expect(state.busy, true);

    auth.operation!.complete();
    expect(await login, true);
    await settleAccount();
    expect(state.busy, false);
    expect(state.user?.email, 'efe@example.com');
    expect(state.profile?.uid, state.user?.uid);
    expect(auth.resetCalls, 0);
  });

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.scrollUntilVisible(
      find.text(label),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> launch(WidgetTester tester) async {
    final app = AppState.authenticated(null);
    addTearDown(app.dispose);
    await tester.pumpWidget(SplitMateApp(state: app, account: state));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('auth_email')),
      'efe@example.com',
    );
    await tap(tester, 'Forgot password?');
  }

  testWidgets(
    'Login email is prefilled; success returns to login without signing in',
    (tester) async {
      await launch(tester);
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('reset_email')))
            .controller!
            .text,
        'efe@example.com',
      );
      await tap(tester, 'Send reset link');
      expect(find.text('Check your inbox'), findsOneWidget);
      expect(find.textContaining('If an account exists'), findsOneWidget);
      expect(auth.resetCalls, 1);
      expect(auth.current, isNull);
      await tap(tester, 'Back to log in');
      expect(find.text('Welcome back.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Reset validates only email, retains input on error and supports retry',
    (tester) async {
      await launch(tester);
      await tester.enterText(find.byKey(const ValueKey('reset_email')), 'bad');
      await tap(tester, 'Send reset link');
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(auth.resetCalls, 0);
      await tester.enterText(
        find.byKey(const ValueKey('reset_email')),
        'efe@example.com',
      );
      auth.failure = FirebaseAuthException(code: 'too-many-requests');
      await tap(tester, 'Send reset link');
      expect(
        find.text('Too many attempts. Please wait and try again.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const ValueKey('reset_email')))
            .controller!
            .text,
        'efe@example.com',
      );
      auth.failure = null;
      await tap(tester, 'Send reset link');
      expect(find.text('Check your inbox'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}

class ResetFirebaseAuth extends Fake implements FirebaseAuth {
  String? email;
  FirebaseAuthException? failure;
  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    ActionCodeSettings? actionCodeSettings,
  }) async {
    this.email = email;
    if (failure != null) throw failure!;
  }
}
