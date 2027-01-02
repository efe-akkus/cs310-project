import 'package:cs310_project/models/profile_photo.dart';
import 'package:cs310_project/services/profile_photo_picker.dart';
import 'dart:async';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/services/account_service.dart';

class FakeAuthService implements AuthService {
  AuthIdentity? current;
  final changes = StreamController<AuthIdentity?>.broadcast();
  Object? failure;
  Completer<void>? operation;
  int signInCalls = 0, resetCalls = 0;
  String? resetEmail;
  FakeAuthService([this.current]);
  @override
  AuthIdentity? get currentIdentity => current;
  void emit(AuthIdentity? value) {
    current = value;
    changes.add(value);
  }

  @override
  Stream<AuthIdentity?> authChanges() async* {
    yield current;
    yield* changes.stream;
  }

  @override
  Future<void> signIn(String email, String password) async {
    signInCalls++;
    if (operation != null) await operation!.future;
    if (failure != null) throw failure!;
    emit(AuthIdentity(uid: 'uid-a', email: email));
  }

  @override
  Future<void> register(String email, String password) =>
      signIn(email, password);
  @override
  Future<void> signOut() async {
    if (failure != null) throw failure!;
    emit(null);
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    resetCalls++;
    resetEmail = email;
    if (operation != null) await operation!.future;
    if (failure != null) throw failure!;
  }

  Future<void> close() => changes.close();
}

class FakeProfileRepository implements ProfileRepository {
  final data = <String, UserProfile>{};
  final changes = StreamController<String>.broadcast();
  Object? loadFailure, writeFailure;
  Completer<void>? pendingLoad, pendingWrite;
  int writes = 0;
  @override
  Future<UserProfile> ensureProfile(
    AuthIdentity identity, {
    String? name,
  }) async {
    if (pendingLoad != null) await pendingLoad!.future;
    if (loadFailure != null) throw loadFailure!;
    return data.putIfAbsent(
      identity.uid,
      () => UserProfile.forIdentity(identity, name: name),
    );
  }

  @override
  Stream<UserProfile?> watch(String uid) async* {
    yield data[uid];
    await for (final changed in changes.stream) {
      if (changed == uid) yield data[uid];
    }
  }

  @override
  Future<void> update(UserProfile profile) async {
    writes++;
    if (pendingWrite != null) await pendingWrite!.future;
    if (writeFailure != null) throw writeFailure!;
    data[profile.uid] = profile;
    changes.add(profile.uid);
  }

  void publish(UserProfile profile) {
    data[profile.uid] = profile;
    changes.add(profile.uid);
  }

  Future<void> close() => changes.close();
}

Future<void> settleAccount() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

class FakeProfilePhotoPicker implements ProfilePhotoPicker {
  ProfilePhoto? selected, recovered;
  Object? failure;
  Completer<ProfilePhoto?>? pending, recovery;
  int picks = 0;
  @override
  Future<ProfilePhoto?> pick(String uid) async {
    picks++;
    if (pending != null) return pending!.future;
    if (failure != null) throw failure!;
    return selected;
  }

  @override
  Future<ProfilePhoto?> recover(String uid) async =>
      recovery == null ? recovered : recovery!.future;
}
