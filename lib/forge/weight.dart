import 'forge_config.dart';

enum WeightUnit {
  kg(kgStep),
  lb(lbStep);

  const WeightUnit(this.step);

  final double step;
}

/// A weight exactly as it was typed, with its unit. Showing it in the other unit
/// never changes what is saved, so switching back and forth can't make it drift.
class Weight {
  const Weight(this.value, this.unit);

  factory Weight.fromJson(Map<String, Object?> json) {
    final weight = Weight(
      (json['value'] as num).toDouble(),
      WeightUnit.values.asNameMap()[json['unit']] ??
          (throw FormatException('Unknown unit', json['unit'])),
    );
    if (!(weight.value > 0 && weight.value.isFinite)) {
      throw FormatException('Not a weight', json['value']);
    }
    return weight;
  }

  /// Reads what was typed, such as "42.5" or "42,5". Null if it is no weight.
  static Weight? typed(String text, WeightUnit unit) {
    final value = double.tryParse(text.trim().replaceFirst(',', '.'));
    return value == null || !(value > 0 && value <= mostWeight)
        ? null
        : Weight(value, unit);
  }

  /// Reads a note such as "20 kg". Null for anything with more in it, such as
  /// "2 x 10 kg" or a number without a unit, since that could mean several
  /// things.
  static Weight? fromNote(String note) {
    final match = RegExp(
      r'^(\d{1,4}(?:[.,]\d{1,2})?)\s*(?:(kg|kgs|kilos?)|(lb|lbs|pounds?))\.?$',
      caseSensitive: false,
    ).firstMatch(note.trim());
    return match == null
        ? null
        : typed(match[1]!, match[2] != null ? WeightUnit.kg : WeightUnit.lb);
  }

  static const _kgInLb = 0.45359237;

  final double value;
  final WeightUnit unit;

  double valueIn(WeightUnit other) => unit == other
      ? value
      : other == WeightUnit.lb
          ? value / _kgInLb
          : value * _kgInLb;

  /// Small enough for any real step, and more than what rounding 40 kg to
  /// 88.2 lb adds.
  static const _same = 0.05;

  bool isHeavierThan(Weight other) =>
      valueIn(WeightUnit.kg) - other.valueIn(WeightUnit.kg) > _same;

  /// The number in [shown], for a text field. Only a converted one is rounded.
  String numberIn(WeightUnit shown) => valueIn(shown)
      .toStringAsFixed(unit == shown ? 2 : 1)
      .replaceFirst(RegExp(r'\.?0+$'), '');

  String label(WeightUnit shown) => '${numberIn(shown)} ${shown.name}';

  /// Halfway to a [heavier] weight, on the steps of that weight's unit. Halves
  /// go up, and it always rises by at least one step.
  Weight halfwayTo(Weight heavier) {
    final Weight(:unit, value: top) = heavier;
    final from = valueIn(unit), step = unit.step;
    var half = (((from + top) / 2) / step + 0.5 + 1e-9).floor() * step;
    if (half < from + step - 1e-9) half = from + step;
    // No long tail of decimals, such as 45.300000000000004.
    return Weight((half * 100).round() / 100, unit);
  }

  @override
  bool operator ==(Object other) =>
      other is Weight && other.value == value && other.unit == unit;

  @override
  int get hashCode => Object.hash(value, unit);

  Map<String, Object?> toJson() => {'value': value, 'unit': unit.name};
}

/// Reads a saved weight that may be missing.
Weight? weightFromJson(Object? json) =>
    json == null ? null : Weight.fromJson(json as Map<String, Object?>);

/// One finished set. Without a weight, it was done with body weight or no
/// weight was typed. 0 reps means that it was ticked without a number.
typedef LiftSet = ({Weight? weight, int reps});

/// For example "40 kg x 10, 45 kg x 8", or only the reps if there is no weight.
String liftsLabel(List<LiftSet> sets, WeightUnit unit) {
  if (sets.every((s) => s.weight == null)) {
    if (sets.every((s) => s.reps == 0)) {
      return sets.length == 1 ? '1 set' : '${sets.length} sets';
    }
    return sets.length == 1 && sets.single.reps == 1
        ? '1 rep'
        : '${sets.map((s) => s.reps == 0 ? '-' : s.reps).join(', ')} reps';
  }
  return [
    for (final (:weight, :reps) in sets)
      weight == null
          ? reps == 0
              ? '1 set'
              : '$reps reps'
          : reps == 0
              ? weight.label(unit)
              : '${weight.label(unit)} x $reps',
  ].join(', ');
}
