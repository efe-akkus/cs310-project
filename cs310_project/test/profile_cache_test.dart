import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/main.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/services/firebase_account_service.dart';
import 'package:cs310_project/state/account_state.dart';
import 'package:cs310_project/state/app_state.dart';
import 'support/account_fakes.dart';

const identity = AuthIdentity(uid: 'account-a', email: 'a@example.com');
const saved = UserProfile(
  uid: 'account-a',
  email: 'a@example.com',
  fullName: 'Saved name',
  fromCache: true,
);

void main() {
  test(
    'An authenticated cached profile opens without a server transaction',
    () async {
      final db = CacheDatabase()..cached = saved.toJson();
      final profile = await FirestoreProfileRepository.withStore(
        db,
      ).ensureProfile(identity);
      expect(profile.uid, identity.uid);
      expect(profile.fullName, 'Saved name');
      expect(profile.fromCache, true);
      expect(db.requestedUid, 'account-a');
      expect(db.transactions, 0);
      expect(profile.toJson().containsKey('fromCache'), false);
    },
  );
  test(
    'Cache miss and malformed or foreign cached identity use server path',
    () async {
      for (final data in [
        null,
        <String, dynamic>{},
        {'email': 'other@example.com', 'fullName': 'Other'},
      ]) {
        final db = CacheDatabase()..cached = data;
        final profile = await FirestoreProfileRepository.withStore(
          db,
        ).ensureProfile(identity);
        expect(db.transactions, 1);
        expect(profile.email, identity.email);
        expect(profile.fromCache, false);
      }
    },
  );
  test(
    'An unavailable cache is a miss but permission errors are not suppressed',
    () async {
      final db = CacheDatabase()
        ..cacheError = FirebaseException(
          plugin: 'cloud_firestore',
          code: 'unavailable',
        );
      await FirestoreProfileRepository.withStore(db).ensureProfile(identity);
      expect(db.transactions, 1);
      db.cacheError = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
      await expectLater(
        FirestoreProfileRepository.withStore(db).ensureProfile(identity),
        throwsA(isA<FirebaseException>()),
      );
      expect(db.transactions, 1);
    },
  );
  test(
    'Metadata-only server refresh clears cached provenance without changing user fields',
    () async {
      final db = CacheDatabase();
      final values = <UserProfile?>[];
      final subscription = FirestoreProfileRepository.withStore(
        db,
      ).watch(identity.uid).listen(values.add);
      db.events.add(ProfileDocument(saved.toJson(), fromCache: true));
      db.events.add(ProfileDocument(saved.toJson(), fromCache: false));
      await settleAccount();
      expect(values.map((p) => p!.fromCache), [true, false]);
      expect(values.first!.toJson(), values.last!.toJson());
      await subscription.cancel();
      await db.events.close();
    },
  );

  Future<(FakeAuthService, FakeProfileRepository, AccountState, AppState)>
  launch(WidgetTester tester, {required bool cached}) async {
    final auth = FakeAuthService(identity);
    final repository = FakeProfileRepository();
    repository.data[identity.uid] = UserProfile(
      uid: identity.uid,
      email: identity.email,
      fullName: 'Saved name',
      fromCache: cached,
    );
    final account = AccountState(auth: auth, repository: repository);
    final app = AppState.authenticated(null);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      account.dispose();
      app.dispose();
      await auth.close();
      await repository.close();
    });
    await tester.pumpWidget(SplitMateApp(state: app, account: account));
    await tester.pumpAndSettle();
    return (auth, repository, account, app);
  }

  testWidgets(
    'Restored cached account reaches groups and shows a profile freshness notice until refresh',
    (tester) async {
      final (_, repository, _, _) = await launch(tester, cached: true);
      expect(find.text('Your groups'), findsOneWidget);
      await tester.tap(find.byTooltip('My profile'));
      await tester.pumpAndSettle();
      expect(find.text('Showing saved profile'), findsOneWidget);
      expect(find.text('Saved name'), findsOneWidget);
      repository.publish(
        const UserProfile(
          uid: 'account-a',
          email: 'a@example.com',
          fullName: 'Server name',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Showing saved profile'), findsNothing);
      expect(find.text('Server name'), findsOneWidget);
    },
  );
  testWidgets(
    'Signing out of a cached profile clears protected data before another account',
    (tester) async {
      final (auth, repository, account, app) = await launch(
        tester,
        cached: true,
      );
      await tester.tap(find.byTooltip('My profile'));
      await tester.pumpAndSettle();
      auth.emit(null);
      await tester.pumpAndSettle();
      expect(find.text('Log in'), findsOneWidget);
      expect(find.text('Saved name'), findsNothing);
      expect(account.profile, isNull);
      expect(app.profiles, isEmpty);
      repository.data['account-b'] = const UserProfile(
        uid: 'account-b',
        email: 'b@example.com',
        fullName: 'Second account',
      );
      auth.emit(const AuthIdentity(uid: 'account-b', email: 'b@example.com'));
      await tester.pumpAndSettle();
      expect(account.profile!.fullName, 'Second account');
      expect(app.profiles.containsKey('account-a'), false);
    },
  );
}

class CacheDatabase implements ProfileDocumentStore {
  Map<String, dynamic>? cached;
  Object? cacheError;
  String? requestedUid;
  int transactions = 0;
  final events = StreamController<ProfileDocument>.broadcast();
  @override
  Future<Map<String, dynamic>?> readCache(String uid) async {
    requestedUid = uid;
    if (cacheError != null) throw cacheError!;
    return cached;
  }

  @override
  Future<UserProfile> ensureRemote(
    AuthIdentity identity, {
    String? name,
  }) async {
    transactions++;
    return UserProfile(
      uid: identity.uid,
      email: identity.email,
      fullName: 'Server name',
    );
  }

  @override
  Stream<ProfileDocument> watch(String uid) => events.stream;
  @override
  Future<void> update(UserProfile profile) async {}
}
