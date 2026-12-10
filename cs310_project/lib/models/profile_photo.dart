import 'dart:convert';
import 'dart:typed_data';

/// A bounded JPEG thumbnail, not an original gallery asset or a device file path.
class ProfilePhoto {
  static const maxBytes = 48 * 1024;
  static const maxEncodedLength = 64 * 1024;
  final String base64;
  const ProfilePhoto(this.base64);

  static Uint8List? decode(String encoded) {
    if (encoded.isEmpty || encoded.length > maxEncodedLength) return null;
    try {
      final bytes = base64Decode(encoded);
      if (bytes.length < 3 ||
          bytes.length > maxBytes ||
          bytes[0] != 0xff ||
          bytes[1] != 0xd8 ||
          bytes[2] != 0xff) {
        return null;
      }
      return bytes;
    } on FormatException {
      return null;
    }
  }
}
