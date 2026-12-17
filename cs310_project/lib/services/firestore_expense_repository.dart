import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/ledger.dart';
import 'expense_service.dart';

/// A short message for the user instead of a Firebase error.
String expenseErrorMessage(Object error) {
  if (error is ExpenseFailure) return error.message;
  if (error is TimeoutException) {
    return 'The connection is taking too long. Please try again.';
  }
  if (error is FirebaseException) {
    if (kDebugMode) debugPrint('Firestore expense error code: ${error.code}');
    if (error.code == 'permission-denied') {
      return 'You do not have permission to do this.';
    }
    if (error.code == 'not-found') {
      return 'This expense was already deleted.';
    }
    if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
      return 'Could not connect. Check your internet connection and try again.';
    }
    return 'Expenses could not be loaded or saved. Please try again.';
  }
  return 'Something went wrong. Please try again.';
}

/// groups/{groupId}/expenses/{expenseId}
/// groups/{groupId}/settlements/{settlementId}
///
/// Amounts are whole cents (int). Balances are never stored: they are
/// calculated from these two collections, so edits and deletes stay correct.
class FirestoreExpenseRepository implements ExpenseRepository {
  final FirebaseFirestore firestore;
  FirestoreExpenseRepository(this.firestore);

  // Writes wait for the server. Without internet they fail after this time
  // instead of showing a success that was never saved.
  static const timeout = Duration(seconds: 15);

  CollectionReference<Map<String, dynamic>> _expenses(String groupId) =>
      firestore.collection('groups').doc(groupId).collection('expenses');

  CollectionReference<Map<String, dynamic>> _settlements(String groupId) =>
      firestore.collection('groups').doc(groupId).collection('settlements');

  @override
  Stream<List<Expense>> watchExpenses(String groupId) {
    return _expenses(groupId)
        .orderBy('date', descending: true)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              ?expenseFromFirestore(doc.id, doc.data()),
          ],
        );
  }

  @override
  Stream<List<Settlement>> watchSettlements(String groupId) {
    return _settlements(groupId)
        .orderBy('createdAt')
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs)
              ?settlementFromFirestore(doc.id, doc.data()),
          ],
        );
  }

  @override
  Future<void> addExpense(String groupId, Expense expense) {
    return _expenses(groupId)
        .doc(expense.id)
        .set({
          ...expenseFields(expense),
          'creatorId': expense.creator,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        })
        .timeout(timeout);
  }

  @override
  Future<void> updateExpense(String groupId, Expense expense) {
    // creatorId and createdAt are not sent, so they cannot change.
    return _expenses(groupId)
        .doc(expense.id)
        .update({
          ...expenseFields(expense),
          'updatedAt': FieldValue.serverTimestamp(),
        })
        .timeout(timeout);
  }

  @override
  Future<void> deleteExpense(String groupId, String expenseId) {
    return _expenses(groupId).doc(expenseId).delete().timeout(timeout);
  }

  @override
  Future<void> addSettlement(String groupId, Settlement settlement) {
    return _settlements(groupId)
        .doc(settlement.id)
        .set({
          'fromId': settlement.from,
          'toId': settlement.to,
          'cents': settlement.cents,
          'createdAt': FieldValue.serverTimestamp(),
        })
        .timeout(timeout);
  }
}

/// The fields of an expense that its creator can change.
Map<String, dynamic> expenseFields(Expense e) => {
  'description': e.description,
  'payerId': e.payer,
  'cents': e.cents,
  // Only the day matters. Noon avoids a different day in other time zones.
  'date': Timestamp.fromDate(
    DateTime.utc(e.date.year, e.date.month, e.date.day, 12),
  ),
  'participantIds': e.participants,
  'location': e.location == null
      ? null
      : {
          'label': e.location!.label,
          'lat': e.location!.latitude,
          'lng': e.location!.longitude,
        },
};

/// Reads one expense document. A broken document returns null and is skipped,
/// so one bad record cannot break the whole group screen.
Expense? expenseFromFirestore(String id, Map<String, dynamic>? j) {
  if (j == null) return null;
  final creator = j['creatorId'], payer = j['payerId'];
  final description = j['description'], cents = j['cents'];
  final date = j['date'], people = j['participantIds'];
  if (creator is! String ||
      payer is! String ||
      description is! String ||
      cents is! int ||
      cents <= 0 ||
      date is! Timestamp ||
      people is! List ||
      people.isEmpty ||
      people.any((p) => p is! String)) {
    return null;
  }
  final day = date.toDate().toUtc();
  return Expense(
    id: id,
    creator: creator,
    description: description,
    payer: payer,
    cents: cents,
    date: DateTime(day.year, day.month, day.day),
    participants: List<String>.from(people),
    location: _locationFromFirestore(j['location']),
  );
}

ExpenseLocation? _locationFromFirestore(Object? raw) {
  if (raw is! Map) return null;
  final label = raw['label'], lat = raw['lat'], lng = raw['lng'];
  if (label is! String || lat is! num || lng is! num) return null;
  return ExpenseLocation(label, lat.toDouble(), lng.toDouble());
}

Settlement? settlementFromFirestore(String id, Map<String, dynamic>? j) {
  if (j == null) return null;
  final from = j['fromId'], to = j['toId'], cents = j['cents'];
  if (from is! String || to is! String || cents is! int || cents <= 0) {
    return null;
  }
  return Settlement(id, from, to, cents);
}
