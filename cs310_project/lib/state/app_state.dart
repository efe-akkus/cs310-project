import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../models/user_profile.dart';
import '../models/ledger.dart';
import '../models/group_data.dart';
import '../services/group_service.dart';
import '../services/firestore_group_repository.dart' show groupErrorMessage;
import '../services/expense_service.dart';
import '../services/firestore_expense_repository.dart' show expenseErrorMessage;

const efeId = 'efe.akkus@sabanciuniv.edu';
const emirId = 'emir@example.com';
const yunusId = 'yunus@example.com';

class AppState extends ChangeNotifier {
  final SharedPreferences? preferences;
  final bool previewData;

  /// Firestore groups. Null in the Step 2 preview, where groups stay on the device.
  final GroupRepository? groupRepository;
  StreamSubscription<List<GroupData>>? _groupSubscription;
  // The last Firestore copy of each of my groups, by group id.
  final Map<String, GroupData> _cloudGroups = {};
  // Groups where my name/photo/IBAN is being saved right now.
  final Set<String> _savingMyInfo = {};
  bool groupsLoading = false;

  /// Firestore expenses and repayments. Null in the Step 2 preview.
  final ExpenseRepository? expenseRepository;
  // Live expense/repayment listeners, by group id.
  final Map<String, List<StreamSubscription<Object?>>> _ledgerSubscriptions =
      {};
  // Groups whose expenses have not arrived yet, and load errors by group id.
  final Set<String> _ledgerLoading = {};
  final Map<String, String> _ledgerErrors = {};
  String? groupError;
  UserProfile? _accountProfile;
  String userId = efeId;
  bool signedIn = false;
  bool dark = false;
  String? storageError;
  Map<String, Map<String, String>> profiles = {
    efeId: {'name': 'Efe Çağan Akkuş', 'iban': '', 'photo': ''},
    emirId: {'name': 'Emir Keskin', 'iban': '', 'photo': ''},
    yunusId: {'name': 'Yunus Emre Yolal', 'iban': '', 'photo': ''},
  };
  List<ExpenseGroup> groups = [];
  Set<String> favorites = {};
  AppState([this.preferences])
    : previewData = true,
      groupRepository = null,
      expenseRepository = null {
    _seed();
    _restore();
  }

  /// Production sessions start empty. Group/expense cloud integration belongs
  /// to the other members; no Step 2 sample records are shown to real users.
  AppState.authenticated(
    this.preferences, {
    this.groupRepository,
    this.expenseRepository,
  }) : previewData = false {
    userId = '';
    profiles.clear();
    dark = preferences?.getBool('splitmate.theme.dark') ?? false;
  }

  UserProfile get typedProfile =>
      _accountProfile ??
      UserProfile(
        uid: userId,
        email: userId,
        fullName: profile['name'] ?? '',
        iban: profile['iban'] ?? '',
        photoUrl: profile['photo'] ?? '',
        photoBase64: profile['photoBase64'] ?? '',
      );

  /// Adapter for the existing group screens until their Firestore work lands.
  /// All keys are Firebase UIDs in production, not email addresses.
  void applyAccount(AuthIdentity? identity, UserProfile? value) {
    final nextId = identity?.uid ?? '';
    if (nextId != userId) {
      userId = nextId;
      groups.clear();
      profiles.clear();
      favorites.clear();
      storageError = null;
      final raw = preferences?.getString('splitmate.local-features.$nextId');
      if (nextId.isNotEmpty && raw != null) {
        try {
          final json = jsonDecode(raw) as Map<String, dynamic>;
          groups = (json['groups'] as List)
              .map((g) => ExpenseGroup.fromJson(g))
              .toList();
          favorites = Set<String>.from(json['favorites'] ?? []);
        } catch (_) {
          storageError = 'Local group preview could not be restored.';
        }
      }
      // Start (or after sign-out, stop) the Firestore group list.
      _listenToGroups();
    }
    signedIn = identity != null;
    _accountProfile = value;
    if (value != null && value.uid == userId) {
      profiles[userId] = {
        'name': value.fullName,
        'iban': value.iban,
        'photo': value.photoUrl,
        'photoBase64': value.photoBase64,
      };
      for (final group in myGroups) {
        group.members[userId] = value.fullName;
      }
      // Copy a changed name/photo/IBAN into my Firestore groups too.
      _shareMyInfo();
    }
    notifyListeners();
  }

