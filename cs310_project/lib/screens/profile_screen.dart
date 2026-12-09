import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/account_state.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final account = context.watch<AccountState?>();
    final profile = account?.profile ?? app.typedProfile;
    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: PageBody(
        children: [
          const SizedBox(height: 16),
          if (account?.profileLoading == true) const LinearProgressIndicator(),
          if (account?.profileError != null) ...[
            Text(
              account!.profileError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(
              onPressed: account.retryProfile,
              child: const Text('Reload profile'),
            ),
          ],
          if (app.storageError != null) Text(app.storageError!),
          Center(
            child: Avatar(profile.fullName, url: profile.photoUrl, radius: 46),
          ),
          const SizedBox(height: 20),
          Text(
            profile.fullName,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(profile.email, textAlign: TextAlign.center),
          const SizedBox(height: 28),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.account_balance_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Payment details',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(profile.iban.isEmpty ? 'No IBAN added' : profile.iban),
                  const SizedBox(height: 8),
                  Text(
                    account == null
                        ? 'Optional. Visible to fellow group members only in payment details.'
                        : 'Optional. Stored with your profile for payment details.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          PrimaryAction(
            'Edit profile',
            icon: Icons.edit_outlined,
            onPressed:
                account != null &&
                    (account.profile == null || account.savingProfile)
                ? null
                : () => openSheet(context, const EditProfileSheet()),
          ),
          const SectionLabel('Appearance'),
          Card(
            child: SwitchListTile(
              title: const Text('Dark theme'),
              subtitle: const Text('A little easier on the eyes.'),
              secondary: const Icon(Icons.dark_mode_outlined),
              value: app.dark,
              onChanged: app.setDark,
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: account?.busy == true || account?.savingProfile == true
                ? null
                : () async {
                    if (!await confirm(
                      context,
                      'Sign out?',
                      account == null
                          ? 'Your preview data stays on this device.'
                          : 'You will return to the login screen.',
                      action: 'Sign out',
                    )) {
                      return;
                    }
                    if (!context.mounted) return;
                    if (account == null) {
                      Navigator.of(context).popUntil((route) => route.isFirst);
                      app.signOut();
                    } else if (!await account.signOut() && context.mounted) {
                      toast(
                        context,
                        account.authError ??
                            'Could not sign out. Please try again.',
                      );
                    }
                  },
            icon: const Icon(Icons.logout),
            label: const Text('Sign out'),
          ),
          const SizedBox(height: 20),
          Text(
            account == null
                ? 'SplitMate · Group 31\nCourse preview • Local sample data'
                : 'SplitMate · Group 31',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class EditProfileSheet extends StatefulWidget {
  const EditProfileSheet({super.key});
  @override
  State<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<EditProfileSheet> {
  final form = GlobalKey<FormState>();
  late TextEditingController name, iban, photo;
  bool initialized = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!initialized) {
      final p = AppScope.of(context).typedProfile;
      name = TextEditingController(text: p.fullName);
      iban = TextEditingController(text: p.iban);
      photo = TextEditingController(text: p.photoUrl);
      initialized = true;
    }
  }

  @override
  void dispose() {
    name.dispose();
    iban.dispose();
    photo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final account = context.watch<AccountState?>();
    final saving = account?.savingProfile ?? false;
    return SheetBody(
      title: 'Edit profile',
      children: [
        Center(child: Avatar(name.text, url: photo.text, radius: 36)),
        const SizedBox(height: 20),
        if (account?.saveError != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              account!.saveError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (saving) const LinearProgressIndicator(),
        Form(
          key: form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            children: [
              TextFormField(
                controller: name,
                enabled: !saving,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (v) => (v?.trim().length ?? 0) > 60
                    ? 'Use at most 60 characters.'
                    : requiredText(v),
                maxLength: 60,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: photo,
                enabled: !saving,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  labelText: 'Photo URL · optional',
                  hintText: 'https://...',
                  suffixIcon: IconButton(
                    tooltip: 'Remove photo',
                    onPressed: saving
                        ? null
                        : () => setState(() => photo.clear()),
                    icon: const Icon(Icons.close),
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  final u = Uri.tryParse(v.trim());
                  return u != null && u.scheme == 'https' && u.host.isNotEmpty
                      ? null
                      : 'Use a full https image URL, or leave blank.';
                },
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: saving ? null : () => setState(() {}),
                child: const Text('Preview photo'),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: iban,
                enabled: !saving,
                decoration: const InputDecoration(labelText: 'IBAN · optional'),
                textCapitalization: TextCapitalization.characters,
                validator: ibanError,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          account == null
              ? 'Your IBAN is shown to fellow group members in payment details. Leave it blank or remove it at any time.'
              : 'Your IBAN is optional. Leave it blank or remove it at any time.',
        ),
        const SizedBox(height: 24),
        PrimaryAction(
          saving ? 'Saving…' : 'Save profile',
          onPressed: saving
              ? null
              : () async {
                  if (!form.currentState!.validate()) return;
                  if (!await confirm(
                    context,
                    'Save profile changes?',
                    'Update your name and optional payment/photo details?',
                    action: 'Save profile',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (account == null) {
                    app.updateProfile(name.text, iban.text, photo.text);
                  } else {
                    final saved = await account.updateProfile(
                      name.text,
                      iban.text,
                      photo.text,
                    );
                    if (!saved) return;
                  }
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  toast(context, 'Profile updated.');
                },
        ),
      ],
    );
  }
}
