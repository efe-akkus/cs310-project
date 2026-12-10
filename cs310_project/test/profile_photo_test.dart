import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cs310_project/models/profile_photo.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/services/account_service.dart';
import 'package:cs310_project/services/profile_photo_picker.dart';

Uint8List fixture() => img.encodePng(
  img.Image(width: 500, height: 300)..setPixelRgb(250, 150, 20, 160, 230),
);

class TestDevicePicker extends ImagePicker {
  XFile? selected;
  PlatformException? failure;
  LostDataResponse lost = LostDataResponse.empty();
  bool metadata = true;
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    expect(source, ImageSource.gallery);
    metadata = requestFullMetadata;
    if (failure != null) throw failure!;
    return selected;
  }

  @override
  Future<LostDataResponse> retrieveLostData() async => lost;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  test(
    'Gallery image becomes a bounded JPEG square and original metadata is removed',
    () {
      final source = img.Image(width: 450, height: 300);
      source.exif.imageIfd.imageDescription = 'Original private metadata';
      source.exif.imageIfd.orientation = 6;
      final encoded = prepareProfilePhoto(img.encodeJpg(source));
      final bytes = ProfilePhoto.decode(encoded)!;
      final output = img.decodeJpg(bytes)!;
      expect(output.width, 256);
      expect(output.height, 256);
      expect(bytes.length, lessThanOrEqualTo(ProfilePhoto.maxBytes));
      expect(encoded.length, lessThanOrEqualTo(ProfilePhoto.maxEncodedLength));
      expect(output.exif.isEmpty, true);
    },
  );
  test(
    'Invalid and oversized image inputs are rejected before persistence',
    () {
      expect(
        () => prepareProfilePhoto(Uint8List.fromList([1, 2, 3])),
        throwsA(isA<AccountFailure>()),
      );
      expect(
        () => prepareProfilePhoto(Uint8List(10 * 1024 * 1024 + 1)),
        throwsA(isA<AccountFailure>()),
      );
      expect(ProfilePhoto.decode('not-an-image'), isNull);
      expect(
        ProfilePhoto.decode('a' * (ProfilePhoto.maxEncodedLength + 1)),
        isNull,
      );
      expect(ProfilePhoto.decode(base64Encode([1, 2, 3])), isNull);
    },
  );
  test(
    'Profile photo survives JSON round-trip and explicit removal clears it',
    () {
      final encoded = prepareProfilePhoto(fixture());
      final profile = UserProfile(
        uid: 'uid',
        email: 'a@example.com',
        fullName: 'Efe',
        photoBase64: encoded,
      );
      expect(
        UserProfile.fromJson('uid', profile.toJson()).photoBase64,
        encoded,
      );
      expect(
        profile.edit(name: 'Efe', iban: '', photo: '').photoBase64,
        encoded,
      );
      expect(
        profile
            .edit(name: 'Efe', iban: '', photo: '', photoBase64: '')
            .photoBase64,
        '',
      );
      expect(UserProfile.fromJson('uid', {'photoBase64': 123}).photoBase64, '');
      expect(
        UserProfile.fromJson('uid', {'photoBase64': 'broken'}).photoBase64,
        '',
      );
    },
  );
  test(
    'Cancelling the device picker requests no metadata and clears recovery ownership',
    () async {
      final platform = TestDevicePicker();
      expect(
        await DeviceProfilePhotoPicker(picker: platform).pick('uid'),
        isNull,
      );
      expect(platform.metadata, false);
      expect(
        (await SharedPreferences.getInstance()).containsKey(
          DeviceProfilePhotoPicker.pendingOwnerKey,
        ),
        false,
      );
    },
  );
  test(
    'Permission denial is recoverable and does not leave a pending selection',
    () async {
      final platform = TestDevicePicker()
        ..failure = PlatformException(code: 'photo_access_denied');
      await expectLater(
        DeviceProfilePhotoPicker(picker: platform).pick('uid'),
        throwsA(isA<PlatformException>()),
      );
      expect(photoError(platform.failure!), contains('device settings'));
      expect(
        (await SharedPreferences.getInstance()).containsKey(
          DeviceProfilePhotoPicker.pendingOwnerKey,
        ),
        false,
      );
    },
  );
  test(
    'Android lost selection is recovered only for its original account',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final prefs = await SharedPreferences.getInstance();
      final platform = TestDevicePicker()
        ..lost = LostDataResponse(files: [XFile.fromData(fixture())]);
      final service = DeviceProfilePhotoPicker(picker: platform);
      await prefs.setString(
        DeviceProfilePhotoPicker.pendingOwnerKey,
        'owner-a',
      );
      expect(await service.recover('owner-b'), isNull);
      await prefs.setString(
        DeviceProfilePhotoPicker.pendingOwnerKey,
        'owner-a',
      );
      final photo = await service.recover('owner-a');
      expect(ProfilePhoto.decode(photo!.base64), isNotNull);
      expect(
        prefs.containsKey(DeviceProfilePhotoPicker.pendingOwnerKey),
        false,
      );
    },
  );
}
