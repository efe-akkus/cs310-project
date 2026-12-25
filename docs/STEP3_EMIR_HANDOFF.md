# Step 3 - Emir groups, members and invite codes

## Scope

Emir owns groups: creating a group, joining with an invite code, the member list and resetting the code. Accounts and profiles (Efe) and expenses, balances and repayments (Yunus) are separate parts.

## Data contract

`groups/{groupId}` - the id is random and given by Firestore.

| Field | Type | Meaning |
| --- | --- | --- |
| name | String | 1-40 characters |
| currency | String | TRY, EUR, USD or GBP |
| ownerId | String | UID of the member who made the group |
| inviteCode | String | The current invite code |
| memberIds | List<String> | UIDs of the members in joining order, at most 12 |
| members | Map | UID -> `name`, `photoBase64`, `iban`, `joinCode` |
| createdAt | Timestamp | Server time when created |
| updatedAt | Timestamp | Server time of every write |

`inviteCodes/{code}` - the document id is the code itself, for example `SM-K7P2QX`.

| Field | Type | Meaning |
| --- | --- | --- |
| groupId | String | The group this code opens |
| groupName, ownerName, currency | String | Shown before joining |
| createdAt | Timestamp | Server time when created |

Why it is like this:

- `memberIds` is a list because Firestore can search in a list with `arrayContains`. This is how we find "my groups".
- Profiles in `users/{uid}` are private. Members still need to see each other's name and photo, and the IBAN for payments, so a small copy is kept in the group.
- `joinCode` is the code the member used to join. The rules compare it with the group's current code.
- A person outside the group cannot read the group, so the preview comes from `inviteCodes`.

## Code

- `lib/models/group_data.dart`: `GroupData`, `MemberInfo`, `GroupInvite` and the invite code functions. Missing or wrong fields become empty text instead of crashing.
- `lib/services/group_service.dart`: `GroupRepository` interface. Tests use a fake one, so they do not need Firebase.
- `lib/services/firestore_group_repository.dart`: the Firestore version. Creating, joining and resetting use transactions, so the group and its code are saved together or not at all.
- `lib/state/app_state.dart`: listens to my groups and updates the screens with Provider. When a member changes their profile, the new info is copied to their groups.
- Screens: `groups_screen.dart`, `create_group_screen.dart`, `join_group_screen.dart`, `invite_sheet.dart`, `group_members_view.dart`. They never call Firebase directly.

Invite codes do not use I, O, 0 and 1 because they are easy to mix up.

## Security rules

- Only members can read a group.
- The creator is the owner and the only member at the start.
- A new person can add only themself, and must know the current code.
- A member can change only their own name, photo and IBAN.
- Only the owner can reset the code. The old code stops working and the members stay.
- An invite code can be read only by typing the full code. Nobody can list the codes.
- Groups cannot be deleted.

## Tests

- `test/groups_test.dart`: 30 tests for sorting, creating, joining, members, invite codes, load errors and profile changes.
- `test/responsive_test.dart`: the group screens on small and large phones, light and dark.
- Manual check on the real Firebase project with two accounts: join with a code, reset the code, try the old code.
- There is no automatic test for the live Firestore rules of groups.

## Known limits

- At most 12 members, because the photos are in the group document and a document can be at most 1 MB.
- If the owner changes their name, the join preview shows the old name until the code is reset.
- Leaving a group, removing a member and deleting a group are not available.
