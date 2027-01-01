import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> waitUntil(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 150; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (ready()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
  }
  fail('Expected profile state did not arrive within the bounded wait.');
}

Future<void> settleProfileScreen(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}
