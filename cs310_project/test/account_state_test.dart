import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/services/account_service.dart';
import 'package:cs310_project/services/firebase_account_service.dart';
import 'package:cs310_project/state/account_state.dart';
import 'package:cs310_project/state/app_state.dart';
import 'support/account_fakes.dart';

void main() {
  const user = AuthIdentity(uid: 'uid-a', email: 'a@example.com');
  late FakeAuthService auth;
  late FakeProfileRepository repository;
  late AccountState state;
  void create([AuthIdentity? initial]) {
    auth = FakeAuthService(initial);
    repository = FakeProfileRepository();
    state = AccountState(auth: auth, repository: repository);
    addTearDown(() async {
      state.dispose();
      await auth.close();
      await repository.close();
    });
  }

  test(
    'Profile JSON tolerates missing, null and wrong-type optional fields',
    () {
      final profile = UserProfile.fromJson('path-uid', {
        'uid': 'untrusted',
        'fullName': null,
        'photoUrl': 42,
        'iban': null,
      });
      expect(profile.uid, 'path-uid');
      expect(profile.email, '');
      expect(profile.fullName, '');
      expect(profile.photoUrl, '');
      expect(profile.iban, '');
      expect(UserProfile.fromJson('a', null).fullName, '');
    },
  );
  test(
    'Profile round-trip and edits preserve owner and normalize optional fields',
    () {
      final profile = UserProfile.forIdentity(user, name: 'Efe').edit(
        name: '  Efe Akkuş  ',
        iban: 'tr33 0006 1005 1978 6457 8413 26',
        photo: ' https://example.com/photo.png ',
      );
      expect(profile.uid, user.uid);
      expect(profile.fullName, 'Efe Akkuş');
      expect(profile.iban, 'TR330006100519786457841326');
      expect(profile.photoUrl, 'https://example.com/photo.png');
      expect(
        UserProfile.fromJson(user.uid, profile.toJson()).toJson(),
        profile.toJson(),
      );
    },
  );
  test(
    'Restored Firebase identity loads its profile without another login',
    () async {
      create(user);
      expect(state.restoringSession, true);
      await settleAccount();
      expect(state.user?.uid, user.uid);
      expect(state.profile?.email, user.email);
      expect(state.restoringSession, false);
      expect(state.profileLoading, false);
    },
  );
  test(
    'Registration creates profile with submitted name through the repository',
    () async {
      create();
      await settleAccount();
      expect(
        await state.register(' Efe Akkuş ', user.email, 'password123'),
        true,
      );
      await settleAccount();
      expect(repository.data[user.uid]?.fullName, 'Efe Akkuş');
      expect(state.profile?.uid, user.uid);
    },
  );
  test(
    'Failed profile creation can be retried without creating a second account',
    () async {
      create();
      await settleAccount();
      repository.loadFailure = const AccountFailure('Profile unavailable.');
      await state.register('Efe', user.email, 'password123');
      await settleAccount();
      expect(state.user?.uid, user.uid);
      expect(state.profile, isNull);
      expect(state.profileError, 'Profile unavailable.');
      repository.loadFailure = null;
      await state.retryProfile();
      await settleAccount();
      expect(state.profile?.fullName, 'Efe');
      expect(auth.signInCalls, 1);
    },
  );
  test(
    'Wrong credentials are displayed and simultaneous login is prevented',
    () async {
      create();
      await settleAccount();
      auth.operation = Completer<void>();
      auth.failure = FirebaseAuthException(code: 'invalid-credential');
      final first = state.signIn(user.email, 'incorrect');
      expect(state.busy, true);
      expect(await state.signIn(user.email, 'incorrect'), false);
      expect(auth.signInCalls, 1);
      auth.operation!.complete();
      expect(await first, false);
      expect(state.busy, false);
      expect(state.authError, 'The email or password is incorrect.');
      expect(state.user, isNull);
    },
  );
  test('Profile load shows loading and then a recoverable error', () async {
    create();
    await settleAccount();
    repository.pendingLoad = Completer<void>();
    repository.loadFailure = const AccountFailure('Offline.');
    auth.emit(user);
    await settleAccount();
    expect(state.profileLoading, true);
    repository.pendingLoad!.complete();
    await settleAccount();
    expect(state.profileLoading, false);
    expect(state.profileError, 'Offline.');
    expect(state.profile, isNull);
  });
  test(
    'Failed save keeps confirmed profile and form error; retry can succeed',
    () async {
      create(user);
      await settleAccount();
      final old = state.profile;
      repository.writeFailure = const AccountFailure('Could not save.');
      expect(await state.updateProfile('New name', '', ''), false);
      expect(state.profile, old);
      expect(state.saveError, 'Could not save.');
      repository.writeFailure = null;
      expect(await state.updateProfile('New name', '', ''), true);
      await settleAccount();
      expect(state.profile?.fullName, 'New name');
      expect(repository.data[user.uid]?.fullName, 'New name');
      expect(state.saveError, isNull);
    },
  );
  test('Profile snapshots propagate edits from the data source', () async {
    create(user);
    await settleAccount();
    repository.publish(
      state.profile!.edit(name: 'Updated elsewhere', iban: '', photo: ''),
    );
    await settleAccount();
    expect(state.profile?.fullName, 'Updated elsewhere');
  });
  test(
    'Sign-out clears identity and cannot accept a late profile response',
    () async {
      create();
      await settleAccount();
      repository.pendingLoad = Completer<void>();
      await state.register('First user', user.email, 'password123');
      await settleAccount();
      expect(state.profileLoading, true);
      expect(await state.signOut(), true);
      repository.pendingLoad!.complete();
      await settleAccount();
      expect(state.user, isNull);
      expect(state.profile, isNull);
      expect(state.profileLoading, false);
      auth.emit(const AuthIdentity(uid: 'uid-b', email: 'b@example.com'));
      await settleAccount();
      expect(state.profile?.uid, 'uid-b');
      expect(state.profile?.fullName, 'b');
    },
  );
  test(
    'Common Firebase errors have clear messages without leaking raw exceptions',
    () {
      expect(
        accountError(FirebaseAuthException(code: 'email-already-in-use')),
        contains('already has an account'),
      );
      expect(
        accountError(FirebaseAuthException(code: 'weak-password')),
        contains('stronger password'),
      );
      expect(
        accountError(FirebaseAuthException(code: 'network-request-failed')),
        contains('internet'),
      );
      expect(
        accountError(TimeoutException('secret backend detail')),
        isNot(contains('secret')),
      );
    },
  );
  test(
    'Production theme persists and accounts never inherit another user group cache',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final app = AppState.authenticated(prefs);
      expect(app.groups, isEmpty);
      expect(app.profiles, isEmpty);
      app.applyAccount(user, UserProfile.forIdentity(user, name: 'Efe'));
      app.createGroup('Private preview', 'TRY');
      app.setDark(true);
      await app.save();
      app.applyAccount(null, null);
      expect(app.groups, isEmpty);
      expect(app.profiles, isEmpty);
      const other = AuthIdentity(uid: 'uid-b', email: 'b@example.com');
      app.applyAccount(other, UserProfile.forIdentity(other));
      expect(app.groups, isEmpty);
      final restored = AppState.authenticated(prefs);
      expect(restored.dark, true);
      restored.applyAccount(user, UserProfile.forIdentity(user));
      expect(restored.myGroups.single.name, 'Private preview');
      expect(prefs.getString('splitmate.v1'), isNull);
      app.dispose();
      restored.dispose();
    },
  );
}
