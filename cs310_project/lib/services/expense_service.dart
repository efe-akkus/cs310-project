import '../models/ledger.dart';

class ExpenseFailure implements Exception {
  final String message;
  const ExpenseFailure(this.message);
  @override
  String toString() => message;
}

/// Expenses and recorded repayments of one group, in the cloud.
/// Screens never call Firebase directly; they go through AppState.
abstract interface class ExpenseRepository {
  /// All expenses of the group, newest first. A new list on every change.
  Stream<List<Expense>> watchExpenses(String groupId);

  /// All recorded repayments of the group. A new list on every change.
  Stream<List<Settlement>> watchSettlements(String groupId);

  /// Saves a new expense. Its id becomes the document id.
  Future<void> addExpense(String groupId, Expense expense);

  /// Changes an expense. Only its creator may do this.
  Future<void> updateExpense(String groupId, Expense expense);

  /// Deletes an expense. Only its creator may do this.
  Future<void> deleteExpense(String groupId, String expenseId);

  /// Records money that was already paid outside the app.
  Future<void> addSettlement(String groupId, Settlement settlement);
}
