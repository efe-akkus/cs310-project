# SplitMate - Step 3 data integration

CS310 Group 31. Firebase-backed accounts/profiles (Efe), groups/invitations/membership (Emir), and expenses/repayments/maps (Yunus). Step 3 coordinator: Emir Keskin (31020).

## Run

**Flutter 3.47.5 stable / Dart 3.13.4**. Start an iOS simulator or Android emulator (API 24+):

```sh
cd cs310_project
flutter pub get
flutter run
```

Register through **Create account**, then log in with that email/password. Passwords require 8 or more characters. No fake password or preview login is accepted by `lib/main.dart`. Login and user records require an internet connection; offline support is not implemented for this step. Theme preference remains device-local.

## Firebase configuration

- Project: `splitmate-cs310-group31`; plan: Spark.
- Authentication: Email/Password enabled.
- Default Firestore database: `europe-west3` (Frankfurt).
- iOS bundle ID: `com.example.cs310Project`; Android package: `com.example.cs310_project`.
- `lib/firebase_options.dart`, `ios/Runner/GoogleService-Info.plist` and `android/app/google-services.json` contain public client configuration, not admin credentials.
- Root `firestore.rules` validates private UID profiles, membership-scoped group/expense access, invite-based joining and creator-only expense changes. Publish the current rules with `firebase deploy --only firestore:rules --project splitmate-cs310-group31` from the repository root using an authorized Firebase CLI account.

No Firebase service account or private key is needed to run the client. Keep test-account passwords and administrative credentials out of this public repository. See [setup and handoff](../docs/STEP3_EFE_HANDOFF.md) to deploy to a different project or add group services.

## Architecture and scope

- `lib/models/user_profile.dart`: typed identity and profile, null-safe JSON conversion.
- `lib/services/account_service.dart`: authentication/profile interfaces.
- `lib/services/firebase_account_service.dart`: Firebase Auth and Firestore adapters; friendly error mapping.
- `lib/services/profile_photo_picker.dart`: system gallery, bounded JPEG conversion in an isolate, cancellation/permission errors and UID-bound Android lost-selection recovery when the editor reopens.
- `lib/state/account_state.dart`: Provider state for session, profile, async operations and retry.
- `lib/state/app_state.dart`: Provider state for group/expense/settlement streams, computed balances, errors/retry and persisted theme. Listeners are cancelled on sign-out.
- `lib/services/firestore_group_repository.dart`: live group queries, transactional creation/joining, invite code reset and shared member information.
- `lib/services/firestore_expense_repository.dart`: expense CRUD and repayment writes, live streams, typed conversion and 15-second write timeout.
- `lib/screens/expense_map_screen.dart`: map pins from saved expense locations and live details.
- `lib/main.dart`: Firebase initialization, session restoration, account gate and Navigator replacement on session changes. Initialization failures show retry, never a simulated successful login.

Own screens use typed profiles. Firebase calls stay in services. Profiles contain `uid`, `email`, `fullName`, `photoUrl`, `photoBase64`, `iban`, `createdAt`, `updatedAt`; document IDs are Firebase UIDs. Profile names propagate through shared state. Photo input uses the system gallery picker. The chosen image is orientation-corrected, center-cropped to 256x256, re-encoded as a JPEG of at most 48 KiB and stripped of original metadata. It is saved as a bounded `photoBase64` string (at most 65,536 characters) only after the profile confirmation. Cancelling selection or closing the editor keeps the stored photo. Remove photo clears the thumbnail when the profile is saved. Existing HTTPS `photoUrl` values remain display-compatible, but the URL entry field is removed. No original image, file path or EXIF/GPS data is stored. This bounded thumbnail approach keeps the project on Spark without Cloud Storage or a billing upgrade. Profile documents are private. Each group contains a membership-scoped projection of member name, thumbnail and optional IBAN; private profiles are not opened to all users.

Step 2 fixtures are retained only for isolated legacy tests/screenshot tours through explicit `AppState()` construction. Production uses `AppState.authenticated(...)` and never seeds sample groups or accounts. Production uses the Firestore group and expense repositories; preview fixtures are not injected into signed-in sessions. OCR is deferred.

## Verification

```sh
flutter analyze
flutter test
```

137 unit/widget tests cover existing behavior and the new account/profile flow. The profile tests include null/malformed optional JSON, registration name, restored session, failed/duplicate login requests, loading/retry, failed-save recovery, snapshot updates, stale profile isolation after logout, UID-specific local previews and persisted dark theme. Widget tests check real-account UI errors, removal of protected routes, cancelled/invalid profile edits and gallery preview/cancel/denied access/save retry/removal. Photo processing tests check bounded image dimensions, metadata removal, malformed/oversized input, JSON round-trip and Android recovery isolation.

