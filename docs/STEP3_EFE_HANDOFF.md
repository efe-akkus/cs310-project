# Step 3 - Efe account/profile handoff

## Scope

Efe owns Firebase Auth, personal profile, Provider integration and the persisted theme. Emir owns cloud groups/membership/invitations. Yunus owns cloud expenses/balances/repayments/map data. No group/expense repository or cloud CRUD is claimed by this change. Step 3 coordinator is not selected yet.

## Shared project

Project ID: `splitmate-cs310-group31`. Default Firestore database, Frankfurt `europe-west3`. Spark plan. Android package `com.example.cs310_project`, iOS bundle `com.example.cs310Project`. Required public Firebase configuration is committed; no administrator credentials or test password belongs in Git.

The project owner must grant any needed console access to teammates separately. Do not create a second Firebase project for the same group. The client can run against the existing project without an administrative console login.

## Data contract

`users/{uid}` is a private profile; `{uid}` is the Firebase Auth UID, **not an email**.

| Field | Type | Meaning |
| --- | --- | --- |
| uid | String | Same UID as document ID; immutable |
| email | String | Auth account email; immutable in profile editor |
| fullName | String | 1-60 characters |
| photoUrl | String | Legacy HTTPS image URL; display-compatible, no new URL input |
| photoBase64 | String | Optional bounded JPEG thumbnail; at most 65,536 Base64 characters; empty string means absent |
| iban | String | Optional normalized IBAN; empty string means absent |
| createdAt | Timestamp | Server timestamp on initial creation |
| updatedAt | Timestamp | Server timestamp on every write |

`UserProfile.fromJson` tolerates missing/null/wrong-type strings, and takes the UID from the document path. Services convert raw Firestore data into model objects before UI/state use. Profile creation uses a transaction, so existing fields are not overwritten when an account signs in again. A failed profile bootstrap can be retried while keeping the signed-in identity, without registering again.

## Provider contract

`context.watch<AccountState>()` exposes typed `user`, `profile`, session/profile loading, errors and action progress. Authentication and profile writes go through its methods and the underlying services. Widgets must not call Firebase directly.

Existing group screens use `AppScope.of(context)` (now a Provider wrapper) and `AppScope.read(context)` in event handlers. `AppState.userId` is a Firebase UID in production. The adapter updates the current user's display name, clears state on account changes, keeps local preview group data per UID and preserves the device theme. Replace the local group/expense operations with the assigned repositories in your own work.

An entirely new Navigator is built for each signed-in UID / signed-out session. Logout, including an auth event from outside the profile screen, removes all protected routes and open sheets. Do not push a second home route after authentication; the account gate handles it.

## Security boundaries for the next members

Current rules grant only the owner get/create/update of `users/{uid}`, validate its shape and immutable fields, and deny user collection listing. All group/expense paths are denied until their corresponding data model and rules are implemented. Never replace these rules with blanket signed-in access or test-mode rules.

Shared member names/photos and payment-recipient IBAN access need a membership-scoped design. Do not open the private profile collection to all signed-in users. Coordinate a group/member projection or a restricted access rule with the feature implementation. Profile photos now come from the system gallery. A private 256x256 JPEG thumbnail (up to 48 KiB) is stored in the profile, with no original image or EXIF/GPS metadata. `photoUrl` and a nonempty `photoBase64` are mutually exclusive; gallery save clears the old URL. Existing documents without `photoBase64` still work. Use `AccountState.updateProfile` / `UserProfile.edit` so name-only edits preserve the current photo. The editor can preview, cancel, retry failed saves and remove the saved photo. Gallery selection alone does not write to Firestore. Cloud Storage and billing remain disabled. Android interrupted selection is recovered only for the initiating UID when its profile editor is reopened.

To set up a different project: register matching Android/iOS apps, update the three public client configs, enable Email/Password Auth, create the default Firestore database, then deploy root `firestore.rules`. Root `firebase.json` and `.firebaserc` select the shared project for the Firebase CLI. Console deployment can use the identical rules text. Do not deploy empty or test-mode rules.

## Verification and remaining submission work

- Unit/widget suite: 85 tests, including the existing 56 Step 2 tests.
- Native cloud tests: `account_cloud_test.dart`, then `account_restore_test.dart`; private credentials must be supplied outside the repository. Use `--keep-app-running` for both runs and stop/relaunch without uninstalling so preference persistence is tested correctly.
- Before the final group submission, verify all three members' data-connected features together, capture Firebase console records and core/error-state screenshots, prepare the private grading account and `CS310_Group31_Step3.pdf`, record the final full commit and name the coordinator.
- Every member commits real data-connected work through their own GitHub account. Current work is Efe's part only.


## Completed verification - 10 December 2026

- All 85 unit/widget tests passed; analyzer clean.
- iOS simulator build and actual Firebase registration/profile/theme test passed.
- A second native process restored the Firebase session, fetched the saved profile, restored dark mode, logged out with no protected back route, and showed a real wrong-password error. Both test runs retained the installed app so preferences were not removed by the test runner.
- Android debug APK built successfully after updating Kotlin to 2.4.21 and using the typed compilerOptions JVM target.
- Live Firestore access checks passed: owner read/update allowed; anonymous read, another UID, collection listing, immutable-field changes, malformed data and unexpected fields denied.
- Test account credentials stay in a private local file outside the repository. Demo profiles are synthetic.


## Gallery update - 10 December 2026

The team chose the bounded Firestore thumbnail option to retain Spark. The photo is private under the same owner-only profile rules. New rules enforce type, JPEG Base64 prefix, size and mutual exclusion with the legacy URL. The picker requests a single selected image without requesting full metadata; no camera permission is added. Tests use only synthetic imagery.

Gallery verification passed on the iOS simulator using the actual system picker: preview left Firestore unchanged, confirmed save wrote the thumbnail, closing discarded a removal draft, and confirmed removal cleared it. The final suite passed all 85 unit/widget tests and analysis reported no issues. iOS simulator and Android debug builds passed; Android gallery behavior has not been exercised on a device. Live Firestore checks allowed the owner’s bounded photo, rejected oversized/invalid/conflicting photo data and anonymous/other-user reads, then restored the synthetic test profile.

## Password recovery - 16 December 2026

Efe added the login **Forgot password?** flow using Firebase Authentication password reset emails. Provider owns pending/error state; the screen prefills the login email, validates it, prevents duplicate requests, preserves input for retry and returns to login after a neutral completion message. No session or Firestore profile is created. Six new unit/widget tests cover the Firebase adapter and reset flow. Real email delivery and the hosted link completion remain a manual inbox check.
