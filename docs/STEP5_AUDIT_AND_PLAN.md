# Step 5 audit and implementation plan

Specification: CS310 Project Step 5, Persistence, Testing and Final Build. Deadline: 4 January 2027, 23:59; no late submissions.

This is a source audit plus automated fake-backed checks, not a claim that every device/offline/release scenario has passed. The baseline was `c44c117`. Step 3 evidence remains historical.

## Requirement audit

| Requirement | Finding | Remaining work |
| --- | --- | --- |
| Main data survives restart | Groups, expenses and settlements use Firestore; earlier native checks verified server CRUD and restart. | Recheck create/update/delete after restart in the final Android release. |
| Theme plus another local state | Theme and UID-scoped favorites already use Shared Preferences. | Explicitly verify cloud-session favorites after restart, malformed settings and account switch. An extra profile draft is optional, not required to satisfy this item. |
| Suitable storage for records | Production `AppState.save` still serializes whole groups/ledgers to Shared Preferences. | Move/remove this legacy large-record mirror; retain only small settings/favorites there. Use Firestore's native document cache for records. |
| Missing/invalid data | Model defaults and malformed-record tests exist. | Audit restoration of persisted preferences and final offline empty/error states. |
| Previously loaded main list offline | Firestore native cache is available, but profile startup always required a transaction. | Efe's first fix removes the profile gate blocker. Group/expense cached list behavior still needs explicit implementation review and device testing. |
| Stale-data indication and reconnect | Group/expense snapshots discard metadata; no whole-list stale notice. | Add list-level cache/freshness state and metadata updates. The profile now has its own cached-data notice. |
| Bounded network actions | Group/expense writes and profile transactions have time limits. | Test offline save/delete and reconnect semantics. Account auth/reset deadlines and late-response guards are now covered by independent regression tests; see STEP5_SLOW_AUTH_VERIFICATION.md. |
| No previous-account cached display | UID-scoped queries, listener cancellation and cleared memory exist. | New cached-profile widget test verifies account switch. Group/expense and physical-device cache isolation still need final checks. |
| Automated tests | Existing tests already exceed 3 unit + 2 widget minimum. | Keep tests offline/fake-backed; each member must add their own Step 5 test. Include persistence/cache coverage and final output screenshot. |
| Five fixed bugs as Issues | Prior issues/commits must not be assumed to satisfy fixes made in this step. | Record at least five actual Step 5 fixes with issue-to-commit links. Efe's first is #10. |
| Stability and analysis | Existing small-screen and account/form tests exist. | Recheck invalid input, offline, quick taps, logout/back, long text and device flows. Remove remaining debug prints in other services. |
| Android release | Main manifest already declares INTERNET; pubspec has 1.0.0+1; debug signing is acceptable. Launcher label remains `cs310_project`; launcher assets have not been verified as custom. No local `v1.0` tag was present. | Set SplitMate name/custom icon, verify version, build and run release APK, then publish APK as a `v1.0` GitHub Release from the final submitted commit. Do not commit the APK. |
| Submission | README/Step 3 artifacts exist; Step 5 report not yet prepared. | Complete known-bug/setup notes and `CS310_Group31_Step5.pdf` with release link, final SHA, private test account, required sections, offline/test/release screenshots and coordinator. |

## Proposed team split (not a new confirmed assignment)

- **Efe:** account/profile offline startup and cache provenance; profile cache warning/reconnect; account isolation tests; bounded account operations and a genuine account/profile bug fix with a test. Do not introduce a separate large profile cache in Shared Preferences.
- **Emir:** group-list cache metadata/offline notice, UID-scoped favorites and local restoration; remove legacy large group serialization from preferences; group reconnect/isolation tests.
- **Yunus:** offline expense/settlement lists, cache consistency after CRUD and failed/queued writes, map/offline behavior and ledger tests.
- **Shared final work:** at least five real bug issues, Android name/icon/build/release, end-to-end device audit, README, screenshots and private PDF. Confirm Step 5 coordinator with the team before reporting one.

Each member must commit at least one test AND a bug fix or persistence/cache/build implementation through their own account. Documentation alone is insufficient.

## Efe: first implemented work package

Issue: https://github.com/efe-akkus/cs310-project/issues/10

