import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:cs310_project/firebase_options.dart';
import 'package:cs310_project/main.dart' as entry;
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/services/firebase_account_service.dart';
import 'support/account_helpers.dart';
import 'support/offline_profile_helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Fresh offline process restores cached profile then refreshes a remote edit',
    (tester) async {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final auth = FirebaseAuth.instance;
      expect(
        auth.currentUser?.email,
        testEmail,
        reason: 'Run the prime test first without uninstalling the app.',
      );
      final uid = auth.currentUser!.uid;
      final primary = FirebaseFirestore.instance;
      await primary.disableNetwork();
      FirebaseProfileDocumentStore? remoteStore;
      UserProfile? original;
      FirebaseAuth? remoteAuth;
      var changed = false;
      try {
        // This is a separate native process. No online login or profile fetch is
        // performed before the app's account gate restores the on-disk cache.
        await entry.main();
        await waitFor(tester, find.text('Your groups'));
        final app = tester.widget<entry.SplitMateApp>(
          find.byType(entry.SplitMateApp),
        );
        final account = app.account!;
        await waitUntil(tester, () => account.profile?.fromCache == true);
        final cachedName = account.profile!.fullName;
        await tester.tap(find.byTooltip('My profile'));
        await settleProfileScreen(tester);
        expect(find.text(cachedName), findsOneWidget);
        expect(find.text('Showing saved profile'), findsOneWidget);
        await binding.takeScreenshot('step5_profile_02_offline_restart');

        // A separate Firebase app acts as another online device. Only the primary
        // app's Firestore transport is disabled; this is not an OS-wide outage.
        final remoteApp = await Firebase.initializeApp(
          name: 'offline-profile-editor',
          options: DefaultFirebaseOptions.currentPlatform,
        );
        remoteAuth = FirebaseAuth.instanceFor(app: remoteApp);
        await remoteAuth.signInWithEmailAndPassword(
          email: testEmail,
          password: testPassword,
        );
        remoteStore = FirebaseProfileDocumentStore(
          FirebaseFirestore.instanceFor(app: remoteApp),
        );
        final server = await FirebaseFirestore.instanceFor(app: remoteApp)
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.server));
        original = UserProfile.fromJson(uid, server.data());
        final newName = original.fullName == 'Connection restored demo'
            ? 'Refreshed demo profile'
            : 'Connection restored demo';
        final updated = original.edit(
          name: newName,
          iban: original.iban,
          photo: original.photoUrl,
        );
        await remoteStore.update(updated);
        changed = true;
        await tester.pump(const Duration(seconds: 1));
        expect(account.profile!.fullName, cachedName);
        expect(account.profile!.fromCache, true);
        expect(find.text(newName), findsNothing);
        await primary.enableNetwork();
        await waitUntil(
          tester,
          () =>
              account.profile?.fullName == newName &&
              account.profile?.fromCache == false,
        );
        await settleProfileScreen(tester);
        expect(find.text(newName), findsOneWidget);
        expect(find.text('Showing saved profile'), findsNothing);
        await binding.takeScreenshot('step5_profile_03_reconnected');
        expect(tester.takeException(), isNull);
      } finally {
        await primary.enableNetwork();
        if (changed && remoteStore != null && original != null) {
          await remoteStore.update(original);
        }
        await remoteAuth?.signOut();
      }
    },
  );
}
