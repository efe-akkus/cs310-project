// Tests for Yunus's Step 3 part: expenses, balances, repayments and
// expense locations stored through the cloud repository.
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/models/group_data.dart';
import 'package:cs310_project/models/ledger.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/services/expense_service.dart';
import 'package:cs310_project/services/firestore_expense_repository.dart';
import 'package:cs310_project/services/group_service.dart';
import 'package:cs310_project/state/app_state.dart';

const a = 'uid-a', b = 'uid-b', c = 'uid-c';

/// One group with three members, served like Firestore would.
class FakeGroups implements GroupRepository {
  final groups = StreamController<List<GroupData>>.broadcast();
  final GroupData group = const GroupData(
    id: 'g1',
    name: 'Trip',
    currency: 'TRY',
    ownerId: a,
    inviteCode: 'SM-ABCDEF',
    members: {
      a: MemberInfo(name: 'Ali Kaya'),
      b: MemberInfo(name: 'Berk Demir', iban: 'TR000000000000000000000000'),
      c: MemberInfo(name: 'Can Ak'),
    },
  );
  @override
  Stream<List<GroupData>> watchMyGroups(String uid) => groups.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Keeps expenses in memory and sends the new list after every write,
/// the same way Firestore snapshots do.
class FakeExpenses implements ExpenseRepository {
  final expenses = <String, Expense>{};
  final settlements = <Settlement>[];
  final _expenseEvents = StreamController<List<Expense>>.broadcast();
  final _settlementEvents = StreamController<List<Settlement>>.broadcast();
  Object? failWith;
  final watched = <String>[];

  void _emit() {
    _expenseEvents.add(expenses.values.toList());
    _settlementEvents.add(List.of(settlements));
  }

  void failLoading(Object error) => _expenseEvents.addError(error);

  Future<void> _write(void Function() change) async {
    if (failWith != null) throw failWith!;
    change();
    _emit();
  }

  @override
  Stream<List<Expense>> watchExpenses(String groupId) {
    watched.add(groupId);
    return _expenseEvents.stream;
  }

