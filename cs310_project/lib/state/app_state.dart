import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../models/user_profile.dart';
import '../models/ledger.dart';

const efeId = 'efe.akkus@sabanciuniv.edu';
const emirId = 'emir@example.com';
const yunusId = 'yunus@example.com';

class AppState extends ChangeNotifier {
  final SharedPreferences? preferences;
  final bool previewData;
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
  AppState([this.preferences]) : previewData = true {
    _seed();
    _restore();
  }

  /// Production sessions start empty. Group/expense cloud integration belongs
  /// to the other members; no Step 2 sample records are shown to real users.
  AppState.authenticated(this.preferences) : previewData = false {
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
      // Then A-Z. Lower case is used so "apartment" does not go after "Zoo".
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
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

  // Letters and digits for invite codes. I, O, 0 and 1 are left out
  // because they are easy to mix up when someone types the code.
  static const inviteCodeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  String inviteCode() {
    final random = Random.secure();
    String code;
    do {
      code = 'SM-';
      for (int i = 0; i < 6; i++) {
        // nextInt(length) gives 0..31, so every character can be picked.
        code += inviteCodeChars[random.nextInt(inviteCodeChars.length)];
      }
      // Two groups must never share a code, so try again if it is taken.
    } while (findCode(code) != null);
    return code;
  }

  ExpenseGroup createGroup(String name, String currency) {
    // The form already checks this, but the state should not allow it either.
    if (name.trim().isEmpty) {
      throw StateError('Enter a group name.');
    }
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

  ExpenseGroup? findCode(String code) {
    for (final g in groups) {
      if (g.code == code.trim().toUpperCase()) return g;
    }
    return null;
  }

  void join(ExpenseGroup group) {
    group.members[userId] = name;
    save();
  }

  // Only the owner can reset the code. The old code stops working,
  // but people who already joined stay in the group.
  void resetInviteCode(ExpenseGroup group) {
    if (group.owner != userId) {
      throw StateError('Only the group owner can reset the invite code.');
    }
    group.code = inviteCode();
    save();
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

  void upsertExpense(ExpenseGroup group, Expense expense) {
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
    if (i >= 0) {
      if (group.expenses[i].creator != userId) {
        throw StateError('Only the creator can edit this expense.');
      }
      group.expenses[i] = expense;
    } else {
      group.expenses.add(expense);
    }
    save();
  }

  void deleteExpense(ExpenseGroup group, Expense expense) {
    if (expense.creator != userId) {
      throw StateError('Only the creator can delete this expense.');
    }
    group.expenses.removeWhere((e) => e.id == expense.id);
    save();
  }

  void settle(ExpenseGroup group, String to, int cents) {
    final outstanding = group.repayments
        .where((r) => r.from == userId && r.to == to)
        .fold<int>(0, (s, r) => s + r.cents);
    if (cents <= 0 || cents > outstanding) {
      throw StateError('Check the remaining repayment.');
    }
    group.settlements.add(Settlement(newId(), userId, to, cents));
    save();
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
