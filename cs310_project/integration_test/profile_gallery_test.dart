import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:cs310_project/firebase_options.dart';
import 'package:cs310_project/models/profile_photo.dart';
import 'package:cs310_project/screens/profile_screen.dart';
import 'support/account_helpers.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Real system gallery preview, Firestore save and confirmed removal',
    (tester) async {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await FirebaseAuth.instance.signOut();
      final account = await launchAccount(tester);
      await waitFor(tester, find.text('Log in'));
      await tester.enterText(
        find.byKey(const ValueKey('auth_email')),
        testEmail,
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('auth_password')),
        testPassword,
      );
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Log in');
      await waitFor(tester, find.text('Your groups'));
      expect(
        await account.updateProfile(
          account.profile!.fullName,
          account.profile!.iban,
          '',
          photoBase64: '',
        ),
        true,
      );
      await tester.tap(find.byTooltip('My profile'));
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Edit profile');
      await tapLabel(tester, 'Choose from gallery');
      debugPrint(
        'GALLERY_PICKER_WAITING: select only the synthetic profile_avatar test image.',
      );
      // The native system picker is outside Flutter's widget tree. A human/CUA
      // selects the synthetic seeded fixture while this bounded loop waits.
      for (
        var i = 0;
        i < 750 &&
            find
                .byKey(const ValueKey('remove-profile-photo'))
                .evaluate()
                .isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
      }
      expect(
        find.byKey(const ValueKey('remove-profile-photo')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();
      final ref = FirebaseFirestore.instance
          .collection('users')
          .doc(account.user!.uid);
      final before = await ref.get(const GetOptions(source: Source.server));
      expect(before.data()?['photoBase64'], '');
      await binding.takeScreenshot('step3_gallery_01_draft');
      await tapLabel(tester, 'Save profile');
      await tapLabel(tester, 'Save profile');
      for (var i = 0; i < 100 && account.profile!.photoBase64.isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
      }
      final saved = await ref.get(const GetOptions(source: Source.server));
      final encoded = saved.data()?['photoBase64'] as String;
      expect(ProfilePhoto.decode(encoded), isNotNull);
      expect(encoded.length, lessThanOrEqualTo(ProfilePhoto.maxEncodedLength));
      expect(saved.data()?['photoUrl'], '');
      await tester.pumpAndSettle();
      await binding.takeScreenshot('step3_gallery_02_saved');
      await tapLabel(tester, 'Edit profile');
      await tapLabel(tester, 'Remove photo');
      await tester.ensureVisible(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(
        account.profile!.photoBase64,
        encoded,
        reason: 'Closing must discard the removal draft.',
      );
      await tapLabel(tester, 'Edit profile');
      await tapLabel(tester, 'Remove photo');
      await tapLabel(tester, 'Save profile');
      await tapLabel(tester, 'Save profile');
      for (var i = 0; i < 100 && account.profile!.photoBase64.isNotEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
      }
      expect(account.profile!.photoBase64, '');
      expect(
        (await ref.get(
          const GetOptions(source: Source.server),
        )).data()?['photoBase64'],
        '',
      );
      await tester.pumpAndSettle();
      expect(find.byType(EditProfileSheet), findsNothing);
      await binding.takeScreenshot('step3_gallery_03_removed');
      expect(tester.takeException(), isNull);
    },
  );
}
