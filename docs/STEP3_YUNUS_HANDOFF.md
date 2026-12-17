# Step 3 - Yunus expenses, balances and repayments

## Scope

Yunus owns cloud expenses, balances, recorded repayments and map-linked expense data. Group, membership and invite code work (Emir) and authentication/profile work (Efe) are unchanged.

## Data contract

Both collections live under the group, so only its members can reach them.

`groups/{groupId}/expenses/{expenseId}`

| Field | Type | Meaning |
| --- | --- | --- |
| creatorId | String | UID of the member who added it; never changes |
| description | String | 1-70 characters |
| payerId | String | UID of the member who paid; must be a group member |
| cents | int | Amount in the smallest currency unit, greater than zero |
| date | Timestamp | The day of the expense (stored at 12:00 UTC) |
| participantIds | List<String> | Members in the equal split; at least one |
| location | Map or null | Optional map pin: `label` (1-70 chars), `lat` (-90..90), `lng` (-180..180) |
| createdAt | Timestamp | Server time when added; never changes |
| updatedAt | Timestamp | Server time of every write |

`groups/{groupId}/settlements/{settlementId}`

| Field | Type | Meaning |
| --- | --- | --- |
| fromId | String | The member who paid back; always the signed-in user |
| toId | String | Another group member who received it |
| cents | int | Amount, greater than zero |
| createdAt | Timestamp | Server time when recorded |

Balances and suggested repayments are **not stored**. `ExpenseGroup.balances` and `ExpenseGroup.repayments` compute them from these two collections, so edits and deletes always give a zero-sum result. A repayment is only a record: no money is transferred.

## Code

- `lib/services/expense_service.dart`: `ExpenseRepository` interface.
- `lib/services/firestore_expense_repository.dart`: Firestore implementation, null-safe document parsing, short user-facing error messages, 15 s write timeout.
- `lib/state/app_state.dart`: a live listener per cloud group (started when the group list changes, stopped on sign-out or when leaving a group); `upsertExpense`, `deleteExpense` and `settle` write through the repository. Invalid input still fails before anything is sent. The Step 2 preview still works without a repository.
- `lib/screens/expense_screens.dart`, `group_screen.dart`: wait for the save, disable the button while saving, show errors, loading and retry. Missing member names show "Former member" instead of crashing.

## Security rules

Members of the group can read. Any member adds expenses in their own name; payer and split must be group members; only the creator edits or deletes, and cannot change creator or creation time. Repayments are recorded only by the payer, to another member, and cannot be changed or deleted. The rules were checked in the Firestore emulator (31 allow/deny cases).

Deploy from the repository root: `firebase deploy --only firestore:rules --project splitmate-cs310-group31`.

## Tests

`test/expense_cloud_test.dart`: 12 tests with an in-memory repository (listener start/stop, add/edit/delete, creator-only checks, repayments, error messages and retry, Firestore round trip with location, broken documents, zero-sum balances).

## Group map and live details

- `lib/screens/expense_map_screen.dart`: **Places** screen. Every expense with a location becomes a pin on one OpenStreetMap map; the camera fits all pins. Tapping a pin or the list row below opens the expense. Opened from "See places on map (n)" on the group's expense tab, shown only when at least one expense has a place.
- `ExpenseDetails` reads the newest copy of the expense from the live group data (`currentExpense`). Another member's edit appears while the sheet is open; a deleted expense shows "This expense was deleted." with a Close button.
- `test/expense_map_test.dart`: 4 tests (pin selection, map list opens details, empty state, live edit/delete in an open sheet).
