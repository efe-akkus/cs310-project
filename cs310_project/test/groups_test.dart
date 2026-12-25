// Tests for the group part of SplitMate:
// my groups list, creating a group, joining with a code, members and invites.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cs310_project/models/group_data.dart';
import 'package:cs310_project/models/ledger.dart';
import 'package:cs310_project/models/user_profile.dart';
import 'package:cs310_project/services/expense_service.dart';
import 'package:cs310_project/services/group_service.dart';
import 'package:cs310_project/state/app_state.dart';
import 'package:cs310_project/screens/group_screens.dart';
import 'package:cs310_project/screens/group_members_view.dart';

const ayseId = 'ayse@example.com';

// Opens one screen in a phone sized window (390 x 844).
Future<void> openScreen(
  WidgetTester tester,
  AppState app,
  Widget screen,
) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    AppScope(
      state: app,
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

// Taps a button inside the open confirm dialog.
Future<void> tapInDialog(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(AlertDialog), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

// The members view is shown inside a scrolling page in the app.
Widget membersPage(AppState app) => Scaffold(
  body: ListView(
    children: [GroupMembersView(group: app.findCode('TRIP-7K2M')!)],
  ),
);

// Works like the cloud, but each answer comes when the test wants it.
class SlowGroups implements GroupRepository {
  final groups = StreamController<List<GroupData>>.broadcast();
  final invite = Completer<GroupInvite?>();
  final savedNames = <String>[];
  final saves = <Completer<void>>[];

  @override
  Stream<List<GroupData>> watchMyGroups(String uid) => groups.stream;

  @override
  Future<GroupInvite?> findInvite(String code) => invite.future;

  @override
  Future<void> updateMyInfo(String groupId, String uid, MemberInfo me) {
    savedNames.add(me.name);
    final save = Completer<void>();
    saves.add(save);
    return save.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class SlowExpenses implements ExpenseRepository {
  final expenses = StreamController<List<Expense>>.broadcast();

  @override
  Stream<List<Expense>> watchExpenses(String groupId) => expenses.stream;

  @override
  Stream<List<Settlement>> watchSettlements(String groupId) =>
      const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Changes the name in the profile, like saving the profile screen.
void setName(AppState app, String name) {
  app.applyAccount(
    const AuthIdentity(uid: 'ayse'),
    UserProfile(uid: 'ayse', email: ayseId, fullName: name),
  );
}

const cloudGroup = GroupData(
  id: 'g1',
  name: 'Erasmus',
  currency: 'EUR',
  ownerId: 'ayse',
  inviteCode: 'SM-ABCDEF',
  members: {'ayse': MemberInfo(name: 'Ayşe')},
);

void main() {
  group('Creating a group (state)', () {
    test('new group has a trimmed name, the currency and the owner', () async {
      final app = AppState();
      app.signIn(emirId);
      final g = await app.createGroup('  Dorm 4B  ', 'EUR');
      expect(g.name, 'Dorm 4B');
      expect(g.currency, 'EUR');
      expect(g.owner, emirId);
      expect(g.members, {emirId: 'Emir Keskin'});
      expect(app.myGroups.contains(g), true);
    });

    test('empty group name is not accepted', () async {
      final app = AppState();
      app.signIn(emirId);
      final before = app.groups.length;
      await expectLater(app.createGroup('   ', 'TRY'), throwsStateError);
      expect(app.groups.length, before);
    });
  });

  group('Invite codes (state)', () {
    test('codes look like SM-XXXXXX and every character can be used', () {
      final app = AppState();
      final used = <String>{};
      for (int i = 0; i < 2000; i++) {
        final code = app.inviteCode();
        // No I, O, 0 or 1 inside the code.
        expect(code, matches(RegExp(r'^SM-[A-HJ-NP-Z2-9]{6}$')));
        used.addAll(code.substring(3).split(''));
      }
      // The old code never used '9'.
      expect(used.contains('9'), true);
      expect(used.length, AppState.inviteCodeChars.length);
    });

    test('every new group gets a different code', () async {
      final app = AppState();
      app.signIn(emirId);
      for (int i = 0; i < 200; i++) {
        await app.createGroup('Group $i', 'TRY');
      }
      final codes = app.groups.map((g) => g.code).toSet();
      expect(codes.length, app.groups.length);
    });

    test('findCode ignores upper/lower case and spaces around the code', () {
      final app = AppState();
      expect(app.findCode('TRIP-7K2M')?.name, 'Weekend trip');
      expect(app.findCode('  trip-7k2m ')?.name, 'Weekend trip');
      expect(app.findCode('TRIP-0000'), null);
    });

    test('only the owner can reset; old code stops, members stay', () async {
      final app = AppState();
      final trip = app.findCode('TRIP-7K2M')!; // Efe is the owner
      app.signIn(yunusId);
      await expectLater(app.resetInviteCode(trip), throwsStateError);
      expect(trip.code, 'TRIP-7K2M');

      app.signIn(efeId);
      await app.resetInviteCode(trip);
      expect(trip.code, isNot('TRIP-7K2M'));
      expect(app.findCode('TRIP-7K2M'), null);
      expect(app.findCode(trip.code), trip);
      expect(trip.members.length, 3);
    });
  });

  group('Joining a group (state)', () {
    test('new user joins with the code; joining twice adds only once', () {
      final app = AppState();
      app.signIn(ayseId, fullName: 'Ayşe Yılmaz');
      expect(app.myGroups, isEmpty);
      final trip = app.findCode('TRIP-7K2M')!;
      app.join(trip);
      app.join(trip);
      expect(trip.members.length, 4);
      expect(trip.members[ayseId], 'Ayşe Yılmaz');
      expect(app.myGroups.map((g) => g.name).toList(), ['Weekend trip']);
    });

    test(
      'members, the new code and favorites are kept after restart',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final first = AppState(prefs);
        first.signIn(efeId);
        final trip = first.findCode('TRIP-7K2M')!;
        await first.resetInviteCode(trip);
        final newCode = trip.code;
        first.signIn(ayseId, fullName: 'Ayşe Yılmaz');
        first.join(first.findCode(newCode)!);
        first.toggleFavorite(trip.id);
        await first.save();

        // A new AppState reads the saved data, like opening the app again.
        final second = AppState(prefs);
        second.signIn(ayseId);
        expect(second.myGroups.length, 1);
        expect(second.myGroups.first.code, newCode);
        expect(second.isFavorite(trip.id), true);
        expect(second.findCode('TRIP-7K2M'), null);
      },
    );
  });

  group('Order of my groups (state)', () {
    test(
      'favorites first, then names A-Z (upper/lower case does not matter)',
      () async {
        final app = AppState();
        app.signIn(emirId);
        await app.createGroup('apartment', 'TRY');
        final zoo = await app.createGroup('Zoo day', 'TRY');
        expect(app.myGroups.map((g) => g.name).toList(), [
          'apartment',
          'Flatmates',
          'Weekend trip',
          'Zoo day',
        ]);
        app.toggleFavorite(zoo.id);
        expect(app.myGroups.first.name, 'Zoo day');
      },
    );

    test('Turkish letters are sorted next to the similar letter', () async {
      final app = AppState();
      app.signIn(ayseId, fullName: 'Ayşe Yılmaz');
      for (final name in ['Zoo', 'Şile', 'İzmir', 'Dinner', 'Çeşme', 'Tatil']) {
        await app.createGroup(name, 'TRY');
      }
      expect(app.myGroups.map((g) => g.name).toList(), [
        'Çeşme',
        'Dinner',
        'İzmir',
        'Şile',
        'Tatil',
        'Zoo',
      ]);
    });

    test('a favorite belongs to one user only', () {
      final app = AppState();
      app.signIn(efeId);
      app.toggleFavorite('trip');
      expect(app.isFavorite('trip'), true);
      app.signIn(yunusId);
      expect(app.isFavorite('trip'), false);
      expect(app.myGroups.first.name, 'Flatmates');
    });
  });

  group('My info in the groups', () {
    late SlowGroups cloud;
    late AppState app;

    setUp(() async {
      cloud = SlowGroups();
      app = AppState.authenticated(null, groupRepository: cloud);
      setName(app, 'Ayşe');
      cloud.groups.add([cloudGroup]);
      await pumpEventQueue();
    });

    test('a change made during another save is saved after it', () async {
      setName(app, 'Ayşe Y.');
      setName(app, 'Ayşe Yılmaz');
      expect(cloud.savedNames, ['Ayşe Y.']);
      cloud.saves.first.complete();
      await pumpEventQueue();
      expect(cloud.savedNames, ['Ayşe Y.', 'Ayşe Yılmaz']);
    });

    test('a failed save is not repeated again and again', () async {
      setName(app, 'Ayşe Y.');
      cloud.saves.first.completeError(Exception('no internet'));
      await pumpEventQueue();
      expect(cloud.savedNames, ['Ayşe Y.']);
    });
  });

  group('Create group screen', () {
    testWidgets('empty name shows an error that goes away after typing', (
      tester,
    ) async {
      final app = AppState();
      app.signIn(emirId);
      await openScreen(tester, app, const CreateGroupScreen());
      await tester.tap(find.widgetWithText(FilledButton, 'Create group'));
      await tester.pumpAndSettle();
      expect(find.text('Please fill in this field.'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);

      await tester.enterText(find.byType(TextFormField), 'Dorm');
      await tester.pumpAndSettle();
      expect(find.text('Please fill in this field.'), findsNothing);
    });

    testWidgets('chosen currency is saved and the invite code is shown', (
      tester,
    ) async {
      final app = AppState();
      app.signIn(emirId);
      await openScreen(tester, app, const CreateGroupScreen());
      await tester.enterText(find.byType(TextFormField), 'Erasmus');
      await tester.tap(find.text('TRY'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('EUR').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create group'));
      await tester.pumpAndSettle();
      expect(find.text('Erasmus · EUR'), findsOneWidget);
      await tapInDialog(tester, 'Create group');

      final g = app.groups.last;
      expect(g.name, 'Erasmus');
      expect(g.currency, 'EUR');
      expect(g.owner, emirId);
      // The new group opens with the invite sheet on top.
      expect(find.text('Copy invite code'), findsOneWidget);
      expect(find.text(g.code), findsOneWidget);
    });

    testWidgets('Cancel in the dialog does not create a group', (tester) async {
      final app = AppState();
      app.signIn(emirId);
      final before = app.groups.length;
      await openScreen(tester, app, const CreateGroupScreen());
      await tester.enterText(find.byType(TextFormField), 'Erasmus');
      await tester.tap(find.widgetWithText(FilledButton, 'Create group'));
      await tester.pumpAndSettle();
      await tapInDialog(tester, 'Cancel');
      expect(app.groups.length, before);
      expect(find.byType(CreateGroupScreen), findsOneWidget);
    });
  });

  group('Join group screen', () {
    testWidgets('unknown code shows an error', (tester) async {
      final app = AppState();
      app.signIn(ayseId, fullName: 'Ayşe Yılmaz');
      await openScreen(tester, app, const JoinGroupScreen());
      await tester.enterText(find.byType(TextFormField), 'ABCD-2345');
      await tester.tap(find.text('Preview group'));
      await tester.pumpAndSettle();
      expect(
        find.text('Code not found. Check it or ask the owner for a new code.'),
        findsOneWidget,
      );
      expect(find.widgetWithText(FilledButton, 'Join group'), findsNothing);
    });

    testWidgets('empty code error goes away after typing', (tester) async {
      final app = AppState();
      app.signIn(ayseId, fullName: 'Ayşe Yılmaz');
      await openScreen(tester, app, const JoinGroupScreen());
      await tester.tap(find.text('Preview group'));
      await tester.pumpAndSettle();
      expect(find.text('Please fill in this field.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), 'TRIP');
      await tester.pumpAndSettle();
      expect(find.text('Please fill in this field.'), findsNothing);
    });

    testWidgets('code cannot be changed while the group is loading', (
      tester,
    ) async {
      final cloud = SlowGroups();
      final app = AppState.authenticated(null, groupRepository: cloud);
      bool codeEnabled() =>
          tester.widget<TextField>(find.byType(TextField)).enabled!;

      await openScreen(tester, app, const JoinGroupScreen());
      await tester.enterText(find.byType(TextFormField), 'SM-ABCDEF');
      await tester.tap(find.text('Preview group'));
      await tester.pump();
      expect(codeEnabled(), false);

      cloud.invite.complete(
        const GroupInvite(
          code: 'SM-ABCDEF',
          groupId: 'g1',
          groupName: 'Erasmus',
          ownerName: 'Ayşe',
          currency: 'EUR',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Erasmus'), findsOneWidget);
      expect(codeEnabled(), true);
    });

    testWidgets('new user previews TRIP-7K2M and joins the group', (
      tester,
    ) async {
      final app = AppState();
      app.signIn(ayseId, fullName: 'Ayşe Yılmaz');
      await openScreen(tester, app, const JoinGroupScreen());
      await tester.enterText(find.byType(TextFormField), 'TRIP-7K2M');
      await tester.tap(find.text('Preview group'));
      await tester.pumpAndSettle();
      expect(find.text('Weekend trip'), findsOneWidget);
      expect(find.textContaining('3 members · TRY'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Join group'));
      await tester.pumpAndSettle();
      await tapInDialog(tester, 'Join group');

      expect(app.findCode('TRIP-7K2M')!.members.containsKey(ayseId), true);
      // The group page (with the bottom tabs) is open now.
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('a member who enters the code again only opens the group', (
      tester,
    ) async {
      final app = AppState();
      app.signIn(efeId);
      await openScreen(tester, app, const JoinGroupScreen());
      await tester.enterText(find.byType(TextFormField), 'TRIP-7K2M');
      await tester.tap(find.text('Preview group'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Open group'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(app.findCode('TRIP-7K2M')!.members.length, 3);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });

  group('Invite sheet', () {
    testWidgets(
      'copy puts the code on the clipboard and says so in the sheet',
      (tester) async {
        // Remember what the app sends to the clipboard.
        String? clipboard;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              clipboard = (call.arguments as Map)['text'] as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        final app = AppState();
        app.signIn(efeId); // Efe owns Weekend trip
        await openScreen(tester, app, membersPage(app));
        await tester.tap(find.text('Invite members'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy invite code'));
        await tester.pumpAndSettle();

        expect(clipboard, 'TRIP-7K2M');
        // The message must be inside the sheet, not hidden behind it.
        expect(
          find.descendant(
            of: find.byType(BottomSheet),
            matching: find.text('Invite code copied.'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('reset shows a new code and the old one stops working', (
      tester,
    ) async {
      final app = AppState();
      app.signIn(efeId);
      final trip = app.findCode('TRIP-7K2M')!;
      await openScreen(tester, app, membersPage(app));
      await tester.tap(find.text('Invite members'));
      await tester.pumpAndSettle();
      expect(find.text('TRIP-7K2M'), findsOneWidget);

      await tester.tap(find.text('Reset invite code'));
      await tester.pumpAndSettle();
      await tapInDialog(tester, 'Reset code');

      expect(find.text('TRIP-7K2M'), findsNothing);
      expect(find.text(trip.code), findsOneWidget);
      expect(
        find.text('New code created. The old code no longer works.'),
        findsOneWidget,
      );
      expect(app.findCode('TRIP-7K2M'), null);
      expect(trip.members.length, 3);
    });
  });

  group('Members view', () {
    testWidgets('owner sees everyone and the invite button', (tester) async {
      final app = AppState();
      app.signIn(efeId);
      await openScreen(tester, app, membersPage(app));
      expect(find.text('3 joined members'), findsOneWidget);
      expect(find.text('Group owner · You'), findsOneWidget);
      expect(find.text('Member'), findsNWidgets(2));
      expect(find.text('Invite members'), findsOneWidget);
    });

    testWidgets('a normal member does not see the invite button', (
      tester,
    ) async {
      final app = AppState();
      app.signIn(yunusId);
      await openScreen(tester, app, membersPage(app));
      expect(find.text('Group owner'), findsOneWidget);
      expect(find.text('Member · You'), findsOneWidget);
      expect(find.text('Invite members'), findsNothing);
    });

    testWidgets('a group with one person says "1 joined member"', (
      tester,
    ) async {
      final app = AppState();
      app.signIn(ayseId, fullName: 'Ayşe Yılmaz');
      final g = await app.createGroup('Erasmus', 'EUR');
      await openScreen(
        tester,
        app,
        Scaffold(
          body: ListView(children: [GroupMembersView(group: g)]),
        ),
      );
      expect(find.text('1 joined member'), findsOneWidget);
    });
  });

  group('My groups screen', () {
    testWidgets('a new group says "1 member", not "1 members"', (tester) async {
      final app = AppState();
      app.signIn(ayseId, fullName: 'Ayşe Yılmaz');
      await app.createGroup('Erasmus', 'EUR');
      await openScreen(tester, app, const GroupsScreen());
      expect(find.textContaining('1 member · EUR'), findsOneWidget);
      expect(find.textContaining('1 members'), findsNothing);
    });

    testWidgets('total waits for the expenses and shows a load error', (
      tester,
    ) async {
      final cloud = SlowGroups();
      final cloudExpenses = SlowExpenses();
      final app = AppState.authenticated(
        null,
        groupRepository: cloud,
        expenseRepository: cloudExpenses,
      );
      setName(app, 'Ayşe');
      cloud.groups.add([cloudGroup]);
      await tester.pump();
      await openScreen(tester, app, const GroupsScreen());
      expect(find.textContaining('Loading total'), findsOneWidget);
      expect(find.textContaining('0.00'), findsNothing);

      cloudExpenses.expenses.add([]);
      await tester.pumpAndSettle();
      expect(find.textContaining('Total EUR 0.00'), findsOneWidget);

      cloudExpenses.expenses.addError(Exception('no internet'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Total could not be loaded'), findsOneWidget);
      expect(find.textContaining('0.00'), findsNothing);
    });

    testWidgets('every group has the same group icon', (tester) async {
      final app = AppState();
      app.signIn(efeId);
      await openScreen(tester, app, const GroupsScreen());
      expect(find.byIcon(Icons.groups_outlined), findsNWidgets(2));
    });

    testWidgets('tapping the star moves a group to the top', (tester) async {
      final app = AppState();
      app.signIn(efeId);
      await openScreen(tester, app, const GroupsScreen());
      double topOf(String name) => tester.getTopLeft(find.text(name)).dy;
      // Without favorites the list is A-Z.
      expect(topOf('Flatmates') < topOf('Weekend trip'), true);

      final tripCard = find.widgetWithText(Card, 'Weekend trip');
      await tester.tap(
        find.descendant(
          of: tripCard,
          matching: find.byTooltip('Favorite group'),
        ),
      );
      await tester.pumpAndSettle();
      expect(app.isFavorite('trip'), true);
      expect(topOf('Weekend trip') < topOf('Flatmates'), true);
    });
  });
}
