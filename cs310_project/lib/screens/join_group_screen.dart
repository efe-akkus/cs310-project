import 'package:flutter/material.dart';
import '../models/group_data.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

import 'group_screens.dart';

class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({super.key});
  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  final form = GlobalKey<FormState>();
  final code = TextEditingController();
  GroupInvite? found;
  String? error;
  // True while we wait for the server, so buttons cannot be pressed twice.
  bool busy = false;
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  Future<void> preview() async {
    if (busy) return;
    if (!form.currentState!.validate()) return;
    setState(() {
      busy = true;
      found = null;
      error = null;
    });
    try {
      final invite = await AppScope.read(context).findInvite(code.text);
      if (!mounted) return;
      setState(() {
        found = invite;
        error = invite == null
            ? 'Code not found. Check it or ask the owner for a new code.'
            : null;
      });
    } on StateError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> joinOrOpen(GroupInvite invite) async {
    if (busy) return;
    final app = AppScope.read(context);
    // Members only open the group; nobody is added twice.
    if (!app.isMemberOf(invite.groupId)) {
      final ok = await confirm(
        context,
        'Join ${invite.groupName}?',
        'You will be able to view its expense records.',
        action: 'Join group',
      );
      if (!ok || !mounted) return;
    }
    setState(() => busy = true);
    try {
      final group = await app.joinWithInvite(invite);
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => GroupScreen(group: group)),
      );
    } on StateError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // "3 members · TRY" in the preview; only the currency for cloud codes,
  // because people outside a group cannot read its member list.
  String details(GroupInvite invite) {
    final count = invite.memberCount;
    if (count == null) return invite.currency;
    return '$count ${count == 1 ? 'member' : 'members'} · ${invite.currency}';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final invite = found;
    return Scaffold(
      appBar: AppBar(title: const Text('Join group')),
      body: PageBody(
        children: [
          const Text('Get an invite code from the group owner.'),
          const SizedBox(height: Space.large),
          Form(
            key: form,
            // Check again while typing, so the error goes away after a fix.
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: TextFormField(
              controller: code,
              // Locked while loading, so the card always belongs to this code.
              enabled: !busy,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Invite code',
                hintText: app.previewData ? 'TRIP-7K2M' : 'SM-K7P2QX',
                errorText: error,
              ),
              validator: requiredText,
              onChanged: (_) => setState(() {
                found = null;
                error = null;
              }),
            ),
          ),
          const SizedBox(height: Space.gap),
          OutlinedButton(
            onPressed: busy ? null : preview,
            child: Text(
              busy && invite == null ? 'Please wait…' : 'Preview group',
            ),
          ),
          if (invite != null) ...[
            const SizedBox(height: Space.large),
            Card(
              child: ListTile(
                leading: const Icon(Icons.group_outlined),
                title: Text(invite.groupName),
                subtitle: Text(
                  'Owner: ${invite.ownerName}\n${details(invite)}',
                ),
              ),
            ),
            const SizedBox(height: Space.gap),
            PrimaryAction(
              busy
                  ? 'Please wait…'
                  : app.isMemberOf(invite.groupId)
                  ? 'Open group'
                  : 'Join group',
              onPressed: busy ? null : () => joinOrOpen(invite),
            ),
          ],
          const SizedBox(height: Space.large),
          Text(
            app.previewData
                ? 'Preview code: TRIP-7K2M. Codes work with data on this device only until Firebase integration.'
                : 'A group can have up to $maxGroupMembers members. You can be in as many groups as you like.',
            style: AppText.small,
          ),
        ],
      ),
    );
  }
}
