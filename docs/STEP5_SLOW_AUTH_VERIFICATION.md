# Step 5: slow authentication and password recovery

Issues: [#11 - slow login](https://github.com/efe-akkus/cs310-project/issues/11), [#12 - slow password recovery](https://github.com/efe-akkus/cs310-project/issues/12).

## Behavior

- Account requests have a 15-second UI deadline (`AccountState.requestTimeout`, injectable in tests). Shared registration uses the same authentication guard.
- Login does not publish intermediate Firebase auth events before its request is acknowledged. The confirmed identity is read from the auth service's current snapshot.
- Timeout stops the loading indicator and preserves the login form. Firebase futures cannot be cancelled: a stale native operation may still finish. Overlapping authentication retries are refused with a clear message until that request and its cleanup settle.
- A late successful login is not admitted to protected screens by this controller. It is signed out before another attempt is allowed. Cleanup failures keep the session hidden and tell the user to restart rather than start another overlapping sign-in.
- A reset timeout preserves the email and explains that a reset email may still arrive. Duplicate reset requests are blocked while the old native request is still pending; retry is available after it settles.
- Late results do not replace a timeout with a false success screen or overwrite a newer error. Disposed controllers do not notify widgets.
- No passwords are persisted and no reset messages are sent by the unit/widget suite.

## Independent regression tests

Each file below contains one test and is committed separately:

| File | Checks |
| --- | --- |
| `slow_login_success_test.dart` | A delayed login buffers session events until acknowledgement and prevents rapid duplicate submissions. |
| `slow_login_timeout_test.dart` | Timeout releases loading; stale identities stay hidden; late success is cleaned up before retry. |
| `slow_login_failure_test.dart` | A late error cannot replace the timeout; a subsequent login can succeed. |
| `slow_login_disposal_test.dart` | A delayed result after disposal cannot publish a session or notify widgets. |
| `slow_login_cleanup_test.dart` | Failed cleanup keeps protected state hidden and refuses unsafe retry. |
| `slow_reset_timeout_test.dart` | Timeout stops loading and suppresses duplicate requests until late success settles. |
| `slow_reset_failure_test.dart` | Late reset errors are observed without overwriting the timeout; retry recovers. |
| `slow_login_widget_test.dart` | Timeout preserves email/password inputs, removes loading, and permits a safe retry after cleanup. |
| `slow_reset_widget_test.dart` | Recovery timeout preserves email; late success does not falsely confirm; a later retry succeeds. |

Tests use controlled pending fake services; no external network or live Firebase is used in `test/`. The full suite passes 153 tests and static analysis is clean. This is a deterministic slow-response simulation, not an OS-level network-throttling experiment.

Normal live Firebase login/profile loading is also checked separately using the existing native `profile_offline_prime_test.dart` with private synthetic-account credentials outside Git. See the Step 5 audit for remaining release and whole-device network checks.

## Commit traceability

- Login fix: https://github.com/efe-akkus/cs310-project/commit/db7f22a
- Password recovery fix: https://github.com/efe-akkus/cs310-project/commit/011e60b

- `slow_login_success_test.dart`: [9ddf330](https://github.com/efe-akkus/cs310-project/commit/9ddf330b1a60ff07d44ecfcd47f128ca9c7e0bf8)
- `slow_login_timeout_test.dart`: [8889503](https://github.com/efe-akkus/cs310-project/commit/8889503a148533a49e20dd938b14be41ce06159e)
- `slow_login_failure_test.dart`: [d772ad4](https://github.com/efe-akkus/cs310-project/commit/d772ad455cca132e2c0483adf4ae8999482627cc)
- `slow_login_disposal_test.dart`: [cea18b2](https://github.com/efe-akkus/cs310-project/commit/cea18b2c6c60daf9ae5d249d4a56ac92448525fd)
- `slow_login_cleanup_test.dart`: [a400a85](https://github.com/efe-akkus/cs310-project/commit/a400a85191f9474e58297cdda319df8ec64d3575)
- `slow_reset_timeout_test.dart`: [9129eb0](https://github.com/efe-akkus/cs310-project/commit/9129eb0f45d9ec0600fd7eca39f60fc973cedd7a)
- `slow_reset_failure_test.dart`: [8d60232](https://github.com/efe-akkus/cs310-project/commit/8d602321a9827a94a429069509d88707ab381be5)
- `slow_login_widget_test.dart`: [e8cf237](https://github.com/efe-akkus/cs310-project/commit/e8cf237f28cd5870c5d795fa49eb78a87cbb0942)
- `slow_reset_widget_test.dart`: [919cce0](https://github.com/efe-akkus/cs310-project/commit/919cce028414febb76302ff25966943cc1235b4d)