  void _seed() {
    final people = {
      efeId: 'Efe Çağan Akkuş',
      emirId: 'Emir Keskin',
      yunusId: 'Yunus Emre Yolal',
    };
    groups = [
      ExpenseGroup(
        id: 'trip',
        name: 'Weekend trip',
        currency: 'TRY',
        owner: efeId,
        code: 'TRIP-7K2M',
        members: {...people},
        expenses: [
          Expense(
            id: 'dinner',
            creator: efeId,
            description: 'Dinner together',
            payer: efeId,
            cents: 30000,
            date: DateTime(2026, 11, 18),
            participants: people.keys.toList(),
            location: const ExpenseLocation(
              'Karaköy, Istanbul',
              41.024,
              28.977,
            ),
          ),
          Expense(
            id: 'coffee',
            creator: emirId,
            description: 'Coffee stop',
            payer: emirId,
            cents: 15000,
            date: DateTime(2026, 11, 19),
            participants: people.keys.toList(),
          ),
        ],
      ),
      ExpenseGroup(
        id: 'flat',
        name: 'Flatmates',
        currency: 'TRY',
        owner: emirId,
        code: 'FLAT-8P3Q',
        members: {...people},
      ),
    ];
  }

  Map<String, String> get profile =>
      profiles[userId] ?? const {'name': '', 'iban': '', 'photo': ''};
  String get name => profile['name']!;
  List<ExpenseGroup> get myGroups {
    final result = groups.where((g) => g.members.containsKey(userId)).toList();
    result.sort((a, b) {
      // Favorite groups are shown first.
      final aFavorite = isFavorite(a.id);
      final bFavorite = isFavorite(b.id);
      if (aFavorite && !bFavorite) return -1;
      if (!aFavorite && bFavorite) return 1;
      // Then A-Z.
      return _sortName(a.name).compareTo(_sortName(b.name));
    });
    return result;
  }

  // The name used only for sorting. Lower case, so "apartment" does not go
  // after "Zoo". Turkish letters become the similar letter, so "Çeşme" is
  // next to C and not after Z.
  String _sortName(String name) {
    const similar = {
      'ç': 'c',
      'ğ': 'g',
      'ı': 'i',
      'ö': 'o',
      'ş': 's',
      'ü': 'u',
    };
    String result = name.replaceAll('İ', 'i').toLowerCase();
    for (final letter in similar.entries) {
      result = result.replaceAll(letter.key, letter.value);
    }
    return result;
  }

