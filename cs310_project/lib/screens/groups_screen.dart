import 'package:flutter/material.dart';
import '../models/ledger.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'profile_screen.dart';

import 'group_screens.dart';

class GroupsScreen extends StatelessWidget {
  const GroupsScreen({super.key});

  // The total is only right after the expenses have arrived. Before that
  // it would say 0.00, so we show a short text instead.
  String totalText(AppState app, ExpenseGroup g) {
    if (app.groupError != null || app.ledgerError(g.id) != null) {
      return 'Total could not be loaded';
    }
    if (app.groupsLoading || app.ledgerLoading(g.id)) {
      return 'Loading total…';
    }
    return 'Total ${money(g.total, g.currency)}';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('SplitMate'),
        actions: [
          IconButton(
            tooltip: 'My profile',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
            ),
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: PageBody(
        children: [
          Text(
            'Hi, ${app.name.split(' ').first}.',
            style: AppText.bigTitle(context),
          ),
          const SizedBox(height: Space.small),
          const Text('Good company. Clear balances.'),
          const SizedBox(height: Space.section),
          ClipRRect(
            borderRadius: BorderRadius.circular(Space.radius),
            child: Image.network(
              'https://images.unsplash.com/photo-1513635269975-59663e0ac1ad?w=1000&auto=format&fit=crop&q=80',
              height: 120,
              width: double.infinity,
              fit: BoxFit.cover,
              semanticLabel: 'City trip inspiration',
              errorBuilder: (_, e, s) => Image.asset(
                'assets/images/shared_receipt.png',
                height: 120,
                fit: BoxFit.cover,
              ),
            ),
          ),
          const SectionLabel('Your groups'),
          if (app.storageError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.medium),
              child: Text(app.storageError!, style: AppText.error(context)),
            ),
          if (app.groupError != null) ...[
            Text(app.groupError!, style: AppText.error(context)),
            TextButton(
              onPressed: app.retryGroups,
              child: const Text('Try again'),
            ),
          ],
          // The first list from Firestore is on its way.
          if (app.groupsLoading && app.myGroups.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: Space.large),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (app.myGroups.isEmpty && app.groupError == null)
            const EmptyState(
              'Start with your people',
              'Create a group or use an invite code to join one.',
            ),
          for (final g in app.myGroups)
            Card(
              // The order changes when a group is favorited, so each card
              // gets a key and Flutter does not mix the cards up.
              key: ValueKey(g.id),
              child: ListTile(
                contentPadding: const EdgeInsets.all(Space.gap),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => GroupScreen(group: g),
                  ),
                ),
                leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
                title: Text(g.name, style: AppText.bold),
                subtitle: Text(
                  '${g.members.length} ${g.members.length == 1 ? 'member' : 'members'} · ${g.currency}\n${totalText(app, g)}',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: app.isFavorite(g.id)
                      ? 'Remove favorite'
                      : 'Favorite group',
                  onPressed: () => app.toggleFavorite(g.id),
                  icon: Icon(
                    app.isFavorite(g.id)
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                  ),
                ),
              ),
            ),
          const SizedBox(height: Space.medium),
          PrimaryAction(
            'Create group',
            icon: Icons.add,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const CreateGroupScreen(),
              ),
            ),
          ),
          const SizedBox(height: Space.medium),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const JoinGroupScreen()),
            ),
            icon: const Icon(Icons.group_add_outlined),
            label: const Text('Join with invite code'),
          ),
          const SizedBox(height: Space.gap),
          Text(
            app.previewData
                ? 'Preview data is saved on this device. Accounts and cross-device sharing will connect in Step 3.'
                : app.groupRepository == null
                ? 'Group previews currently stay on this device.'
                : 'Your groups are saved to your account and update live for every member.',
            style: AppText.small,
          ),
        ],
      ),
    );
  }
}
