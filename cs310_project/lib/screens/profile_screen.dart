import '../theme/app_theme.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../services/profile_photo_picker.dart';
import '../models/profile_photo.dart';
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
          const SizedBox(height: Space.gap),
          if (account?.profileLoading == true) const LinearProgressIndicator(),
          if (account?.profileError != null) ...[
            Text(account!.profileError!, style: AppText.error(context)),
            TextButton(
              onPressed: account.retryProfile,
              child: const Text('Reload profile'),
            ),
          ],
          if (profile.fromCache)
            const Card(
              key: ValueKey('profile-cache-notice'),
              child: ListTile(
                leading: Icon(Icons.cloud_off_outlined),
                title: Text('Showing saved profile'),
                subtitle: Text(
                  'These details may be out of date. They refresh when the server is available.',
                ),
              ),
            ),
          if (app.storageError != null) Text(app.storageError!),
          Center(
            child: Avatar(
              profile.fullName,
              url: profile.photoUrl,
              photoBase64: profile.photoBase64,
              radius: 46,
            ),
          ),
          const SizedBox(height: Space.section),
          Text(
            profile.fullName,
            textAlign: TextAlign.center,
            style: AppText.title(context),
          ),
          const SizedBox(height: Space.small),
          Text(profile.email, textAlign: TextAlign.center),
          const SizedBox(height: Space.extraLarge),
          Card(
            child: Padding(
              padding: Space.content,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.account_balance_outlined),
                      const SizedBox(width: Space.medium),
                      Expanded(
                        child: Text(
                          'Payment details',
                          style: AppText.subtitle(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.gap),
                  Text(profile.iban.isEmpty ? 'No IBAN added' : profile.iban),
                  const SizedBox(height: Space.small),
                  Text(
                    account == null
                        ? 'Optional. Visible to fellow group members only in payment details.'
                        : 'Optional. Stored with your profile for payment details.',
                    style: AppText.small,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.gap),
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
          const SizedBox(height: Space.large),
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
          const SizedBox(height: Space.section),
          Text(
            account == null
                ? 'SplitMate · Group 31\nCourse preview • Local sample data'
                : 'SplitMate · Group 31',
            textAlign: TextAlign.center,
            style: AppText.small,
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
  late TextEditingController name, iban;
  late ProfilePhotoPicker picker;
  String photoUrl = '', photoBase64 = '';
  String? selectionError;
  bool initialized = false, picking = false;
  int selectionRevision = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!initialized) {
      final profile = AppScope.of(context).typedProfile;
      name = TextEditingController(text: profile.fullName);
      iban = TextEditingController(text: profile.iban);
      photoUrl = profile.photoUrl;
      photoBase64 = profile.photoBase64;
      picker =
          context.read<AccountState?>()?.photoPicker ??
          DeviceProfilePhotoPicker();
      initialized = true;
      unawaited(recoverSelection());
    }
  }

  Future<void> recoverSelection() async {
    final uid = AppScope.read(context).userId;
    final revision = selectionRevision;
    try {
      final recovered = await picker.recover(uid);
      if (!mounted ||
          AppScope.read(context).userId != uid ||
          recovered == null ||
          revision != selectionRevision) {
        return;
      }
      setState(() {
        photoBase64 = recovered.base64;
        photoUrl = '';
      });
    } catch (error) {
      if (mounted) setState(() => selectionError = photoError(error));
    }
  }

  Future<void> choosePhoto() async {
    if (picking) return;
    selectionRevision++;
    final uid = AppScope.read(context).userId;
    setState(() {
      picking = true;
      selectionError = null;
    });
    try {
      final chosen = await picker.pick(uid);
      if (!mounted || AppScope.read(context).userId != uid || chosen == null) {
        return;
      }
      if (ProfilePhoto.decode(chosen.base64) == null) {
        setState(
          () => selectionError =
              'This photo is invalid or too large. Choose another photo.',
        );
        return;
      }
      setState(() {
        photoBase64 = chosen.base64;
        photoUrl = '';
      });
    } catch (error) {
      if (mounted) setState(() => selectionError = photoError(error));
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  void dispose() {
    name.dispose();
    iban.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final account = context.watch<AccountState?>();
    final saving = account?.savingProfile ?? false;
    final blocked = saving || picking;
    return SheetBody(
      title: 'Edit profile',
      children: [
        Center(
          child: Avatar(
            name.text,
            url: photoUrl,
            photoBase64: photoBase64,
            radius: 44,
          ),
        ),
        const SizedBox(height: Space.gap),
        OutlinedButton.icon(
          key: const ValueKey('choose-profile-photo'),
          onPressed: blocked ? null : choosePhoto,
          icon: picking
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.photo_library_outlined),
          label: Text(picking ? 'Preparing photo…' : 'Choose from gallery'),
        ),
        if (photoUrl.isNotEmpty || photoBase64.isNotEmpty)
          TextButton.icon(
            key: const ValueKey('remove-profile-photo'),
            onPressed: blocked
                ? null
                : () => setState(() {
                    selectionRevision++;
                    photoUrl = '';
                    photoBase64 = '';
                    selectionError = null;
                  }),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remove photo'),
          ),
        const Text(
          'Optional. Your photo will be saved when you save your profile.',
          textAlign: TextAlign.center,
          style: AppText.small,
        ),
        const SizedBox(height: Space.gap),
        if (selectionError != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(selectionError!, style: AppText.error(context)),
          ),
          const SizedBox(height: Space.medium),
        ],
        if (account?.saveError != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(account!.saveError!, style: AppText.error(context)),
          ),
          const SizedBox(height: Space.medium),
        ],
        if (saving) const LinearProgressIndicator(),
        Form(
          key: form,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            children: [
              TextFormField(
                controller: name,
                enabled: !blocked,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: (v) => (v?.trim().length ?? 0) > 60
                    ? 'Use at most 60 characters.'
                    : requiredText(v),
                maxLength: 60,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: Space.gap),
              TextFormField(
                controller: iban,
                enabled: !blocked,
                decoration: const InputDecoration(labelText: 'IBAN · optional'),
                textCapitalization: TextCapitalization.characters,
                validator: ibanError,
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.medium),
        const Text(
          'Your IBAN is optional. Leave it blank or remove it at any time.',
        ),
        const SizedBox(height: Space.large),
        PrimaryAction(
          saving ? 'Saving…' : 'Save profile',
          onPressed: blocked
              ? null
              : () async {
                  if (!form.currentState!.validate()) return;
                  if (!await confirm(
                    context,
                    'Save profile changes?',
                    'Update your name and optional photo/payment details?',
                    action: 'Save profile',
                  )) {
                    return;
                  }
                  if (!context.mounted) return;
                  if (account == null) {
                    app.updateProfile(
                      name.text,
                      iban.text,
                      photoUrl,
                      photoBase64: photoBase64,
                    );
                  } else {
                    final saved = await account.updateProfile(
                      name.text,
                      iban.text,
                      photoUrl,
                      photoBase64: photoBase64,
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
