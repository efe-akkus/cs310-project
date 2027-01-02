import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_profile.dart';
import 'account_service.dart';

String accountError(Object error) {
  if (error is AccountFailure) return error.message;
  if (error is TimeoutException) {
    return 'The connection is taking too long. Please try again.';
  }
  if (error is FirebaseAuthException) {
    return switch (error.code) {
      'invalid-credential' ||
      'wrong-password' ||
      'user-not-found' => 'The email or password is incorrect.',
      'email-already-in-use' =>
        'This email already has an account. Please log in.',
      'weak-password' =>
        'Choose a stronger password with at least 8 characters.',
      'invalid-email' => 'Enter a valid email address.',
      'user-disabled' => 'This account has been disabled.',
      'too-many-requests' => 'Too many attempts. Please wait and try again.',
      'network-request-failed' =>
        'Could not connect. Check your internet connection.',
      'operation-not-allowed' =>
        'Email/password sign-in is not enabled. Contact the team.',
      _ => 'Could not complete sign-in. Please try again.',
    };
  }
  if (error is FirebaseException) {
    return switch (error.code) {
      'permission-denied' =>
        'Your profile could not be accessed. Please contact the team.',
      'unavailable' || 'deadline-exceeded' =>
        'Could not connect. Check your internet connection and retry.',
      _ => 'Your profile could not be loaded or saved. Please try again.',
    };
  }
  return 'Something went wrong. Please try again.';
}

class FirebaseAuthService implements AuthService {
  final FirebaseAuth auth;
  FirebaseAuthService(this.auth);
  @override
  AuthIdentity? get currentIdentity {
    final user = auth.currentUser;
    return user == null
        ? null
        : AuthIdentity(
            uid: user.uid,
            email: user.email ?? '',
            displayName: user.displayName ?? '',
          );
  }

  @override
  Stream<AuthIdentity?> authChanges() => auth.authStateChanges().map(
    (user) => user == null
        ? null
        : AuthIdentity(
            uid: user.uid,
            email: user.email ?? '',
            displayName: user.displayName ?? '',
          ),
  );
  @override
  Future<void> signIn(String email, String password) async {
    await auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  @override
  Future<void> register(String email, String password) async {
    await auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      // Use the same result for unknown and existing addresses.
      if (error.code != 'user-not-found') rethrow;
    }
  }

  @override
  Future<void> signOut() => auth.signOut();
}

class FirestoreProfileRepository implements ProfileRepository {
  final ProfileDocumentStore store;
  FirestoreProfileRepository(FirebaseFirestore firestore)
    : store = FirebaseProfileDocumentStore(firestore);
  FirestoreProfileRepository.withStore(this.store);
  @override
  Future<UserProfile> ensureProfile(
    AuthIdentity identity, {
    String? name,
  }) async {
    try {
      final cached = await store.readCache(identity.uid);
      if (cached != null) {
        final profile = UserProfile.fromJson(
          identity.uid,
          cached,
          fromCache: true,
        );
        if (profile.email == identity.email &&
            profile.fullName.trim().isNotEmpty) {
          return profile;
        }
      }
    } on FirebaseException catch (error) {
      // A cache miss must still use the normal server creation path.
      // Permission failures must not be treated as harmless offline misses.
      if (error.code != 'unavailable' && error.code != 'not-found') rethrow;
    }
    return store.ensureRemote(identity, name: name);
  }

  @override
  Stream<UserProfile?> watch(String uid) => store
      .watch(uid)
      .map(
        (document) => document.data == null
            ? null
            : UserProfile.fromJson(
                uid,
                document.data,
                fromCache: document.fromCache,
              ),
      );
  @override
  Future<void> update(UserProfile profile) => store.update(profile);
}

/// Data-source boundary keeps tests independent of sealed Firebase SDK classes.
class ProfileDocument {
  final Map<String, dynamic>? data;
  final bool fromCache;
  const ProfileDocument(this.data, {required this.fromCache});
}

abstract interface class ProfileDocumentStore {
  Future<Map<String, dynamic>?> readCache(String uid);
  Future<UserProfile> ensureRemote(AuthIdentity identity, {String? name});
  Stream<ProfileDocument> watch(String uid);
  Future<void> update(UserProfile profile);
}

class FirebaseProfileDocumentStore implements ProfileDocumentStore {
  final FirebaseFirestore firestore;
  FirebaseProfileDocumentStore(this.firestore);
  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      firestore.collection('users').doc(uid);
  @override
  Future<Map<String, dynamic>?> readCache(String uid) async =>
      (await _doc(uid).get(const GetOptions(source: Source.cache))).data();
  @override
  Stream<ProfileDocument> watch(String uid) => _doc(uid)
      .snapshots(includeMetadataChanges: true)
      .map(
        (doc) =>
            ProfileDocument(doc.data(), fromCache: doc.metadata.isFromCache),
      );
  @override
  Future<UserProfile> ensureRemote(
    AuthIdentity identity, {
    String? name,
  }) async {
    return firestore.runTransaction((transaction) async {
      final doc = _doc(identity.uid);
      final snapshot = await transaction.get(doc);
      if (snapshot.exists) {
        return UserProfile.fromJson(identity.uid, snapshot.data());
      }
      final profile = UserProfile.forIdentity(identity, name: name);
      transaction.set(doc, {
        ...profile.toJson(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return profile;
    }, timeout: const Duration(seconds: 15));
  }

  @override
  Future<void> update(UserProfile profile) async {
    // The SDK transaction timeout does not reliably bound its Dart future
    // offline. Check server availability before starting a write transaction.
    final elapsed = Stopwatch()..start();
    Duration remaining() {
      final budget = const Duration(seconds: 15) - elapsed.elapsed;
      if (budget <= Duration.zero) {
        throw TimeoutException('Profile save timed out.');
      }
      return budget;
    }

    final doc = _doc(profile.uid);
    final readBudget = remaining();
    await doc.get(const GetOptions(source: Source.server)).timeout(readBudget);
    final writeBudget = remaining();
    await firestore
        .runTransaction((transaction) async {
          remaining();
          final snapshot = await transaction.get(doc);
          // A delayed read/retry must not start a new write after the UI deadline.
          remaining();
          if (!snapshot.exists) {
            throw const AccountFailure(
              'Your profile is missing. Reload your profile and try again.',
            );
          }
          transaction.update(doc, {
            'fullName': profile.fullName,
            'photoUrl': profile.photoUrl,
            'photoBase64': profile.photoBase64,
            'iban': profile.iban,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }, timeout: writeBudget)
        .timeout(writeBudget);
  }
}
