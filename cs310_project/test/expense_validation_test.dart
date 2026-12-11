import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/models/ledger.dart';
import 'package:cs310_project/state/app_state.dart';

void main() {
  test(
    'An expense update with a non-member preserves the expense and balances',
    () {
      final app = AppState()..signIn(efeId);
      addTearDown(app.dispose);
      final group = app.findCode('TRIP-7K2M')!;
      final original = Expense(
        id: 'membership-validation',
        creator: efeId,
        description: 'Shared dinner',
        payer: efeId,
        cents: 12000,
        date: DateTime(2026, 12, 11),
        participants: [efeId, emirId],
      );
      app.upsertExpense(group, original);
      final expensesBefore = List<Expense>.of(group.expenses);
      final balancesBefore = Map<String, int>.of(group.balances);
      final totalBefore = group.total;

      expect(
        () => app.upsertExpense(
          group,
          Expense(
            id: original.id,
            creator: original.creator,
            description: 'Invalid updated dinner',
            payer: efeId,
            cents: 24000,
            date: original.date,
            participants: [efeId, 'outsider@example.com'],
          ),
        ),
        throwsStateError,
      );
      expect(group.expenses, orderedEquals(expensesBefore));
      expect(
        group.expenses.singleWhere((e) => e.id == original.id),
        same(original),
      );
      expect(group.balances, balancesBefore);
      expect(group.total, totalBefore);
    },
  );
}
