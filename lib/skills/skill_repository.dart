import '../data/json_store.dart';
import '../levels/xp.dart';
import 'skill.dart';

/// The user's own skills.
class SavedSkills {
  const SavedSkills({this.skills = const [], this.kept = const {}});

  factory SavedSkills.fromJson(Object json) {
    try {
      final data = json as Map<String, Object?>;
      if (data['version'] != _version) {
        throw FormatException('Unknown version: ${data['version']}');
      }
      return SavedSkills(
        skills: [
          for (final s in data['skills'] as List<Object?>)
            Skill.fromJson(s as Map<String, Object?>),
        ],
        kept: {
          for (final MapEntry(:key, :value)
              in (data['kept'] as Map<String, Object?>).entries)
            key: [
              for (final a in value as List<Object?>)
                XpAward.fromJson(a as Map<String, Object?>),
            ],
        },
      );
    } on TypeError catch (e) {
      throw FormatException('Saved skills have an unexpected shape: $e');
    } on ArgumentError catch (e) {
      throw FormatException('Saved skills have an unknown value: $e');
    }
  }

  static const _collection = 'skills';
  static const _version = 1;

  final List<Skill> skills;

  /// XP from finished items that were removed, by skill id. Finished work keeps
  /// its XP.
  final Map<String, List<XpAward>> kept;

  List<XpAward> get awards => [
        for (final s in skills)
          for (final i in s.items) ?i.award,
        for (final awards in kept.values) ...awards,
      ];

  Skill? find(String id) => skills.where((s) => s.id == id).firstOrNull;

  /// The skill with this name, whatever its capitals.
  Skill? named(String name) => skills
      .where((s) => plainText(s.name) == plainText(name))
      .firstOrNull;

  /// Throws a [FormatException] if the saved data cannot be read.
  static Future<SavedSkills> load(JsonStore store) async {
    final json = await store.read(_collection);
    return json == null ? const SavedSkills() : SavedSkills.fromJson(json);
  }

  Future<void> save(JsonStore store) => store.write(_collection, {
        'version': _version,
        'skills': [for (final s in skills) s.toJson()],
        'kept': {
          for (final MapEntry(:key, :value) in kept.entries)
            key: [for (final a in value) a.toJson()],
        },
      });
}
