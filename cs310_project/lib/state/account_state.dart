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
  final Duration requestTimeout;
  Future<void>? _authenticationFlight, _resetFlight;
  bool _bufferAuthentication = false, _rejectAuthentication = false;
  bool _authenticationCleanupFailed = false;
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
    this.requestTimeout = const Duration(seconds: 15),
  }) : photoPicker = photoPicker ?? DeviceProfilePhotoPicker() {
    _authSubscription = auth.authChanges().listen(
      _authChanged,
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

  void _authChanged(AuthIdentity? identity) {
    if (_disposed || _bufferAuthentication) return;
    if (_rejectAuthentication && identity != null) return;
    if (!restoringSession && identity?.uid == user?.uid) return;
    unawaited(_sessionChanged(identity));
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
    if (_disposed || busy || resettingPassword) return false;
    if (_authenticationFlight != null) {
      authError = _authenticationCleanupFailed
          ? 'The previous sign-in could not be cleared. Restart the app before trying again.'
          : 'The previous sign-in is still finishing. Please wait and try again.';
      _notify();
      return false;
    }
    busy = true;
    authError = null;
    _bufferAuthentication = true;
    _rejectAuthentication = false;
    _authenticationCleanupFailed = false;
    _notify();
    var expired = false;
    final flight = Future<void>.sync(operation);
    _authenticationFlight = flight;
    Future<void> finish() async {
      // Future.timeout does not cancel Firebase's native request. Never allow
      // a late successful request to open a protected route or race a retry.
      if ((expired || _disposed) && auth.currentIdentity != null) {
        try {
          await auth.signOut().timeout(requestTimeout);
        } catch (_) {
          _authenticationCleanupFailed = true;
          if (!_disposed) {
            authError =
                'The previous sign-in could not be cleared. Restart the app before trying again.';
            _notify();
          }
          return; // Keep retries blocked rather than expose an unsafe session.
        }
      }
      if (identical(_authenticationFlight, flight)) {
        _authenticationFlight = null;
      }
    }

    unawaited(
      flight.then<void>(
        (_) => finish(),
        onError: (Object _, StackTrace _) => finish(),
      ),
    );
    try {
      await flight.timeout(
        requestTimeout,
        onTimeout: () {
          expired = true;
          _rejectAuthentication = true;
          _bufferAuthentication = false;
          throw TimeoutException('Authentication request timed out.');
        },
      );
      if (_disposed) return false;
      final identity = auth.currentIdentity;
      if (identity == null) {
        throw const AccountFailure(
          'Sign-in could not be confirmed. Please try again.',
        );
      }
      _bufferAuthentication = false;
      _authChanged(identity);
      return true;
    } catch (error) {
      _rejectAuthentication = true;
      _bufferAuthentication = false;
      if (!_disposed) authError = accountError(error);
      return false;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    if (_disposed || busy || resettingPassword) return false;
    if (_resetFlight != null) {
      resetError =
          'The previous reset request is still finishing. Check your inbox before trying again.';
      _notify();
      return false;
    }
    resetError = null;
    final address = email.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
      resetError = 'Enter a valid email address.';
      _notify();
      return false;
    }
    resettingPassword = true;
    _notify();
    final flight = Future<void>.sync(() => auth.sendPasswordReset(address));
    _resetFlight = flight;
    void finish() {
      if (identical(_resetFlight, flight)) _resetFlight = null;
    }

    unawaited(
      flight.then<void>(
        (_) => finish(),
        onError: (Object _, StackTrace _) => finish(),
      ),
    );
    try {
      await flight.timeout(requestTimeout);
      return !_disposed;
    } catch (error) {
      if (!_disposed) {
        resetError = error is TimeoutException
            ? 'The request timed out. A reset email may still arrive. Check your inbox before trying again.'
            : accountError(error);
      }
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
