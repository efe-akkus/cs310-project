import 'profile_photo.dart';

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
  final String uid, email, fullName, photoUrl, iban, photoBase64;

  /// Transient read provenance; never written to a profile document.
  final bool fromCache;
  const UserProfile({
    required this.uid,
    required this.email,
    required this.fullName,
    this.photoUrl = '',
    this.iban = '',
    this.photoBase64 = '',
    this.fromCache = false,
  });

  factory UserProfile.fromJson(
    String uid,
    Map<String, dynamic>? json, {
    bool fromCache = false,
  }) {
    String text(String key) => json?[key] is String ? json![key] as String : '';
    return UserProfile(
      uid: uid, // The authenticated document path is authoritative.
      fromCache: fromCache,
      email: text('email'),
      fullName: text('fullName'),
      photoUrl: text('photoUrl'),
      iban: text('iban'),
      photoBase64: ProfilePhoto.decode(text('photoBase64')) == null
          ? ''
          : text('photoBase64'),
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
    String? photoBase64,
  }) => UserProfile(
    uid: uid,
    email: email,
    fullName: name.trim(),
    iban: iban.replaceAll(RegExp(r'\s+'), '').toUpperCase(),
    photoUrl: photo.trim(),
    photoBase64: photoBase64 ?? this.photoBase64,
  );

  Map<String, dynamic> toJson() => {
    'uid': uid,
    'email': email,
    'fullName': fullName,
    'photoUrl': photoUrl,
    'iban': iban,
    'photoBase64': photoBase64,
  };
}
