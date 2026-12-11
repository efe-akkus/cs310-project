import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/screens/expense_screens.dart';
import 'package:cs310_project/state/app_state.dart';

void main() {
  for (final editing in [false, true]) {
    testWidgets(
      '${editing ? "Edit" : "Add"} expense confirms before saving through Provider',
      (tester) async {
        final app = AppState()..signIn(efeId);
        addTearDown(app.dispose);
        final group = app.findCode('TRIP-7K2M')!;
        final original = editing ? group.expenses.first : null;
        final count = group.expenses.length;
        await tester.pumpWidget(
          AppScope(
            state: app,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ExpenseForm(group: group, expense: original),
                      ),
                    ),
                    child: const Text('Open expense'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open expense'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField).at(0),
          'Provider regression',
        );
        await tester.enterText(find.byType(TextFormField).at(1), '12.34');
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Save expense'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save expense'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(group.expenses.length, count);
        expect(
          group.expenses.where((e) => e.description == 'Provider regression'),
          isEmpty,
        );
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Save expense'),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(ExpenseForm), findsNothing);
        final saved = group.expenses.singleWhere(
          (e) => e.description == 'Provider regression',
        );
        expect(saved.cents, 1234);
        expect(group.expenses.length, count + (editing ? 0 : 1));
        if (editing) expect(saved.id, original!.id);
      },
    );
  }
}
