import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';
import '../core/today.dart';
import '../data/json_store.dart';
import '../levels/xp.dart';
import '../levels/xp_config.dart';
import '../levels/xp_repository.dart';

/// Something small to do every day.
class Quest {
  const Quest(this.id, this.name);

  final String id;
  final String name;
}

/// The quests to start with. Picked by Claude; they can be changed in the app.
const firstQuests = [
  Quest('water', 'Drink water'),
  Quest('walk', 'Walk 5,000 steps'),
  Quest('tidy', 'Tidy up for 10 minutes'),
];

class QuestData {
  const QuestData({
    this.isOn = true,
    this.quests = firstQuests,
    this.done = const {},
  });

  /// Whether quests are shown.
  final bool isOn;
  final List<Quest> quests;

  /// The XP for each quest done, by day and quest id. Each day starts empty.
  final Map<Day, Map<String, XpAward>> done;

  bool isDone(Quest quest, Day day) =>
      done[day]?.containsKey(quest.id) ?? false;
}

class QuestRepository {
  const QuestRepository(this._store);

  static const _list = 'quests';
  static const _done = 'quests_done/';
  static const _version = 1;

  final JsonStore _store;

  /// Throws a [FormatException] if the saved data cannot be read.
  Future<QuestData> load() async {
    final list = await _store.read(_list);
    final done = await _store.readAll(_done);
    try {
      final data = list == null ? null : _versioned(list);
      return QuestData(
        isOn: data == null || data['on'] as bool,
        quests: data == null
            ? firstQuests
            : [
                for (final q in data['items'] as List<Object?>)
                  Quest(
                    (q as Map<String, Object?>)['id'] as String,
                    q['name'] as String,
                  ),
              ],
        done: {
          for (final MapEntry(:key, :value) in done.entries)
            Day.parse(key.substring(_done.length)): {
              for (final e in (_versioned(value)['quests']
                      as Map<String, Object?>)
                  .entries)
                e.key: XpAward.fromJson(e.value as Map<String, Object?>),
            },
        },
      );
    } on TypeError catch (e) {
      throw FormatException('Saved quests have an unexpected shape: $e');
    }
  }

  static Map<String, Object?> _versioned(Object? json) {
    final data = json as Map<String, Object?>;
    if (data['version'] != _version) {
      throw FormatException('Unknown version: ${data['version']}');
    }
    return data;
  }

  Future<void> saveList(QuestData data) => _store.write(_list, {
        'version': _version,
        'on': data.isOn,
        'items': [
          for (final q in data.quests) {'id': q.id, 'name': q.name},
        ],
      });

  Future<void> saveDone(Day day, Map<String, XpAward> done) => done.isEmpty
      ? _store.remove('$_done$day')
      : _store.write('$_done$day', {
          'version': _version,
          'quests': {
            for (final MapEntry(:key, :value) in done.entries)
              key: value.toJson(),
          },
        });
}

final questRepositoryProvider =
    Provider((ref) => QuestRepository(ref.watch(jsonStoreProvider)));

final questsProvider =
    AsyncNotifierProvider<QuestsController, QuestData>(QuestsController.new);

/// All changes to quests go through here. As with tasks, a change shows only
/// once it is saved.
class QuestsController extends AsyncNotifier<QuestData> {
  Future<void> _lastChange = Future.value();

  @override
  Future<QuestData> build() => ref.watch(questRepositoryProvider).load();

  /// Ticks or unticks a quest for [day], or else for today. Returns the XP it gave, or null if
  /// nothing changed or it was unticked.
  Future<XpAward?> setDone(
    String id, {
    required bool done,
    Day? day,
  }) async {
    final Day today = day ?? ref.read(todayProvider);
    XpAward? award;
    await _change((data) async {
      final before = data.done[today] ?? const <String, XpAward>{};
      if (before.containsKey(id) == done) return null;
      if (done) {
        if (!data.quests.any((q) => q.id == id)) return null;
        final ledger = await ref.read(xpRepositoryProvider).loadReadable();
        award = ledger.forQuest(today);
      }
      final next = {...before};
      done ? next[id] = award! : next.remove(id);
      await ref.read(questRepositoryProvider).saveDone(today, next);
      return QuestData(
        isOn: data.isOn,
        quests: data.quests,
        done: {...data.done, today: next},
      );
    });
    return award;
  }

  Future<void> setOn(bool isOn) =>
      _changeList((data) => (isOn, data.quests));

  /// Does nothing once there are [questsPerDay] of them.
  Future<void> add(String name) => _changeList(
        (data) => (
          data.isOn,
          [
            ...data.quests,
            if (data.quests.length < questsPerDay)
              Quest(
                '${DateTime.now().microsecondsSinceEpoch}'
                '-${Random().nextInt(0x7fffffff)}',
                name.trim(),
              ),
          ],
        ),
      );

  Future<void> rename(String id, String name) => _changeList(
        (data) => (
          data.isOn,
          [
            for (final q in data.quests)
              q.id == id ? Quest(id, name.trim()) : q,
          ],
        ),
      );

  /// XP it gave is kept.
  Future<void> remove(String id) => _changeList(
        (data) => (
          data.isOn,
          [
            for (final q in data.quests)
              if (q.id != id) q,
          ],
        ),
      );

  /// Puts back a removed quest.
  Future<void> restore(Quest quest, int index) => _changeList(
        (data) => data.quests.length < questsPerDay &&
                !data.quests.any((q) => q.id == quest.id)
            ? (
                data.isOn,
                [...data.quests]
                  ..insert(min(index, data.quests.length), quest),
              )
            : (data.isOn, data.quests),
      );

  Future<void> _changeList((bool, List<Quest>) Function(QuestData) change) =>
      _change((data) async {
        final (isOn, quests) = change(data);
        final next = QuestData(isOn: isOn, quests: quests, done: data.done);
        await ref.read(questRepositoryProvider).saveList(next);
        return next;
      });

  /// Runs changes one after another.
  Future<void> _change(Future<QuestData?> Function(QuestData) change) {
    final result = _lastChange.then((_) async {
      final next = await change(await future);
      if (next != null && ref.mounted) state = AsyncData(next);
    });
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }
}
