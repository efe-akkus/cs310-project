import 'dart:math';

// Letters and digits for invite codes. I, O, 0 and 1 are left out
// because they are easy to mix up when someone types the code.
const inviteCodeLetters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

// Member photos are stored in the group document, and a Firestore
// document can be at most 1 MB. 12 members with photos fit safely.
// The same limit is in firestore.rules.
const maxGroupMembers = 12;

/// Makes a random code like SM-K7P2QX.
String randomInviteCode() {
  final random = Random.secure();
  String code = 'SM-';
  for (int i = 0; i < 6; i++) {
    // nextInt(length) gives 0..31, so every character can be picked.
    code += inviteCodeLetters[random.nextInt(inviteCodeLetters.length)];
  }
  return code;
}

/// People type codes by hand, so spaces and lower case are allowed.
String cleanInviteCode(String code) => code.trim().toUpperCase();

/// True only for codes the app makes, like SM-K7P2QX.
bool isInviteCode(String code) =>
    RegExp(r'^SM-[A-HJ-NP-Z2-9]{6}$').hasMatch(code);

/// What a member shares with the other members of one group.
/// Profiles are private, so this copy lives inside the group document.
class MemberInfo {
  final String name, photoBase64, iban, joinCode;
  const MemberInfo({
    required this.name,
    this.photoBase64 = '',
    this.iban = '',
    this.joinCode = '',
  });

  /// Missing or wrong fields become empty strings instead of crashing.
  factory MemberInfo.fromJson(Object? json) {
    String text(String key) {
      if (json is Map && json[key] is String) return json[key] as String;
      return '';
    }

    return MemberInfo(
      name: text('name'),
      photoBase64: text('photoBase64'),
      iban: text('iban'),
      joinCode: text('joinCode'),
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'photoBase64': photoBase64,
    'iban': iban,
    'joinCode': joinCode,
  };

  /// The same copy with the invite code that was used to join.
  MemberInfo withCode(String code) => MemberInfo(
    name: name,
    photoBase64: photoBase64,
    iban: iban,
    joinCode: code,
  );

  /// Same name, photo and IBAN. The join code is not part of the profile.
  bool sameProfile(MemberInfo other) =>
      name == other.name &&
      photoBase64 == other.photoBase64 &&
      iban == other.iban;
}

/// One group document from Firestore: groups/{id}.
class GroupData {
  final String id, name, currency, ownerId, inviteCode;

  /// Member uid -> shared info, in the order people joined.
  final Map<String, MemberInfo> members;
  const GroupData({
    required this.id,
    required this.name,
    required this.currency,
    required this.ownerId,
    required this.inviteCode,
    required this.members,
  });

  factory GroupData.fromJson(String id, Map<String, dynamic>? json) {
    String text(String key) => json?[key] is String ? json![key] as String : '';
    final ids = json?['memberIds'] is List ? json!['memberIds'] as List : [];
    final infos = json?['members'] is Map ? json!['members'] as Map : {};
    final members = <String, MemberInfo>{};
    // memberIds keeps the join order, so the owner comes first.
    for (final uid in ids) {
      if (uid is String) members[uid] = MemberInfo.fromJson(infos[uid]);
    }
    return GroupData(
      id: id, // The document path is the real id.
      name: text('name'),
      currency: text('currency'),
      ownerId: text('ownerId'),
      inviteCode: text('inviteCode'),
      members: members,
    );
  }
}

/// What someone sees before joining. Read from inviteCodes/{code}.
class GroupInvite {
  final String code, groupId, groupName, ownerName, currency;

  /// Only known in the Step 2 preview. The cloud invite does not keep it,
  /// because people who are not members cannot read the group.
  final int? memberCount;
  const GroupInvite({
    required this.code,
    required this.groupId,
    required this.groupName,
    required this.ownerName,
    required this.currency,
    this.memberCount,
  });

  factory GroupInvite.fromJson(String code, Map<String, dynamic>? json) {
    String text(String key) => json?[key] is String ? json![key] as String : '';
    return GroupInvite(
      code: code,
      groupId: text('groupId'),
      groupName: text('groupName'),
      ownerName: text('ownerName'),
      currency: text('currency'),
    );
  }
}
