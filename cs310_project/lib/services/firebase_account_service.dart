import 'dart:async';
import 'package:flutter/foundation.dart';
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
    if (kDebugMode) debugPrint('Firebase Auth error code: ${error.code}');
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
  final FirebaseFirestore firestore;
  FirestoreProfileRepository(this.firestore);
  DocumentReference<Map<String, dynamic>> _doc(String uid) =>
      firestore.collection('users').doc(uid);
  @override
  Future<UserProfile> ensureProfile(AuthIdentity identity, {String? name}) =>
      firestore.runTransaction((transaction) async {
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
  @override
  Stream<UserProfile?> watch(String uid) => _doc(uid).snapshots().map(
    (doc) => doc.exists ? UserProfile.fromJson(uid, doc.data()) : null,
  );
  @override
  Future<void> update(UserProfile profile) async {
    // Server transaction: do not report success for an unacknowledged offline write.
    await firestore.runTransaction((transaction) async {
      final doc = _doc(profile.uid);
      final snapshot = await transaction.get(doc);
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
    }, timeout: const Duration(seconds: 15));
  }
}
