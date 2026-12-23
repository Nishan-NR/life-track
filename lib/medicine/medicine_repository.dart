import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/json_store.dart';
import 'dose_record.dart';
import 'medicine.dart';
import 'medicine_data.dart';

/// Saves medicines as one list, and each dose record on its own.
///
/// Reminder buttons are handled in the background while the app may also be
/// open. Saving records separately means neither can overwrite the other's.
class MedicineRepository {
  const MedicineRepository(this._store);

  static const _medicines = 'medicines';
  static const _settings = 'medicine_settings';
  static const _dose = 'dose/';
  static const _version = 1;

  final JsonStore _store;

  /// Throws a [FormatException] if the saved data cannot be read.
  Future<MedicineData> load() async {
    final json = await _store.read(_medicines);
    final settings = await _store.read(_settings);
    final doses = await _store.readAll(_dose);
    try {
      return MedicineData(
        medicines: json == null ? const [] : _medicinesFrom(json),
        records: {
          for (final MapEntry(:key, :value) in doses.entries)
            DoseKey.parse(key.substring(_dose.length)):
                DoseRecord.fromJson(value as Map<String, Object?>),
        },
        showNames: (settings as Map<String, Object?>?)?['showNames'] == true,
      );
    } on TypeError catch (e) {
      throw FormatException('Saved medicines have an unexpected shape: $e');
    }
  }

  List<Medicine> _medicinesFrom(Object json) {
    final data = json as Map<String, Object?>;
    if (data['version'] != _version) {
      throw FormatException('Unknown version: ${data['version']}');
    }
    return [
      for (final item in data['items'] as List<Object?>)
        Medicine.fromJson(item as Map<String, Object?>),
    ];
  }

  Future<void> saveMedicines(List<Medicine> medicines) =>
      _store.write(_medicines, {
        'version': _version,
        'items': [for (final m in medicines) m.toJson()],
      });

  Future<void> saveRecord(DoseKey key, DoseRecord? record) => record == null
      ? _store.remove('$_dose$key')
      : _store.write('$_dose$key', record.toJson());

  Future<void> saveShowNames(bool showNames) =>
      _store.write(_settings, {'showNames': showNames});
}

final medicineRepositoryProvider =
    Provider((ref) => MedicineRepository(ref.watch(jsonStoreProvider)));
