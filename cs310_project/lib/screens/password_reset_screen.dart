import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/account_state.dart';
import '../widgets/common.dart';

class PasswordResetScreen extends StatefulWidget {
  final String initialEmail;
  const PasswordResetScreen({super.key, this.initialEmail = ''});
  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final form = GlobalKey<FormState>();
  late final email = TextEditingController(text: widget.initialEmail);
  bool sent = false;
  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final account = context.read<AccountState>();
    if (account.resettingPassword || sent || !form.currentState!.validate()) {
      return;
    }
    final success = await account.sendPasswordReset(email.text);
    if (mounted && success) setState(() => sent = true);
  }

  @override
  Widget build(BuildContext context) {
    final account = context.watch<AccountState>();
    final busy = account.resettingPassword;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Reset password')),
        body: PageBody(
          children: [
            Text(
              sent ? 'Check your inbox' : 'Forgot your password?',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 16),
            if (sent) ...[
              Semantics(
                liveRegion: true,
                child: Text(
                  'If an account exists for this email, you will receive a password reset link. Check your spam folder too.',
                ),
              ),
              const SizedBox(height: 24),
              PrimaryAction(
                'Back to log in',
                onPressed: () => Navigator.pop(context),
              ),
            ] else ...[
              const Text(
                'Enter your account email to request a password reset link.',
              ),
              const SizedBox(height: 24),
              Form(
                key: form,
                child: TextFormField(
                  key: const ValueKey('reset_email'),
                  controller: email,
                  enabled: !busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Email'),
                  validator: emailError,
                  onFieldSubmitted: (_) => submit(),
                ),
              ),
              const SizedBox(height: 16),
              if (account.resetError != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(
                    account.resetError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (busy) const LinearProgressIndicator(),
              PrimaryAction(
                busy ? 'Sending…' : 'Send reset link',
                onPressed: busy ? null : submit,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
