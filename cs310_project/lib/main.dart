import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_options.dart';
import 'services/firebase_account_service.dart';
import 'services/firestore_expense_repository.dart';
import 'services/firestore_group_repository.dart';
import 'state/account_state.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'screens/auth_screens.dart';
import 'screens/group_screens.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences? preferences;
  try {
    preferences = await SharedPreferences.getInstance();
  } catch (_) {
    // Cloud accounts still work; the UI reports an unavailable local setting store.
  }
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    final account = AccountState(
      auth: FirebaseAuthService(FirebaseAuth.instance),
      repository: FirestoreProfileRepository(FirebaseFirestore.instance),
    );
    final app = AppState.authenticated(
      preferences,
      groupRepository: FirestoreGroupRepository(FirebaseFirestore.instance),
      expenseRepository: FirestoreExpenseRepository(FirebaseFirestore.instance),
    );
    if (preferences == null) {
      app.storageError =
          'Appearance preferences cannot be saved on this device.';
    }
    runApp(SplitMateApp(state: app, account: account));
  } catch (_) {
    runApp(
      MaterialApp(
        theme: AppTheme.build(Brightness.light),
        home: Scaffold(
          body: SafeArea(
            child: PageBody(
              children: [
                const SizedBox(height: 80),
                const Text(
                  'SplitMate could not start',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Check the Firebase setup and your connection, then try again.',
                ),
                const SizedBox(height: 24),
                PrimaryAction('Try again', onPressed: main),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SplitMateApp extends StatefulWidget {
  final AppState state;

  /// Omitted only by the isolated Step 2 preview tests and screenshot tour.
  final AccountState? account;
  const SplitMateApp({super.key, required this.state, this.account});
  @override
  State<SplitMateApp> createState() => _SplitMateAppState();
}

class _SplitMateAppState extends State<SplitMateApp> {
  void _syncAccount() =>
      widget.state.applyAccount(widget.account!.user, widget.account!.profile);
  @override
  void initState() {
    super.initState();
    if (widget.account != null) {
      _syncAccount();
      widget.account!.addListener(_syncAccount);
    }
  }

  @override
  void didUpdateWidget(covariant SplitMateApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account != widget.account ||
        oldWidget.state != widget.state) {
      oldWidget.account?.removeListener(_syncAccount);
      if (widget.account != null) {
        _syncAccount();
        widget.account!.addListener(_syncAccount);
      }
    }
  }

  @override
  void dispose() {
    widget.account?.removeListener(_syncAccount);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget view = ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) => MaterialApp(
        // A different session gets an entirely new Navigator. Protected routes
        // cannot remain underneath login, including after an external sign-out.
        key: ValueKey(widget.account?.user?.uid ?? 'signed-out'),
        title: 'SplitMate',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.build(Brightness.light),
        darkTheme: AppTheme.build(Brightness.dark),
        themeMode: widget.state.dark ? ThemeMode.dark : ThemeMode.light,
        home: widget.account == null
            ? (widget.state.signedIn
                  ? const GroupsScreen()
                  : const AuthScreen())
            : const _AccountGate(),
      ),
    );
    if (widget.account != null) {
      view = ChangeNotifierProvider<AccountState>.value(
        value: widget.account!,
        child: view,
      );
    }
    return AppScope(state: widget.state, child: view);
  }
}

class _AccountGate extends StatelessWidget {
  const _AccountGate();
  @override
  Widget build(BuildContext context) {
    final account = context.watch<AccountState>();
    if (account.restoringSession || account.profileLoading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 20),
              Text('Loading your account…'),
            ],
          ),
        ),
      );
    }
    if (account.user == null) return const AuthScreen();
    if (account.profile == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Your profile')),
        body: PageBody(
          children: [
            const SizedBox(height: 40),
            const Text(
              'Your account is signed in.',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Text(account.profileError ?? 'Your profile is not available yet.'),
            const SizedBox(height: 24),
            PrimaryAction('Reload profile', onPressed: account.retryProfile),
            TextButton(
              onPressed: account.busy ? null : account.signOut,
              child: const Text('Sign out'),
            ),
            if (account.authError != null) Text(account.authError!),
          ],
        ),
      );
    }
    return const GroupsScreen();
  }
}