To test against the actual Firebase project, create a private JSON file **outside the repository** with `STEP3_TEST_EMAIL` and `STEP3_TEST_PASSWORD`. Use a new disposable email for the first test. Never add that file to Git.

```sh
flutter drive --keep-app-running --driver=test_driver/integration_test.dart --target=integration_test/account_cloud_test.dart --dart-define-from-file=/absolute/path/private-account.json -d <ios-simulator-id>
flutter drive --keep-app-running --driver=test_driver/integration_test.dart --target=integration_test/account_restore_test.dart --dart-define-from-file=/absolute/path/private-account.json -d <ios-simulator-id>
```

Run these in order, closing the application without uninstalling it between runs. `--keep-app-running` is required: the default Flutter drive cleanup uninstalls the app and removes its preferences, which would invalidate a restart-persistence test. The first creates a real test account, updates its Firestore profile and theme, and leaves it signed in. The second starts a new native process, verifies restored session/profile/theme, signs out and verifies a real wrong-password failure. Screenshots are saved under ignored `screenshots/`.

Gallery verification uses `integration_test/profile_gallery_test.dart` with the same private test-account file. Seed only the synthetic `test/fixtures/profile_avatar.png` into the simulator gallery, run with `--keep-app-running`, and select that fixture in the real system picker when `GALLERY_PICKER_WAITING` is printed. The test checks that preview does not write to Firestore, saving writes a valid thumbnail, closing discards a removal draft, and confirmed removal clears the stored photo. The system picker is outside Flutter's widget tree, so fixture selection requires a human or native UI automation. Never use personal photo-library content in these tests.

The historical Step 2 tour is `integration_test/app_flow_test.dart` and intentionally uses fixture data; it does not verify Firebase.

## Assets

Roboto Regular/Bold and its Apache license are bundled under `assets/fonts/`. The local receipt illustration is generated geometric artwork. The HTTPS city image uses [Unsplash](https://images.unsplash.com/photo-1513635269975-59663e0ac1ad). Maps use flutter_map with visible OpenStreetMap attribution and a native tile cache. Photo/map availability depends on connectivity. The app records repayments made elsewhere and does not transfer money.

## References

[Firebase Flutter setup](https://firebase.google.com/docs/flutter/setup), [email/password authentication](https://firebase.google.com/docs/auth/flutter/password-auth), [Firestore rules](https://firebase.google.com/docs/firestore/security/rules-conditions), [Provider](https://pub.dev/packages/provider).

## Password recovery

On the real-account login screen, choose **Forgot password?**. The email entered at login is prefilled. **Send reset link** calls Firebase Authentication through `AccountState` and `FirebaseAuthService.sendPasswordReset`. Invalid email is blocked, duplicate pending requests are disabled, and failure keeps the email for retry. Successful requests show a neutral message and a return-to-login button; they do not create a session or a Firestore profile. The reset link opens Firebase’s hosted password change flow. Unit/widget tests cover the Firebase adapter, input normalization/validation, duplicate requests, network failure/retry and navigation. End-to-end email delivery and password replacement were manually confirmed by the account owner; automated tests send no real mail.

## Step 5 native profile cache verification

Run these in order on the same installed iOS app with an existing disposable demo account. The private JSON contains `STEP3_TEST_EMAIL` and `STEP3_TEST_PASSWORD` (legacy environment-variable names reused by the integration helper). Never commit that JSON.

```sh
flutter drive --keep-app-running --driver=test_driver/integration_test.dart --target=integration_test/profile_offline_prime_test.dart --dart-define-from-file=/absolute/path/private-account.json -d <ios-simulator-id>
flutter drive --keep-app-running --driver=test_driver/integration_test.dart --target=integration_test/profile_offline_reconnect_test.dart --dart-define-from-file=/absolute/path/private-account.json -d <ios-simulator-id>
```

Keep the installed app between runs; do not uninstall or clear its data. The first populates the real Firestore cache. The second restores the session in a new process with the primary Firestore transport disabled, verifies cached profile UI, changes the demo profile through a separate online client, reconnects the primary and verifies fresh data. Cleanup restores the original name and enables the primary connection. Both tests passed on the iOS simulator. This disables Firestore networking for the primary client only; the machine and secondary writer stay online. OS-wide offline behavior, main-list cache behavior and Android release checks are separate work. Normal `flutter test` remains network independent.

Slow connection behavior now uses a 15-second account-request deadline. Loading stops and form inputs remain. A native Firebase request cannot be cancelled by Future.timeout: another authentication attempt waits until the stale request and any sign-out cleanup settle. A reset timeout warns that email may still arrive and prevents duplicate requests until the original settles. See [slow authentication verification](../docs/STEP5_SLOW_AUTH_VERIFICATION.md). Slow-response tests use fake services and send no email; normal real Firebase login/profile loading was separately rechecked on iOS.
