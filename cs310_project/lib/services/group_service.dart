import '../models/group_data.dart';

class GroupFailure implements Exception {
  final String message;
  const GroupFailure(this.message);
  @override
  String toString() => message;
}

/// Groups, members and invite codes in the cloud.
/// Screens never call Firebase directly; they go through AppState.
abstract interface class GroupRepository {
  /// The groups this user is a member of. A new list comes on every change.
  Stream<List<GroupData>> watchMyGroups(String uid);

  /// Makes a group with a new invite code.
  /// The creator is the owner and the first member.
  Future<GroupData> createGroup({
    required String uid,
    required String name,
    required String currency,
    required MemberInfo me,
  });

  /// Returns null if no group uses this code.
  Future<GroupInvite?> findInvite(String code);

  /// Adds this user to the group of the invite and returns the group.
  Future<GroupData> joinGroup(GroupInvite invite, String uid, MemberInfo me);

  /// Makes a new code; the old one stops working. Returns the new code.
  Future<String> resetInviteCode(String groupId, String ownerName);

  /// Copies my new name, photo and IBAN into one group.
  Future<void> updateMyInfo(String groupId, String uid, MemberInfo me);
}
