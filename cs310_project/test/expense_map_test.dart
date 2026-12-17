// Group map with all expense pins, and the live expense details sheet.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/models/ledger.dart';
import 'package:cs310_project/screens/expense_map_screen.dart';
import 'package:cs310_project/screens/expense_screens.dart';
import 'package:cs310_project/state/app_state.dart';
import 'package:cs310_project/widgets/common.dart';

Future<void> show(WidgetTester tester, AppState app, Widget home) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppScope(
      state: app,
      child: MaterialApp(home: home),
    ),
  );
  await tester.pump();
}

Expense coffee(ExpenseGroup g) =>
    g.expenses.firstWhere((e) => e.description == 'Coffee stop');

void main() {
  test('only expenses with a place go on the map, newest first', () {
    final app = AppState()..signIn(efeId);
    final g = app.findCode('TRIP-7K2M')!;
    expect(expensesWithPlace(g).map((e) => e.description), ['Dinner together']);
    app.upsertExpense(
      g,
      Expense(
        id: 'museum',
        creator: efeId,
        description: 'Museum',
        payer: efeId,
        cents: 6000,
        date: DateTime(2026, 11, 20),
        participants: const [efeId, emirId],
        location: const ExpenseLocation('Galata', 41.0256, 28.9741),
      ),
    );
    expect(expensesWithPlace(g).map((e) => e.description), [
      'Museum',
      'Dinner together',
    ]);
  });

  testWidgets('map screen lists every place and opens its expense', (
    tester,
  ) async {
    final app = AppState()..signIn(efeId);
    final g = app.findCode('TRIP-7K2M')!;
    await show(tester, app, ExpenseMapScreen(group: g));
    expect(find.byKey(const ValueKey('pin-dinner')), findsOneWidget);
    expect(find.text('Karaköy, Istanbul · 18/11/2026'), findsOneWidget);
    await tester.tap(find.text('Karaköy, Istanbul · 18/11/2026'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Expense details'), findsOneWidget);
  });

  testWidgets('map screen without places shows a hint', (tester) async {
    final app = AppState()..signIn(efeId);
    final g = app.findCode('FLAT-8P3Q')!;
    await show(tester, app, ExpenseMapScreen(group: g));
    expect(find.text('No places yet'), findsOneWidget);
  });

  testWidgets('details sheet shows changes and deletion while it is open', (
    tester,
  ) async {
    final app = AppState()..signIn(emirId);
    final g = app.findCode('TRIP-7K2M')!;
    final original = coffee(g);
    await show(
      tester,
      app,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () =>
                openSheet(context, ExpenseDetails(group: g, expense: original)),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('TRY 150.00'), findsOneWidget);

    // Someone edits it (here the creator, through the same state).
    app.upsertExpense(
      g,
      Expense(
        id: original.id,
        creator: original.creator,
        description: 'Coffee and cake',
        payer: original.payer,
        cents: 21000,
        date: original.date,
        participants: original.participants,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Coffee and cake'), findsOneWidget);
    expect(find.text('TRY 210.00'), findsOneWidget);

    app.deleteExpense(g, currentExpense(g, original.id)!);
    await tester.pumpAndSettle();
    expect(find.text('This expense was deleted.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text('This expense was deleted.'), findsNothing);
  });
}
