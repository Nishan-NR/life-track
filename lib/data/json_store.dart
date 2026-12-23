import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saves JSON on this device, one named collection at a time.
///
/// Each feature gets its own collection, so adding one does not touch the
/// saved data of another.
abstract interface class JsonStore {
  /// The saved value, or null if nothing was saved yet.
  Future<Object?> read(String collection);

  /// Every collection whose name starts with [prefix].
  Future<Map<String, Object?>> readAll(String prefix);

  Future<void> write(String collection, Object json);

  Future<void> remove(String collection);
}

class SharedPreferencesJsonStore implements JsonStore {
  // The async version has no cache, so the app and the background code that
  // handles reminder buttons always see each other's changes.
  final _preferences = SharedPreferencesAsync();

  static const _prefix = 'life_track.';

  @override
  Future<Object?> read(String collection) async {
    final text = await _preferences.getString('$_prefix$collection');
    return text == null ? null : jsonDecode(text);
  }

  @override
  Future<Map<String, Object?>> readAll(String prefix) async {
    final all = await _preferences.getAll();
    return {
      for (final MapEntry(:key, :value) in all.entries)
        if (key.startsWith('$_prefix$prefix') && value is String)
          key.substring(_prefix.length): jsonDecode(value),
    };
  }

  @override
  Future<void> write(String collection, Object json) =>
      _preferences.setString('$_prefix$collection', jsonEncode(json));

  @override
  Future<void> remove(String collection) =>
      _preferences.remove('$_prefix$collection');
}

final jsonStoreProvider =
    Provider<JsonStore>((ref) => SharedPreferencesJsonStore());
