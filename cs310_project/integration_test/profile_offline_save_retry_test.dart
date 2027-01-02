import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:cs310_project/firebase_options.dart';
import 'package:cs310_project/main.dart' as entry;
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/screens/profile_screen.dart';
import 'package:cs310_project/services/firebase_account_service.dart';
import 'support/account_helpers.dart';
import 'support/offline_profile_helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Offline profile save keeps the draft and reconnect retry reaches the server',
    (tester) async {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final auth = FirebaseAuth.instance;
      final primary = FirebaseFirestore.instance;
      await primary.enableNetwork();
      if (auth.currentUser?.email != testEmail) {
        await auth.signInWithEmailAndPassword(
          email: testEmail,
          password: testPassword,
        );
      }
      final uid = auth.currentUser!.uid;
      final reference = primary.collection('users').doc(uid);
      final initial = await reference.get(
        const GetOptions(source: Source.server),
      );
      final original = UserProfile.fromJson(uid, initial.data());
      final draftName = original.fullName == 'Offline save retry demo'
          ? 'Profile retry demo'
          : 'Offline save retry demo';
      final originalStamp = initial.data()?['updatedAt'];
      var attemptedOnlineSave = false;
      FirebaseAuth? verifierAuth;
      try {
        await entry.main();
        await waitFor(tester, find.text('Your groups'));
        final app = tester.widget<entry.SplitMateApp>(
          find.byType(entry.SplitMateApp),
        );
        final account = app.account!;
        await waitUntil(tester, () => account.profile?.fromCache == false);
        await primary.disableNetwork();
        await waitUntil(tester, () => account.profile?.fromCache == true);
        await tester.tap(find.byTooltip('My profile'));
        await settleProfileScreen(tester);
        await tapLabel(tester, 'Edit profile');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, draftName);
        await tapLabel(tester, 'Save profile');
        await tapLabel(tester, 'Save profile');
        await waitUntil(
          tester,
          () => account.saveError != null && !account.savingProfile,
        );
        await settleProfileScreen(tester);
        expect(find.byType(EditProfileSheet), findsOneWidget);
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField).first)
              .controller!
              .text,
          draftName,
        );
        expect(account.profile!.fullName, original.fullName);
        expect(account.profile!.fromCache, true);
        expect(find.text(account.saveError!), findsOneWidget);
        await binding.takeScreenshot('step5_profile_save_01_offline_error');

        // Read the server through a separately connected client while the primary
        // remains offline; a failed transaction must not queue a profile write.
        final verifierApp = await Firebase.initializeApp(
          name: 'offline-save-verifier',
          options: DefaultFirebaseOptions.currentPlatform,
        );
        verifierAuth = FirebaseAuth.instanceFor(app: verifierApp);
        await verifierAuth.signInWithEmailAndPassword(
          email: testEmail,
          password: testPassword,
        );
        final server = await FirebaseFirestore.instanceFor(app: verifierApp)
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.server));
        expect(server.data()?['fullName'], original.fullName);
        expect(server.data()?['updatedAt'], originalStamp);
        await primary.enableNetwork();
        await waitUntil(tester, () => account.profile?.fromCache == false);
        expect(
          tester
              .widget<TextFormField>(find.byType(TextFormField).first)
              .controller!
              .text,
          draftName,
        );
        attemptedOnlineSave = true;
        await tapLabel(tester, 'Save profile');
        await tapLabel(tester, 'Save profile');
        await waitUntil(
          tester,
          () =>
              !account.savingProfile && account.profile?.fullName == draftName,
        );
        await settleProfileScreen(tester);
        expect(find.byType(EditProfileSheet), findsNothing);
        expect(account.saveError, isNull);
        final saved = await reference.get(
          const GetOptions(source: Source.server),
        );
        final independentlySaved =
            await FirebaseFirestore.instanceFor(app: verifierApp)
                .collection('users')
                .doc(uid)
                .get(const GetOptions(source: Source.server));
        expect(independentlySaved.data()?['fullName'], draftName);
        expect(saved.data()?['fullName'], draftName);
        expect(saved.data()?['updatedAt'], isNot(originalStamp));
        await binding.takeScreenshot('step5_profile_save_02_retry_saved');
        expect(tester.takeException(), isNull);
      } finally {
        await primary.enableNetwork();
        if (attemptedOnlineSave) {
          await FirebaseProfileDocumentStore(primary).update(original);
        }
        await verifierAuth?.signOut();
      }
    },
  );
}
