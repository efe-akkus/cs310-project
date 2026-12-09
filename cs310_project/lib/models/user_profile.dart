/// Firebase Authentication identity, independent of Firebase SDK objects.
class AuthIdentity {
  final String uid, email, displayName;
  const AuthIdentity({
    required this.uid,
    this.email = '',
    this.displayName = '',
  });
}

class UserProfile {
  final String uid, email, fullName, photoUrl, iban;
  const UserProfile({
    required this.uid,
    required this.email,
    required this.fullName,
    this.photoUrl = '',
    this.iban = '',
  });

  factory UserProfile.fromJson(String uid, Map<String, dynamic>? json) {
    String text(String key) => json?[key] is String ? json![key] as String : '';
    return UserProfile(
      uid: uid, // The authenticated document path is authoritative.
      email: text('email'),
      fullName: text('fullName'),
      photoUrl: text('photoUrl'),
      iban: text('iban'),
    );
  }

  factory UserProfile.forIdentity(AuthIdentity user, {String? name}) =>
      UserProfile(
        uid: user.uid,
        email: user.email,
        fullName:
            (name ??
                    (user.displayName.isNotEmpty
                        ? user.displayName
                        : user.email.split('@').first))
                .trim(),
      );

  UserProfile edit({
    required String name,
    required String iban,
    required String photo,
  }) => UserProfile(
    uid: uid,
    email: email,
    fullName: name.trim(),
    iban: iban.replaceAll(RegExp(r'\s+'), '').toUpperCase(),
    photoUrl: photo.trim(),
  );

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'email': email,
    'fullName': fullName,
    'photoUrl': photoUrl,
    'iban': iban,
  };
}
