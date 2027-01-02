import '../models/user_profile.dart';

class AccountFailure implements Exception {
  final String message;
  const AccountFailure(this.message);
  @override
  String toString() => message;
}

abstract interface class AuthService {
  AuthIdentity? get currentIdentity;
  Stream<AuthIdentity?> authChanges();
  Future<void> signIn(String email, String password);
  Future<void> register(String email, String password);
  Future<void> signOut();
  Future<void> sendPasswordReset(String email);
}

abstract interface class ProfileRepository {
  /// Creates a missing profile without overwriting an existing profile.
  Future<UserProfile> ensureProfile(AuthIdentity identity, {String? name});
  Stream<UserProfile?> watch(String uid);
  Future<void> update(UserProfile profile);
}
