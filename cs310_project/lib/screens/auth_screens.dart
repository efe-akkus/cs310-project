import 'package:flutter/material.dart';
import 'password_reset_screen.dart';
import 'package:provider/provider.dart';
import '../state/account_state.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

class AuthScreen extends StatefulWidget {
  final bool register;
  const AuthScreen({super.key, this.register = false});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final form = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  bool initialized = false;
  final password = TextEditingController();
  bool hidden = true;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!initialized) {
      if (context.read<AccountState?>() == null) email.text = efeId;
      initialized = true;
    }
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final account = context.read<AccountState?>();
    if (account?.busy == true || !form.currentState!.validate()) return;
    if (widget.register &&
        !await confirm(
          context,
          'Create account?',
          'Continue as ${name.text.trim()}?',
          action: 'Create account',
        )) {
      return;
    }
    if (!mounted) return;
    if (account == null) {
      context.read<AppState>().signIn(
        email.text,
        fullName: widget.register ? name.text : null,
      );
      if (widget.register) Navigator.pop(context);
      return;
    }
    if (widget.register) {
      await account.register(name.text, email.text, password.text);
    } else {
      await account.signIn(email.text, password.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = context.watch<AccountState?>();
    final busy =
        (account?.busy ?? false) || (account?.resettingPassword ?? false);
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: widget.register
            ? AppBar(title: const Text('Create account'))
            : null,
        body: SafeArea(
          child: PageBody(
            children: [
              Image.asset('assets/images/shared_receipt.png', height: 135),
              const SizedBox(height: 24),
              Text(
                widget.register ? 'Make sharing simpler.' : 'Welcome back.',
                style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.register
                    ? 'A name, an email, and you’re ready.'
                    : 'Your people. Your expenses. All together.',
              ),
              const SizedBox(height: 28),
              Form(
                key: form,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (account?.authError != null) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          account!.authError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (busy) const LinearProgressIndicator(),
                    if (widget.register) ...[
                      TextFormField(
                        key: const ValueKey('auth_name'),
                        controller: name,
                        decoration: const InputDecoration(
                          labelText: 'Full name',
                        ),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) => (v?.trim().length ?? 0) > 60
                            ? 'Use at most 60 characters.'
                            : requiredText(v),
                        enabled: !busy,
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      key: const ValueKey('auth_email'),
                      controller: email,
                      enabled: !busy,
                      autofillHints: const [AutofillHints.email],
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                      autocorrect: false,
                      validator: emailError,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const ValueKey('auth_password'),
                      controller: password,
                      enabled: !busy,
                      autofillHints: [
                        widget.register
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      obscureText: hidden,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          tooltip: hidden ? 'Show password' : 'Hide password',
                          icon: Icon(
                            hidden
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(() => hidden = !hidden),
                        ),
                      ),
                      validator: (v) => (v?.length ?? 0) >= 8
                          ? null
                          : 'Use at least 8 characters.',
                      onFieldSubmitted: (_) => submit(),
                    ),
                    const SizedBox(height: 24),
                    PrimaryAction(
                      busy
                          ? 'Please wait…'
                          : (widget.register ? 'Create account' : 'Log in'),
                      onPressed: busy ? null : submit,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (!widget.register && account != null)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PasswordResetScreen(initialEmail: email.text),
                          ),
                        ),
                  child: const Text('Forgot password?'),
                ),
              if (!widget.register)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => const AuthScreen(register: true),
                          ),
                        ),
                  child: const Text('New here? Create an account'),
                ),
              if (widget.register)
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text('Already registered? Log in'),
                ),
              const SizedBox(height: 24),
              Text(
                account == null
                    ? 'Course preview • No real authentication yet.\nUse any valid email and an 8-character password. Changes stay on this device.'
                    : 'Your account is secured with Firebase Authentication.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
