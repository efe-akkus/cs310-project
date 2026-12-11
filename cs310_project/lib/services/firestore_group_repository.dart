import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/group_data.dart';
import 'group_service.dart';

/// A short message for the user instead of a Firebase error.
String groupErrorMessage(Object error) {
  if (error is GroupFailure) return error.message;
  if (error is TimeoutException) {
    return 'The connection is taking too long. Please try again.';
  }
  if (error is FirebaseException) {
    if (kDebugMode) debugPrint('Firestore group error code: ${error.code}');
    if (error.code == 'permission-denied') {
      return 'You do not have permission to do this.';
    }
    if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
      return 'Could not connect. Check your internet connection and try again.';
    }
    return 'Your groups could not be loaded or saved. Please try again.';
  }
  return 'Something went wrong. Please try again.';
}

class FirestoreGroupRepository implements GroupRepository {
  final FirebaseFirestore firestore;
  FirestoreGroupRepository(this.firestore);

  // Writes wait for the server. Without internet they fail after this time
  // instead of showing a success that was never saved.
  static const timeout = Duration(seconds: 15);

  CollectionReference<Map<String, dynamic>> get _groups =>
      firestore.collection('groups');

  DocumentReference<Map<String, dynamic>> _invite(String code) =>
      firestore.collection('inviteCodes').doc(code);

  @override
  Stream<List<GroupData>> watchMyGroups(String uid) {
    // The rules allow this query only with the user's own uid.
    return _groups.where('memberIds', arrayContains: uid).snapshots().map((
      snapshot,
    ) {
      final result = <GroupData>[];
      for (final doc in snapshot.docs) {
        result.add(GroupData.fromJson(doc.id, doc.data()));
      }
      return result;
    });
  }

  // Finds a code that no group uses yet. Runs inside a transaction,
  // so two groups can never get the same code.
  Future<String> _unusedCode(Transaction transaction) async {
    for (int i = 0; i < 5; i++) {
      final code = randomInviteCode();
      final invite = await transaction.get(_invite(code));
      if (!invite.exists) return code;
    }
    throw const GroupFailure(
      'Could not make an invite code. Please try again.',
    );
  }

  @override
  Future<GroupData> createGroup({
    required String uid,
    required String name,
    required String currency,
    required MemberInfo me,
  }) {
    final groupRef = _groups.doc(); // a new random id
    return firestore.runTransaction((transaction) async {
      final code = await _unusedCode(transaction);
      final owner = me.withCode(code);
      // The group and its invite code are saved together or not at all.
      transaction.set(groupRef, {
        'name': name,
        'currency': currency,
        'ownerId': uid,
        'inviteCode': code,
        'memberIds': [uid],
        'members': {uid: owner.toJson()},
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      transaction.set(_invite(code), {
        'groupId': groupRef.id,
        'groupName': name,
        'ownerName': me.name,
        'currency': currency,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return GroupData(
        id: groupRef.id,
        name: name,
        currency: currency,
        ownerId: uid,
        inviteCode: code,
        members: {uid: owner},
      );
    }, timeout: timeout);
  }

  @override
  Future<GroupInvite?> findInvite(String code) async {
    final clean = cleanInviteCode(code);
    // Text like "a/b" cannot be a code, so Firestore is not asked at all.
    if (!isInviteCode(clean)) return null;
    // Ask the server, so a code that was just reset is not found in a cache.
    final doc = await _invite(
      clean,
    ).get(const GetOptions(source: Source.server)).timeout(timeout);
    if (!doc.exists) return null;
    return GroupInvite.fromJson(clean, doc.data());
  }

  @override
  Future<GroupData> joinGroup(
    GroupInvite invite,
    String uid,
    MemberInfo me,
  ) async {
    final groupRef = _groups.doc(invite.groupId);
    try {
      await firestore.runTransaction((transaction) async {
        // The code must still be valid at the moment we join.
        final inviteDoc = await transaction.get(_invite(invite.code));
        if (!inviteDoc.exists) {
          throw const GroupFailure(
            'This invite code no longer works. Ask the owner for the new code.',
          );
        }
        // We cannot read the group before joining, so we only add ourselves.
        // The rules check that joinCode is the group's current code.
        transaction.update(groupRef, {
          'memberIds': FieldValue.arrayUnion([uid]),
          'members.$uid': me.withCode(invite.code).toJson(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }, timeout: timeout);
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw const GroupFailure(
          'Could not join. The group may be full ($maxGroupMembers people) '
          'or the code was just reset.',
        );
      }
      rethrow;
    }
    // Now we are a member, so we are allowed to read the group.
    final doc = await groupRef.get().timeout(timeout);
    return GroupData.fromJson(doc.id, doc.data());
  }

  @override
  Future<String> resetInviteCode(String groupId, String ownerName) {
    final groupRef = _groups.doc(groupId);
    return firestore.runTransaction((transaction) async {
      final groupDoc = await transaction.get(groupRef);
      final group = GroupData.fromJson(groupDoc.id, groupDoc.data());
      final code = await _unusedCode(transaction);
      // New code in, old code out, group points to the new code.
      transaction.set(_invite(code), {
        'groupId': groupId,
        'groupName': group.name,
        'ownerName': ownerName,
        'currency': group.currency,
        'createdAt': FieldValue.serverTimestamp(),
      });
      transaction.delete(_invite(group.inviteCode));
      transaction.update(groupRef, {
        'inviteCode': code,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return code;
    }, timeout: timeout);
  }

  @override
  Future<void> updateMyInfo(String groupId, String uid, MemberInfo me) {
    // Only my own entry changes; joinCode stays the same.
    return _groups.doc(groupId).update({
      'members.$uid.name': me.name,
      'members.$uid.photoBase64': me.photoBase64,
      'members.$uid.iban': me.iban,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
