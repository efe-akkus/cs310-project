import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/services/account_service.dart';
import 'package:cs310_project/state/account_state.dart';
import 'support/account_fakes.dart';

void main() {
  test(
    'A rejected cached-profile save is single-flight, preserves saved data and retries after reconnect',
    () async {
      const identity = AuthIdentity(
        uid: 'offline-user',
        email: 'demo@example.com',
      );
      const cached = UserProfile(
        uid: 'offline-user',
        email: 'demo@example.com',
        fullName: 'Cached name',
        fromCache: true,
      );
      final auth = FakeAuthService(identity);
      final repository = FakeProfileRepository()..data[identity.uid] = cached;
      final account = AccountState(auth: auth, repository: repository);
      addTearDown(() async {
        account.dispose();
        await auth.close();
        await repository.close();
      });
      await settleAccount();
      repository.pendingWrite = Completer<void>();
      repository.writeFailure = const AccountFailure(
        'Offline: reconnect to save your profile.',
      );
      final save = account.updateProfile('Draft name', '', '');
      expect(account.savingProfile, true);
      expect(await account.updateProfile('Duplicate draft', '', ''), false);
      expect(repository.writes, 1);
      repository.pendingWrite!.complete();
      expect(await save, false);
      expect(account.savingProfile, false);
      expect(account.profile, same(cached));
      expect(account.profile!.fromCache, true);
      expect(repository.data[identity.uid], same(cached));
      expect(account.saveError, contains('reconnect'));
      repository.pendingWrite = null;
      repository.writeFailure = null;
      expect(await account.updateProfile('Draft name', '', ''), true);
      await settleAccount();
      expect(account.saveError, isNull);
      expect(repository.writes, 2);
      expect(repository.data[identity.uid]!.fullName, 'Draft name');
      expect(account.profile!.fromCache, false);
      expect(
        repository.data[identity.uid]!.toJson().containsKey('fromCache'),
        false,
      );
    },
  );
}