  void _restore() {
    final raw = preferences?.getString('splitmate.v1');
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      profiles = (j['profiles'] as Map).map(
        (k, v) => MapEntry(k.toString(), Map<String, String>.from(v)),
      );
      groups = (j['groups'] as List)
          .map((g) => ExpenseGroup.fromJson(g))
          .toList();
      dark = j['dark'] == true;
      favorites = Set<String>.from(j['favorites'] ?? []);
    } catch (_) {
      storageError =
          'Saved preview data could not be loaded. Sample data is shown.';
      _seed();
    }
  }

  Future<void> save() async {
    notifyListeners();
    if (!previewData) {
      try {
        final themeSaved = await preferences?.setBool(
          'splitmate.theme.dark',
          dark,
        );
        if (themeSaved == false) throw StateError('theme write failed');
        if (userId.isNotEmpty) {
          final saved = await preferences?.setString(
            'splitmate.local-features.$userId',
            jsonEncode({
              'groups': groups.map((g) => g.toJson()).toList(),
              'favorites': favorites.toList(),
            }),
          );
          if (saved == false) throw StateError('write failed');
        }
        storageError = null;
      } catch (_) {
        storageError = 'Your changes could not be saved on this device.';
        notifyListeners();
      }
      return;
    }
    try {
      final ok = await preferences?.setString(
        'splitmate.v1',
        jsonEncode({
          'profiles': profiles,
          'groups': groups.map((g) => g.toJson()).toList(),
          'dark': dark,
          'favorites': favorites.toList(),
        }),
      );
      if (ok == false) throw StateError('write failed');
      storageError = null;
    } catch (_) {
      storageError =
          'Changes are available this session but could not be saved on this device.';
      notifyListeners();
    }
  }

  void signIn(String email, {String? fullName}) {
    if (!previewData) {
      throw StateError('Use AccountState for Firebase authentication.');
    }
    userId = email.trim().toLowerCase();
    profiles.putIfAbsent(
      userId,
      () => {
        'name': fullName ?? email.split('@').first,
        'iban': '',
        'photo': '',
      },
    );
    if (fullName != null) profiles[userId]!['name'] = fullName.trim();
    signedIn = true;
    save();
  }

  void signOut() {
    signedIn = false;
    notifyListeners();
  }

  void setDark(bool value) {
    dark = value;
    save();
  }

  bool isFavorite(String id) => favorites.contains('$userId/$id');
  void toggleFavorite(String id) {
    final key = '$userId/$id';
    favorites.contains(key) ? favorites.remove(key) : favorites.add(key);
    save();
  }

  // ---------- Groups, joining and invite codes ----------

  // Letters for invite codes. The list is in models/group_data.dart.
  static const inviteCodeChars = inviteCodeLetters;

  // A code for the Step 2 preview, unique among the groups on this device.
  // Firestore groups get their code from the repository instead.
  String inviteCode() {
    String code;
    do {
      code = randomInviteCode();
      // Two groups must never share a code, so try again if it is taken.
    } while (findCode(code) != null);
    return code;
  }

  Future<ExpenseGroup> createGroup(String name, String currency) async {
    // The form already checks this, but the state should not allow it either.
    if (name.trim().isEmpty) {
      throw StateError('Enter a group name.');
    }
    final repository = groupRepository;
    if (repository == null) {
      // Step 2 preview: the group stays on this device.
      final g = ExpenseGroup(
        id: newId(),
        name: name.trim(),
        currency: currency,
        owner: userId,
        code: inviteCode(),
        members: {userId: this.name},
      );
      groups.add(g);
      save();
      return g;
    }
    try {
      final data = await repository.createGroup(
        uid: userId,
        name: name.trim(),
        currency: currency,
        me: _myInfo(),
      );
      return _addCloudGroup(data);
    } catch (error) {
      throw StateError(groupErrorMessage(error));
    }
  }

  // Step 2 preview only: searches the groups on this device.
  ExpenseGroup? findCode(String code) {
    for (final g in groups) {
      if (g.code == code.trim().toUpperCase()) return g;
    }
    return null;
  }

  // Step 2 preview only: joins a group on this device.
  void join(ExpenseGroup group) {
    group.members[userId] = name;
    save();
  }

  /// Looks up an invite code. Returns null if no group uses it.
  Future<GroupInvite?> findInvite(String code) async {
    final repository = groupRepository;
    if (repository == null) {
      final g = findCode(code);
      if (g == null) return null;
      return GroupInvite(
        code: g.code,
        groupId: g.id,
        groupName: g.name,
        ownerName: g.members[g.owner] ?? '',
        currency: g.currency,
        memberCount: g.members.length,
      );
    }
    try {
      return await repository.findInvite(code);
    } catch (error) {
      throw StateError(groupErrorMessage(error));
    }
  }

  bool isMemberOf(String groupId) {
    final g = _findGroup(groupId);
    return g != null && g.members.containsKey(userId);
  }

  /// Joins the group of the invite and returns it.
  /// A member who uses the code again only gets the group back.
  Future<ExpenseGroup> joinWithInvite(GroupInvite invite) async {
    final existing = _findGroup(invite.groupId);
    if (existing != null && existing.members.containsKey(userId)) {
      return existing;
    }
    final repository = groupRepository;
    if (repository == null) {
      if (existing == null) throw StateError('Code not found.');
      join(existing);
      return existing;
    }
    try {
      final data = await repository.joinGroup(invite, userId, _myInfo());
      return _addCloudGroup(data);
    } catch (error) {
      throw StateError(groupErrorMessage(error));
    }
  }

  // Only the owner can reset the code. The old code stops working,
  // but people who already joined stay in the group.
  Future<void> resetInviteCode(ExpenseGroup group) async {
    if (group.owner != userId) {
      throw StateError('Only the group owner can reset the invite code.');
    }
    final repository = groupRepository;
    if (repository == null) {
      group.code = inviteCode();
      save();
      return;
    }
    try {
      group.code = await repository.resetInviteCode(group.id, name);
      save();
    } catch (error) {
      throw StateError(groupErrorMessage(error));
    }
  }

  void retryGroups() {
    _listenToGroups();
    notifyListeners();
  }

  // Starts listening to the Firestore groups of the signed-in account.
  // After sign-out the user id is empty, so it only stops the old one.
  void _listenToGroups() {
    _groupSubscription?.cancel();
    _groupSubscription = null;
    _stopLedgers();
    _cloudGroups.clear();
    groupError = null;
    groupsLoading = false;
    final repository = groupRepository;
    if (repository == null || userId.isEmpty) return;
    groupsLoading = true;
    final uid = userId;
    _groupSubscription = repository
        .watchMyGroups(uid)
        .listen(
          (list) {
            // Ignore late events of an account that already signed out.
            if (uid == userId) _groupsChanged(list);
          },
          onError: (Object error) {
            if (uid != userId) return;
            groupsLoading = false;
            groupError = groupErrorMessage(error);
            notifyListeners();
          },
        );
  }

  // A new list from Firestore. The ExpenseGroup objects are updated in
  // place, so open screens show the change right away and the expenses
  // kept on this device are not lost.
  void _groupsChanged(List<GroupData> list) {
    final updated = <ExpenseGroup>[];
    _cloudGroups.clear();
    for (final data in list) {
      _cloudGroups[data.id] = data;
      updated.add(_applyGroupData(data));
    }
    groups = updated;
    groupsLoading = false;
    groupError = null;
    _shareMyInfo();
    _listenToLedgers();
    save(); // keeps a copy on the device and updates the screens
  }

  // A group I just created or joined, without waiting for the list.
  ExpenseGroup _addCloudGroup(GroupData data) {
    _cloudGroups[data.id] = data;
    final group = _applyGroupData(data);
    if (!groups.contains(group)) groups.add(group);
    _listenToLedgers();
    save();
    return group;
  }

  // Copies one Firestore group into the ExpenseGroup the screens use.
  ExpenseGroup _applyGroupData(GroupData data) {
    var group = _findGroup(data.id);
    group ??= ExpenseGroup(
      id: data.id,
      name: data.name,
      currency: data.currency,
      owner: data.ownerId,
      code: data.inviteCode,
      members: {},
    );
    group.code = data.inviteCode;
    group.members.clear();
    for (final entry in data.members.entries) {
      group.members[entry.key] = entry.value.name;
      // Other members' photo and IBAN, for avatars and payments.
      // My own profile comes from the account, not from the group.
      if (entry.key != userId) {
        profiles[entry.key] = {
          'name': entry.value.name,
          'iban': entry.value.iban,
          'photo': '',
          'photoBase64': entry.value.photoBase64,
        };
      }
    }
    return group;
  }

  ExpenseGroup? _findGroup(String id) {
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  // My name, photo and IBAN, as the other members see them.
  MemberInfo _myInfo() => MemberInfo(
    name: name,
    photoBase64: profile['photoBase64'] ?? '',
    iban: profile['iban'] ?? '',
  );

  // After a profile change, copy my new info into every group I am in.
  // Only groups that still have an old copy are written.
  void _shareMyInfo() {
    if (groupRepository == null || name.isEmpty) return;
    final me = _myInfo();
    for (final data in _cloudGroups.values) {
      final saved = data.members[userId];
      if (saved == null || saved.sameProfile(me)) continue;
      if (_savingMyInfo.contains(data.id)) continue;
      _saveMyInfo(data.id, me);
    }
  }

  Future<void> _saveMyInfo(String groupId, MemberInfo me) async {
    _savingMyInfo.add(groupId);
    try {
      await groupRepository!.updateMyInfo(groupId, userId, me);
    } catch (_) {
      // Not shown to the user; it is tried again on the next change.
    } finally {
      _savingMyInfo.remove(groupId);
    }
    // The profile may have changed again during this save. That change was
    // skipped, so save it now.
    if (!_myInfo().sameProfile(me)) _shareMyInfo();
  }

  @override
  void dispose() {
    _groupSubscription?.cancel();
    _stopLedgers();
    super.dispose();
  }

  void updateProfile(
    String name,
    String iban,
    String photo, {
    String? photoBase64,
  }) {
    if (!previewData) {
      throw StateError('Use AccountState to save the Firestore profile.');
    }
    profile.addAll({
      'name': name.trim(),
      'iban': iban.replaceAll(' ', '').toUpperCase(),
      'photo': photo.trim(),
      'photoBase64': ?photoBase64,
    });
    for (final g in myGroups) {
      g.members[userId] = name.trim();
    }
    save();
  }

  // ---------- Expenses, balances and repayments ----------

  /// True until the first list of this group's expenses arrives from Firestore.
  bool ledgerLoading(String groupId) => _ledgerLoading.contains(groupId);

  /// A message when this group's expenses could not be loaded.
  String? ledgerError(String groupId) => _ledgerErrors[groupId];

  /// Tries to load the expenses of one group again after an error.
  void retryLedger(String groupId) {
    _stopLedger(groupId);
    _listenToLedgers();
    notifyListeners();
  }

  // Listens to the expenses and repayments of every cloud group I am in.
  // Groups I am no longer in are stopped. Called whenever the group list changes.
  void _listenToLedgers() {
    final repository = expenseRepository;
    if (repository == null || userId.isEmpty) return;
    for (final id in _ledgerSubscriptions.keys.toList()) {
      if (!_cloudGroups.containsKey(id)) _stopLedger(id);
    }
    final uid = userId;
    for (final id in _cloudGroups.keys) {
      if (_ledgerSubscriptions.containsKey(id)) continue;
      _ledgerLoading.add(id);
      void failed(Object error) {
        if (uid != userId) return;
        _ledgerLoading.remove(id);
        _ledgerErrors[id] = expenseErrorMessage(error);
        notifyListeners();
      }

      _ledgerSubscriptions[id] = [
        repository.watchExpenses(id).listen((list) {
          // Ignore late events of an account that already signed out.
          if (uid != userId) return;
          final group = _findGroup(id);
          if (group == null) return;
          group.expenses
            ..clear()
            ..addAll(list);
          _ledgerLoading.remove(id);
          _ledgerErrors.remove(id);
          notifyListeners();
        }, onError: failed),
        repository.watchSettlements(id).listen((list) {
          if (uid != userId) return;
          final group = _findGroup(id);
          if (group == null) return;
          group.settlements
            ..clear()
            ..addAll(list);
          notifyListeners();
        }, onError: failed),
      ];
    }
  }

  void _stopLedger(String groupId) {
    for (final s in _ledgerSubscriptions.remove(groupId) ?? const []) {
      s.cancel();
    }
    _ledgerLoading.remove(groupId);
    _ledgerErrors.remove(groupId);
  }

  void _stopLedgers() {
    for (final id in _ledgerSubscriptions.keys.toList()) {
      _stopLedger(id);
    }
  }

  // Turns a Firebase error into a StateError with a short message,
  // which the screens already show in a toast.
  Future<void> _cloudWrite(Future<void> Function() write) async {
    try {
      await write();
    } catch (error) {
      throw StateError(expenseErrorMessage(error));
    }
  }

  /// Adds a new expense or saves changes to one.
  /// Wrong input throws a StateError right away, before anything is saved.
  Future<void> upsertExpense(ExpenseGroup group, Expense expense) {
    if (!group.members.containsKey(userId)) {
      throw StateError('Join this group first.');
    }
    if (expense.cents <= 0 ||
        expense.participants.isEmpty ||
        !group.members.containsKey(expense.payer) ||
        expense.participants.any((p) => !group.members.containsKey(p))) {
      throw StateError('Check amount and members.');
    }
    final i = group.expenses.indexWhere((e) => e.id == expense.id);
    if (i >= 0 && group.expenses[i].creator != userId) {
      throw StateError('Only the creator can edit this expense.');
    }
    final repository = expenseRepository;
    if (repository == null) {
      // Step 2 preview: the expense stays on this device.
      i >= 0 ? group.expenses[i] = expense : group.expenses.add(expense);
      save();
      return Future.value();
    }
    return _cloudWrite(
      () => i >= 0
          ? repository.updateExpense(group.id, expense)
          : repository.addExpense(group.id, expense),
    );
  }

  Future<void> deleteExpense(ExpenseGroup group, Expense expense) {
    if (expense.creator != userId) {
      throw StateError('Only the creator can delete this expense.');
    }
    final repository = expenseRepository;
    if (repository == null) {
      group.expenses.removeWhere((e) => e.id == expense.id);
      save();
      return Future.value();
    }
    return _cloudWrite(() => repository.deleteExpense(group.id, expense.id));
  }

  /// Records a repayment from me to [to]. It cannot be more than I still owe.
  Future<void> settle(ExpenseGroup group, String to, int cents) {
    final outstanding = group.repayments
        .where((r) => r.from == userId && r.to == to)
        .fold<int>(0, (s, r) => s + r.cents);
    if (cents <= 0 || cents > outstanding) {
      throw StateError('Check the remaining repayment.');
    }
    final settlement = Settlement(newId(), userId, to, cents);
    final repository = expenseRepository;
    if (repository == null) {
      group.settlements.add(settlement);
      save();
      return Future.value();
    }
    return _cloudWrite(() => repository.addSettlement(group.id, settlement));
  }
}

/// Compatibility wrapper: every existing screen now subscribes through Provider.
class AppScope extends StatelessWidget {
  final AppState state;
  final Widget child;
  const AppScope({super.key, required this.state, required this.child});
  @override
  Widget build(BuildContext context) =>
      ChangeNotifierProvider<AppState>.value(value: state, child: child);
  static AppState of(BuildContext context) => context.watch<AppState>();
  static AppState read(BuildContext context) => context.read<AppState>();
}