  @override
  Stream<List<Settlement>> watchSettlements(String groupId) =>
      _settlementEvents.stream;
  @override
  Future<void> addExpense(String groupId, Expense e) =>
      _write(() => expenses[e.id] = e);
  @override
  Future<void> updateExpense(String groupId, Expense e) =>
      _write(() => expenses[e.id] = e);
  @override
  Future<void> deleteExpense(String groupId, String id) =>
      _write(() => expenses.remove(id));
  @override
  Future<void> addSettlement(String groupId, Settlement s) =>
      _write(() => settlements.add(s));
}

Expense dinner({String creator = a, ExpenseLocation? location}) => Expense(
  id: 'e1',
  creator: creator,
  description: 'Dinner',
  payer: a,
  cents: 30000,
  date: DateTime(2026, 12, 1),
  participants: const [a, b, c],
  location: location,
);

Future<(AppState, FakeGroups, FakeExpenses)> signedIn(String uid) async {
  final groups = FakeGroups();
  final expenses = FakeExpenses();
  final app = AppState.authenticated(
    null,
    groupRepository: groups,
    expenseRepository: expenses,
  );
  app.applyAccount(
    AuthIdentity(uid: uid),
    UserProfile(uid: uid, email: '$uid@x.com', fullName: uid),
  );
  groups.groups.add([groups.group]);
  await pumpEvents();
  return (app, groups, expenses);
}

Future<void> pumpEvents() => Future<void>.delayed(Duration.zero);

void main() {
  test('each cloud group starts its own expense listener', () async {
    final (app, _, expenses) = await signedIn(a);
    expect(expenses.watched, ['g1']);
    expect(app.ledgerLoading('g1'), isTrue);
    expenses._emit();
    await pumpEvents();
    expect(app.ledgerLoading('g1'), isFalse);
  });

  test(
    'saved expense comes back from the cloud and updates balances',
    () async {
      final (app, _, expenses) = await signedIn(a);
      final g = app.myGroups.single;
      await app.upsertExpense(g, dinner());
      await pumpEvents();
      expect(expenses.expenses.keys, ['e1']);
      expect(g.expenses.single.description, 'Dinner');
      expect(g.balances, {a: 20000, b: -10000, c: -10000});
      expect(g.balances.values.reduce((x, y) => x + y), 0);
    },
  );

  test('editing and deleting go to the cloud', () async {
    final (app, _, expenses) = await signedIn(a);
    final g = app.myGroups.single;
    await app.upsertExpense(g, dinner());
    await pumpEvents();
    final changed = Expense(
      id: 'e1',
      creator: a,
      description: 'Dinner',
      payer: a,
      cents: 9000,
      date: DateTime(2026, 12, 1),
      participants: const [a, b, c],
    );
    await app.upsertExpense(g, changed);
    await pumpEvents();
    expect(expenses.expenses['e1']!.cents, 9000);
    expect(g.balances[b], -3000);
    await app.deleteExpense(g, g.expenses.single);
    await pumpEvents();
    expect(g.expenses, isEmpty);
    expect(g.balances.values.every((v) => v == 0), isTrue);
  });

  test(
    'only the creator can edit or delete, before anything is sent',
    () async {
      final (app, _, expenses) = await signedIn(b);
      final g = app.myGroups.single;
      expenses.expenses['e1'] = dinner(creator: a);
      expenses._emit();
      await pumpEvents();
      expect(() => app.deleteExpense(g, g.expenses.single), throwsStateError);
      expect(() => app.upsertExpense(g, dinner(creator: a)), throwsStateError);
      expect(expenses.expenses, hasLength(1));
    },
  );

  test('a recorded repayment is stored and lowers what I owe', () async {
    final (app, _, expenses) = await signedIn(b);
    final g = app.myGroups.single;
    expenses.expenses['e1'] = dinner(creator: a);
    expenses._emit();
    await pumpEvents();
    await app.settle(g, a, 4000);
    await pumpEvents();
    expect(expenses.settlements.single.from, b);
    expect(expenses.settlements.single.to, a);
    expect(g.balances[b], -6000);
    // More than the rest is refused without a write.
    expect(() => app.settle(g, a, 6001), throwsStateError);
    expect(expenses.settlements, hasLength(1));
  });

  test('a cloud error becomes a short message', () async {
    final (app, _, expenses) = await signedIn(a);
    final g = app.myGroups.single;
    expenses.failWith = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'permission-denied',
    );
    await expectLater(
      app.upsertExpense(g, dinner()),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'You do not have permission to do this.',
        ),
      ),
    );
  });

  test('a load error is shown and can be retried', () async {
    final (app, _, expenses) = await signedIn(a);
    expenses.failLoading(
      FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
    );
    await pumpEvents();
    expect(app.ledgerError('g1'), contains('internet'));
    app.retryLedger('g1');
    expect(app.ledgerError('g1'), isNull);
    expect(expenses.watched, ['g1', 'g1']);
  });

  test('signing out stops the listeners and clears the expenses', () async {
    final (app, _, expenses) = await signedIn(a);
    app.applyAccount(null, null);
    expenses.expenses['e1'] = dinner();
    expenses._emit();
    await pumpEvents();
    expect(app.myGroups, isEmpty);
  });

  group('Firestore documents', () {
    test('an expense with a map location survives a round trip', () {
      final e = dinner(
        location: const ExpenseLocation('Karaköy', 41.024, 28.977),
      );
      final json = {...expenseFields(e), 'creatorId': a};
      final back = expenseFromFirestore('e1', json)!;
      expect(back.description, 'Dinner');
      expect(back.cents, 30000);
      expect(back.date, DateTime(2026, 12, 1));
      expect(back.participants, [a, b, c]);
      expect(back.location!.label, 'Karaköy');
      expect(back.location!.latitude, 41.024);
      expect(back.location!.longitude, 28.977);
    });

    test('an expense without a location stores null', () {
      expect(expenseFields(dinner())['location'], isNull);
      final back = expenseFromFirestore('e1', {
        ...expenseFields(dinner()),
        'creatorId': a,
      })!;
      expect(back.location, isNull);
    });

    test('broken documents are skipped instead of crashing', () {
      expect(expenseFromFirestore('x', null), isNull);
      expect(
        expenseFromFirestore('x', {
          ...expenseFields(dinner()),
          'creatorId': a,
          'cents': '300',
        }),
        isNull,
      );
      expect(
        expenseFromFirestore('x', {
          ...expenseFields(dinner()),
          'creatorId': a,
          'participantIds': [],
        }),
        isNull,
      );
      expect(settlementFromFirestore('s', {'fromId': b, 'toId': a}), isNull);
      expect(
        settlementFromFirestore('s', {
          'fromId': b,
          'toId': a,
          'cents': 500,
        })!.cents,
        500,
      );
    });
  });

  test('balances stay zero-sum when a record names a former member', () {
    final g = ExpenseGroup(
      id: 'g',
      name: 'G',
      currency: 'TRY',
      owner: a,
      code: 'SM-ABCDEF',
      members: {a: 'Ali', b: 'Berk'},
      expenses: [
        Expense(
          id: 'e',
          creator: a,
          description: 'Taxi',
          payer: a,
          cents: 300,
          date: DateTime(2026, 12, 1),
          participants: const [a, b, c],
        ),
      ],
    );
    expect(g.balances.values.reduce((x, y) => x + y), 0);
    expect(memberName(g, c), 'Former member');
  });
}
