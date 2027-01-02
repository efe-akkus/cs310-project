import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/main.dart';
import 'package:cs310_project/state/account_state.dart';
import 'package:cs310_project/state/app_state.dart';
import 'account_fakes.dart';

class SlowAccountHarness {
  final auth = FakeAuthService();
  final repository = FakeProfileRepository();
  late final AccountState account;
  AppState? app;
  bool disposed = false;
  SlowAccountHarness({Duration timeout = const Duration(milliseconds: 20)}) {
    account = AccountState(
      auth: auth,
      repository: repository,
      requestTimeout: timeout,
    );
  }
  Completer<void> hold() => auth.operation = Completer<void>();
  void dispose() {
    if (!disposed) account.dispose();
    disposed = true;
  }

  Future<void> close([WidgetTester? tester]) async {
    if (tester != null) await tester.pumpWidget(const SizedBox());
    dispose();
    app?.dispose();
    await auth.close();
    await repository.close();
  }

  Future<void> launch(WidgetTester tester) async {
    app = AppState.authenticated(null);
    await tester.pumpWidget(SplitMateApp(state: app!, account: account));
    await tester.pumpAndSettle();
  }
}

Future<void> tapAccountButton(
  WidgetTester tester,
  String label, {
  bool settle = true,
}) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  final finder = find
      .ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate(
          (widget) => widget is ButtonStyleButton,
        ),
      )
      .last;
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  await tester.tap(finder);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}
