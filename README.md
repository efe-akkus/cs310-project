# SplitMate

Shared group expenses and clear balances. **CS310 Group 31 - Step 5 in progress**.

## Current scope

SplitMate uses **Firebase Authentication + Cloud Firestore** for real accounts, private profiles, groups, invitation codes, expenses and recorded repayments. Shared state is managed by **Provider**; theme preference is saved with **Shared Preferences**.

Production sessions load data from Firebase through repository classes. Step 2 sample groups and people remain only in explicit preview tests. Members can create/join groups, add/edit/delete their own expenses, select expense locations, view group places on a map and record repayments. Balances are computed from expenses and repayments; no bank transfer is performed.

## Run

Tested toolchain: **Flutter 3.47.5 stable / Dart 3.13.4**. Android (API 24+) and iOS (15+) are configured for the same Firebase project.

```sh
git clone https://github.com/efe-akkus/cs310-project.git
cd cs310-project/cs310_project
flutter pub get
flutter run
```

Start an Android emulator or iOS simulator first. Use **Create account** to register a real email/password account; passwords must have at least 8 characters. The old preview login no longer works in the production entry point. Test credentials for grading belong in the private SUCourse PDF, not this public repository.

Firebase project: `splitmate-cs310-group31`. Required public Android/iOS client configuration is included. Email/password Authentication is enabled. Firestore's default database is in `europe-west3` (Frankfurt). The checked-in rules include owner-only profiles, membership-scoped groups and expenses, invite code validation and creator-only expense updates/deletion. When configuring a new deployment, publish the rules from the repository root:

```sh
firebase deploy --only firestore:rules --project splitmate-cs310-group31
```

This requires an authorized Firebase CLI account. Existing Android/iOS clients need no admin key. See [Firebase setup and handoff](docs/STEP3_EFE_HANDOFF.md).

## Account and profile features

- Real email/password registration, login and sign-out; common authentication errors and duplicate-request prevention.
- Password recovery from the login screen: Firebase reset link requests, email validation, pending state, retry on failure and a neutral completion message.
- Firebase auth-state restoration and a session-specific Navigator that removes protected routes on sign-out.
- Typed `UserProfile` model with null-safe JSON conversion.
- Private profile at `users/{Firebase UID}`: full name, email, optional gallery photo and IBAN.
- Profile creation, live reads, confirmed updates, loading/error feedback and retry.
- Gallery photo selection, preview, save and removal. Photos become 256x256 JPEG thumbnails (maximum 48 KiB), stored privately in Firestore on the existing Spark plan; originals are not stored and Firebase Storage/billing is not enabled.
- Provider-managed account/profile state; shared theme with device persistence.
- UID-scoped profile rules; other profiles and collection listing are denied.

## Checks

```sh
cd cs310_project
flutter analyze
flutter test
```

The 137 unit/widget tests cover the existing group/expense UI plus account restoration, registration, authentication failures, profile updates/retry, stale-request isolation, protected navigation, profile validation and theme/account isolation. Cloud expense and map tests also cover listener lifecycles, CRUD, malformed documents, balances and location-linked details. Native Firebase integration tests are documented in the app README and use credentials supplied outside the repository.

## Team and scope

| Member | ID | Step 3 responsibility |
| --- | --- | --- |
| Efe Çağan Akkuş | 32413 | Authentication, profile, Provider integration and theme |
| Emir Keskin | 31020 | Groups, creation/joining, membership and invitations |
| Yunus Emre Yolal | 31294 | Expenses, balances, repayments and map-linked expense data |

Step 3 coordinator: **Emir Keskin (31020)**. Every member must implement a data-connected feature and commit through their own account. Step 3 deadline: **18 December 2026, 23:59 (Europe/Istanbul)**.

## Documentation

- [Detailed app instructions](cs310_project/README.md)
- [Efe's Step 3 architecture and teammate handoff](docs/STEP3_EFE_HANDOFF.md)
- [Emir's cloud groups and invitations handoff](docs/STEP3_EMIR_HANDOFF.md)
- [Yunus's cloud expense and map handoff](docs/STEP3_YUNUS_HANDOFF.md)
- [Design decisions](TASARIM_KARARLARI.md)
- [Submitted Step 2.1 wireframes](docs/CS310_Group31_Step2.1.pdf)
- [Historical Step 2.2 checklist](docs/STEP2_2_SUBMISSION.md)
- [Historical Step 1 proposal](docs/CS310_SplitMate_Group31_Step1_Proposal.pdf)

Step 3 uses the approved shared-account scope. OCR remains deferred. The application records repayments and does not transfer money.

Repository: https://github.com/efe-akkus/cs310-project

## Step 5 status

See [the requirement audit and team plan](docs/STEP5_AUDIT_AND_PLAN.md). Account startup can now restore the authenticated UID’s cached Firestore profile, and the profile screen indicates potentially stale cached data until a server snapshot arrives. This does not yet certify main-list offline behavior or the final release build. Remaining known gaps include group/expense offline freshness indicators, the legacy large-record Shared Preferences mirror, final Android name/icon/release verification, five Step 5 bug records and the final private submission report.

Slow login and password recovery now have bounded waits, retained form input and guarded late responses. See [slow authentication verification](docs/STEP5_SLOW_AUTH_VERIFICATION.md) for retry semantics and one-test-per-commit coverage.
