import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:cs310_project/main.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/models/profile_photo.dart';
import 'package:cs310_project/services/account_service.dart';
import 'package:cs310_project/services/profile_photo_picker.dart';
import 'package:cs310_project/state/account_state.dart';
import 'package:cs310_project/state/app_state.dart';
import 'package:cs310_project/widgets/common.dart';
import 'support/account_fakes.dart';

void main() {
  const user = AuthIdentity(
    uid: 'photo-owner',
    email: 'photo@example.com',
    displayName: 'Efe',
  );
  final sample = ProfilePhoto(
    prepareProfilePhoto(img.encodePng(img.Image(width: 20, height: 20))),
  );
  late FakeAuthService auth;
  late FakeProfileRepository repository;
  late FakeProfilePhotoPicker picker;
  late AccountState account;
  late AppState app;
  Future<void> tap(WidgetTester tester, String text) async {
    final target = find
        .ancestor(
          of: find.text(text),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        )
        .last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> launch(WidgetTester tester, {bool existingPhoto = false}) async {
    auth = FakeAuthService(user);
    repository = FakeProfileRepository();
    if (existingPhoto) {
      repository.data[user.uid] = UserProfile(
        uid: user.uid,
        email: user.email,
        fullName: 'Efe',
        photoBase64: sample.base64,
      );
    }
    picker = FakeProfilePhotoPicker();
    account = AccountState(
      auth: auth,
      repository: repository,
      photoPicker: picker,
    );
    app = AppState.authenticated(null);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      account.dispose();
      app.dispose();
      await auth.close();
      await repository.close();
    });
    await tester.pumpWidget(SplitMateApp(state: app, account: account));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('My profile'));
    await tester.pumpAndSettle();
    await tap(tester, 'Edit profile');
  }

  testWidgets(
    'Gallery selection previews locally and only saves after confirmation',
    (tester) async {
      await launch(tester);
      picker.selected = sample;
      await tap(tester, 'Choose from gallery');
      expect(repository.writes, 0);
      expect(account.profile!.photoBase64, '');
      expect(
        tester.widget<Avatar>(find.byType(Avatar).last).photoBase64,
        sample.base64,
      );
      await tap(tester, 'Save profile');
      expect(repository.writes, 0);
      await tap(tester, 'Save profile');
      expect(repository.data[user.uid]!.photoBase64, sample.base64);
      expect(account.profile!.photoUrl, '');
    },
  );
  testWidgets('Cancel gallery and close editor preserve the saved photo', (
    tester,
  ) async {
    await launch(tester, existingPhoto: true);
    await tap(tester, 'Choose from gallery');
    expect(
      tester.widget<Avatar>(find.byType(Avatar).last).photoBase64,
      sample.base64,
    );
    await tester.ensureVisible(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(account.profile!.photoBase64, sample.base64);
    expect(repository.writes, 0);
  });
  testWidgets(
    'Denied gallery access shows retry guidance without changing the photo',
    (tester) async {
      await launch(tester, existingPhoto: true);
      picker.failure = PlatformException(code: 'photo_access_denied');
      await tap(tester, 'Choose from gallery');
      expect(find.textContaining('device settings'), findsOneWidget);
      expect(account.profile!.photoBase64, sample.base64);
      expect(repository.writes, 0);
    },
  );
  testWidgets('Photo processing disables save until selection finishes', (
    tester,
  ) async {
    await launch(tester);
    picker.pending = Completer<ProfilePhoto?>();
    await tester.ensureVisible(
      find.byKey(const ValueKey('choose-profile-photo')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('choose-profile-photo')));
    await tester.pump();
    final save = find.widgetWithText(FilledButton, 'Save profile');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    picker.pending!.complete(sample);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    expect(repository.writes, 0);
  });
  testWidgets(
    'Failed photo save keeps the draft for retry and leaves stored profile unchanged',
    (tester) async {
      await launch(tester);
      picker.selected = sample;
      await tap(tester, 'Choose from gallery');
      repository.writeFailure = const AccountFailure(
        'Photo save failed. Try again.',
      );
      await tap(tester, 'Save profile');
      await tap(tester, 'Save profile');
      expect(find.text('Photo save failed. Try again.'), findsOneWidget);
      expect(account.profile!.photoBase64, '');
      expect(
        tester.widget<Avatar>(find.byType(Avatar).last).photoBase64,
        sample.base64,
      );
      repository.writeFailure = null;
      await tap(tester, 'Save profile');
      await tap(tester, 'Save profile');
      expect(account.profile!.photoBase64, sample.base64);
    },
  );
  testWidgets(
    'Removing a photo is a draft until confirmed, then restores initials',
    (tester) async {
      await launch(tester, existingPhoto: true);
      await tap(tester, 'Remove photo');
      expect(account.profile!.photoBase64, sample.base64);
      await tap(tester, 'Save profile');
      await tap(tester, 'Save profile');
      expect(account.profile!.photoBase64, '');
      expect(repository.data[user.uid]!.photoBase64, '');
      await tester.scrollUntilVisible(
        find.byType(Avatar),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Avatar>(find.byType(Avatar).first).photoBase64, '');
    },
  );
}
