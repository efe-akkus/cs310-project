import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/user_profile.dart';
import '../models/profile_photo.dart';
import '../services/profile_photo_picker.dart';
import '../services/account_service.dart';
import '../services/firebase_account_service.dart' show accountError;

/// Owns Firebase session/profile state. Widgets only call this Provider.
class AccountState extends ChangeNotifier {
  final AuthService auth;
  final ProfileRepository repository;
  final ProfilePhotoPicker photoPicker;
  StreamSubscription<AuthIdentity?>? _authSubscription;
  StreamSubscription<UserProfile?>? _profileSubscription;
  AuthIdentity? user;
  UserProfile? profile;
  bool restoringSession = true, profileLoading = false;
  bool busy = false, savingProfile = false;
  String? authError, profileError, saveError;
  bool resettingPassword = false;
  String? resetError;
  String? _registrationName;
  int _generation = 0;
  bool _disposed = false;

  AccountState({
    required this.auth,
    required this.repository,
    ProfilePhotoPicker? photoPicker,
  }) : photoPicker = photoPicker ?? DeviceProfilePhotoPicker() {
    _authSubscription = auth.authChanges().listen(
      _sessionChanged,
      onError: (Object error) {
        restoringSession = false;
        authError = accountError(error);
        _notify();
      },
    );
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _sessionChanged(AuthIdentity? identity) async {
    final generation = ++_generation;
    final oldSubscription = _profileSubscription;
    _profileSubscription = null;
    user = identity;
    if (identity == null) _registrationName = null;
    profile = null;
    profileError = null;
    saveError = null;
    restoringSession = false;
    profileLoading = identity != null;
    _notify();
    await oldSubscription?.cancel();
    if (identity == null || _disposed || generation != _generation) return;
    try {
      final loaded = await repository.ensureProfile(
        identity,
        name: _registrationName,
      );
      if (_disposed || generation != _generation) return;
      profile = loaded;
      profileLoading = false;
      _registrationName = null;
      _notify();
      _profileSubscription = repository
          .watch(identity.uid)
          .listen(
            (value) {
              if (_disposed || generation != _generation) return;
              profile = value;
              profileError = value == null
                  ? 'Your profile is missing. Reload it to continue.'
                  : null;
              _notify();
            },
            onError: (Object error) {
              if (_disposed || generation != _generation) return;
              profileError = accountError(error);
              _notify();
            },
          );
    } catch (error) {
      if (_disposed || generation != _generation) return;
      profileLoading = false;
      profileError = accountError(error);
      _notify();
    }
  }

  Future<void> retryProfile() async {
    if (profileLoading || user == null) return;
    await _sessionChanged(user);
  }

  Future<bool> signIn(String email, String password) =>
      _authenticate(() => auth.signIn(email, password));

  Future<bool> register(String name, String email, String password) async {
    if (busy || resettingPassword) return false;
    _registrationName = name.trim();
    final result = await _authenticate(() => auth.register(email, password));
    if (!result) _registrationName = null;
    return result;
  }

  Future<bool> _authenticate(Future<void> Function() operation) async {
    if (busy || resettingPassword) return false;
    busy = true;
    authError = null;
    _notify();
    try {
      await operation();
      return true;
    } catch (error) {
      authError = accountError(error);
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    if (_disposed || busy || resettingPassword) return false;
    resetError = null;
    final address = email.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
      resetError = 'Enter a valid email address.';
      _notify();
      return false;
    }
    resettingPassword = true;
    _notify();
    try {
      await auth.sendPasswordReset(address);
      return !_disposed;
    } catch (error) {
      if (!_disposed) resetError = accountError(error);
      return false;
    } finally {
      resettingPassword = false;
      _notify();
    }
  }

  Future<bool> signOut() async {
    if (busy || resettingPassword) return false;
    busy = true;
    authError = null;
    _notify();
    try {
      await auth.signOut();
      // Clear protected state even if a platform auth event arrives later.
      await _sessionChanged(null);
      return true;
    } catch (error) {
      authError = accountError(error);
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> updateProfile(
    String name,
    String iban,
    String photo, {
    String? photoBase64,
  }) async {
    final current = profile;
    if (savingProfile || current == null || current.uid != user?.uid) {
      return false;
    }
    if (name.trim().isEmpty || name.trim().length > 60) {
      saveError = 'Use a name between 1 and 60 characters.';
      _notify();
      return false;
    }
    if (photoBase64 != null &&
        photoBase64.isNotEmpty &&
        ProfilePhoto.decode(photoBase64) == null) {
      saveError = 'This photo is invalid or too large. Choose another photo.';
      _notify();
      return false;
    }
    final generation = _generation;
    final updated = current.edit(
      name: name,
      iban: iban,
      photo: photo,
      photoBase64: photoBase64,
    );
    savingProfile = true;
    saveError = null;
    _notify();
    try {
      await repository.update(updated);
      if (_disposed || generation != _generation) return false;
      profile = updated;
      profileError = null;
      _notify();
      return true;
    } catch (error) {
      if (!_disposed && generation == _generation) {
        saveError = accountError(error);
      }
      return false;
    } finally {
      savingProfile = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _authSubscription?.cancel();
    _profileSubscription?.cancel();
    super.dispose();
  }
}
