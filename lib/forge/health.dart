import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/day.dart';

/// A run that another app or a watch saved in Health Connect.
class HealthRun {
  const HealthRun({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    this.meters,
  });

  factory HealthRun.fromJson(Map<String, Object?> json) => HealthRun(
        id: json['id'] as String,
        startedAt: DateTime.parse(json['startedAt'] as String),
        endedAt: DateTime.parse(json['endedAt'] as String),
        meters: json['meters'] as int?,
      );

  final String id;
  final DateTime startedAt;
  final DateTime endedAt;
  final int? meters;

  int get seconds => endedAt.difference(startedAt).inSeconds;

  Map<String, Object?> toJson() => {
        'id': id,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'endedAt': endedAt.toUtc().toIso8601String(),
        'meters': ?meters,
      };
}

/// What was walked in a whole day.
class HealthDay {
  const HealthDay({this.steps = 0, this.meters = 0});

  factory HealthDay.fromJson(Map<String, Object?> json) =>
      HealthDay(steps: json['steps'] as int, meters: json['meters'] as int);

  final int steps;
  final int meters;

  Map<String, Object?> toJson() => {'steps': steps, 'meters': meters};
}

enum HealthStatus {
  /// Not an Android phone, or too old.
  unsupported,

  /// Health Connect must be installed or updated first.
  needsInstall,

  /// Not connected, or access was taken away again.
  off,
  on,
}

/// Everything saved from Health Connect. It stays, also after disconnecting.
class HealthData {
  const HealthData({
    this.status = HealthStatus.unsupported,
    this.connected = false,
    this.through,
    this.days = const {},
    this.runs = const [],
    this.problem = false,
  });

  final HealthStatus status;

  /// The user asked to connect.
  final bool connected;

  /// The last day that was read.
  final Day? through;
  final Map<Day, HealthDay> days;
  final List<HealthRun> runs;

  /// The last try to read it failed. What was saved still shows.
  final bool problem;

  HealthData copyWith({
    HealthStatus? status,
    bool? connected,
    Day? Function()? through,
    Map<Day, HealthDay>? days,
    List<HealthRun>? runs,
    bool? problem,
  }) =>
      HealthData(
        status: status ?? this.status,
        connected: connected ?? this.connected,
        through: through == null ? this.through : through(),
        days: days ?? this.days,
        runs: runs ?? this.runs,
        problem: problem ?? this.problem,
      );
}

/// What the user allowed. Each one can be refused on its own.
typedef HealthAccess = ({bool steps, bool distance, bool runs});

/// Health Connect on the phone. Times are moments, and ends are not included.
abstract interface class HealthPlatform {
  /// [HealthStatus.off] if it can be used. Never [HealthStatus.on].
  Future<HealthStatus> availability();

  Future<HealthAccess> access();

  Future<void> askPermission();

  Future<void> install();

  Future<int> steps(DateTime from, DateTime to);

  Future<int> meters(DateTime from, DateTime to);

  /// With the distance only if [distance] is allowed.
  Future<List<HealthRun>> runs(
    DateTime from,
    DateTime to, {
    required bool distance,
  });
}

/// For computers, and for tests that don't need it.
class NoHealth implements HealthPlatform {
  const NoHealth();

  @override
  Future<HealthStatus> availability() async => HealthStatus.unsupported;

  @override
  Future<HealthAccess> access() async =>
      (steps: false, distance: false, runs: false);

  @override
  Future<void> askPermission() async {}

  @override
  Future<void> install() async {}

  @override
  Future<int> steps(DateTime from, DateTime to) async => 0;

  @override
  Future<int> meters(DateTime from, DateTime to) async => 0;

  @override
  Future<List<HealthRun>> runs(
    DateTime from,
    DateTime to, {
    required bool distance,
  }) async =>
      const [];
}

final healthPlatformProvider =
    Provider<HealthPlatform>((ref) => const NoHealth());