- `FirestoreProfileRepository` first reads `users/{authenticated UID}` from Firestore's local cache. A usable matching profile unlocks the account gate without a network transaction.
- A missing, malformed or mismatched-email cache entry retains the normal transactional server path. Permission errors are not silently converted to offline success.
- Snapshot metadata is observed (`includeMetadataChanges: true`). Transient `UserProfile.fromCache` is never written into the remote document.
- Profile UI labels cached data as potentially stale; a server snapshot clears the notice, including metadata-only refreshes.
- Firebase SDK details sit behind `ProfileDocumentStore`; automated tests use a fake store, not live Firebase or sealed SDK-class impersonation.
- Six new tests: cached startup; invalid/missing/foreign cache; unavailable versus denied cache; metadata-only refresh; cached account/profile UI and refreshed name; sign-out and second-account isolation.
- Removed auth-service debug prints.

### Checks and limits

All 144 unit/widget tests passed; analyzer result is recorded with the fix commit. New tests are network independent. Native iOS profile restart/reconnect tests now pass using the real Firestore cache and a separately connected writer. The primary Firestore client transport is disabled, not the OS network. Full-device network-off behavior and Android release screenshots remain pending. A cached profile notice is not a replacement for group/expense list-level offline indication.

## Next Efe checks

1. On a demo account, load profile/groups online, disable network and restart; verify cached entry and list access. Reconnect and verify updates. Never use personal account data for artifacts.
2. Recheck account switch while offline; no earlier user's name, photo or group should appear.
3. Completed controlled slow auth/reset checks: bounded 15-second UI waits, guarded late sessions, safe retry and retained form input. See STEP5_SLOW_AUTH_VERIFICATION.md.
4. Reproduce delayed Android gallery recovery overwriting a newer selection's error state, then fix with a dedicated regression test if confirmed.

## Native profile offline verification

Two separate integration test processes passed on iPhone 17 Pro (iOS 26.4):

1. `profile_offline_prime_test.dart`: authenticates a synthetic demo user online, waits for a server-backed profile, checks the local Firestore cache and leaves the installed app/session intact.
2. `profile_offline_reconnect_test.dart`: starts a fresh native process with the restored session, disables the primary Firestore client's network before launching the app, opens the cached profile and checks its stale-data notice. A separate online Firebase app updates the synthetic profile. The primary remains unchanged until its network is enabled, then receives the new name and removes the notice. Cleanup restores the original server profile and re-enables the primary connection.

This verifies native cache persistence and reconnect handling for the profile. It does not claim an OS-wide airplane-mode test, main-list offline completeness, Android release verification or offline profile editing. Production profile saves still require server acknowledgement.

Screenshots are produced under ignored `cs310_project/screenshots/`: `step5_profile_01_online.png`, `step5_profile_02_offline_restart.png`, `step5_profile_03_reconnected.png`. Use private synthetic-account credentials outside Git.

Slow authentication work adds two separately tracked bugs (#11 and #12) and nine independent fake-backed tests. The current full suite passes 153 tests. This does not complete the group-wide five-bug/release requirement.

## Offline profile save and explicit reconnect retry

Tracked bug: [#13](https://github.com/efe-akkus/cs310-project/issues/13).

The native test reproduced a save remaining busy for over 45 seconds while the primary Firestore client was offline. A transaction's SDK timeout alone did not bound the returned future. Profile updates now first require a server read and share a 15-second budget across that read and the transaction. The transaction callback also checks the remaining budget before starting its write.

- `test/offline_profile_save_test.dart` uses a controlled fake to verify that a failed offline save leaves confirmed cached data unchanged, blocks duplicate submissions and permits a later successful retry.
- `integration_test/profile_offline_save_retry_test.dart` disables the primary Firebase client's transport, edits a synthetic profile, verifies a bounded error with the draft retained, and uses a separate online client to prove the server name and timestamp did not change. After reconnecting, an explicit retry must close the editor and update the server, confirmed by both clients. Cleanup restores the original synthetic profile.
- This is an explicit retry flow, not automatic background synchronization or offline queued profile editing. OS-wide network loss and the final Android release still require their separate checks.
- Run native integration checks with private synthetic credentials supplied through `--dart-define-from-file` and `--keep-app-running`. Credentials and generated screenshots are not committed.

Full unit/widget suite after this fix: **154 passed**, static analysis clean. The unit test and native integration scenario are separate commits; actual commit timestamps are spaced at least five minutes apart as requested.
