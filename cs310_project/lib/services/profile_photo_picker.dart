import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/profile_photo.dart';
import 'account_service.dart';

abstract interface class ProfilePhotoPicker {
  Future<ProfilePhoto?> pick(String uid);
  Future<ProfilePhoto?> recover(String uid);
}

/// CPU-only conversion, run in an isolate by the device picker.
String prepareProfilePhoto(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
    throw const AccountFailure('Choose an image smaller than 10 MB.');
  }
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    throw const AccountFailure(
      'This image could not be read. Choose a JPEG or PNG photo.',
    );
  }
  if (decoded == null) {
    throw const AccountFailure(
      'This image could not be read. Choose a JPEG or PNG photo.',
    );
  }
  final square = img.copyResizeCropSquare(
    img.bakeOrientation(decoded),
    size: 256,
    interpolation: img.Interpolation.average,
  );
  // Copy pixels into a new image so EXIF/GPS and other original metadata are discarded.
  final clean = img.Image(width: 256, height: 256, numChannels: 3);
  img.fill(clean, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(clean, square);
  for (final quality in [82, 68, 54, 40]) {
    final jpeg = img.encodeJpg(clean, quality: quality);
    if (jpeg.length <= ProfilePhoto.maxBytes) return base64Encode(jpeg);
  }
  throw const AccountFailure('This image is too large. Choose another photo.');
}

String photoError(Object error) {
  if (error is AccountFailure) return error.message;
  if (error is PlatformException) {
    return switch (error.code) {
      'photo_access_denied' || 'photo_access_restricted' =>
        'Photo access is unavailable. You can enable it in your device settings.',
      'already_active' => 'The photo picker is already open.',
      _ => 'Your photo could not be selected. Please try again.',
    };
  }
  return 'Your photo could not be selected. Please try again.';
}

class DeviceProfilePhotoPicker implements ProfilePhotoPicker {
  static const pendingOwnerKey = 'splitmate.pending-photo-owner';
  final ImagePicker picker;
  DeviceProfilePhotoPicker({ImagePicker? picker})
    : picker = picker ?? ImagePicker();

  Future<ProfilePhoto> _convert(XFile file) async {
    if (await file.length() > 10 * 1024 * 1024) {
      throw const AccountFailure('Choose an image smaller than 10 MB.');
    }
    return ProfilePhoto(
      await compute(prepareProfilePhoto, await file.readAsBytes()),
    );
  }

  @override
  Future<ProfilePhoto?> pick(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(pendingOwnerKey, uid)) {
      throw const AccountFailure(
        'Photo selection could not start. Please try again.',
      );
    }
    try {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
        requestFullMetadata: false,
      );
      return file == null ? null : await _convert(file);
    } finally {
      await prefs.remove(pendingOwnerKey);
    }
  }

  @override
  Future<ProfilePhoto?> recover(String uid) async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    final prefs = await SharedPreferences.getInstance();
    final owner = prefs.getString(pendingOwnerKey);
    if (owner == null) return null;
    try {
      final lost = await picker.retrieveLostData();
      // An Android activity restart must never attach another account's selection.
      if (owner != uid) return null;
      if (lost.exception != null) throw lost.exception!;
      final files = lost.files;
      return files == null || files.isEmpty
          ? null
          : await _convert(files.first);
    } finally {
      await prefs.remove(pendingOwnerKey);
    }
  }
}
