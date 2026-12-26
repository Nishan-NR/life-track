import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import 'health.dart';

/// Reads Health Connect through the `health` package. It never writes.
///
/// Android only lets an app read while it is open.
class AndroidHealth implements HealthPlatform {
  final _health = Health();
  late final Future<void> _ready = _health.configure();

  static const _types = [
    HealthDataType.STEPS,
    HealthDataType.DISTANCE_DELTA,
    HealthDataType.WORKOUT,
  ];

  static const _runTypes = {
    HealthWorkoutActivityType.RUNNING,
    HealthWorkoutActivityType.RUNNING_TREADMILL,
  };

  @override
  Future<HealthStatus> availability() async =>
      switch (await _health.getHealthConnectSdkStatus()) {
        HealthConnectSdkStatus.sdkAvailable => HealthStatus.off,
        HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired =>
          HealthStatus.needsInstall,
        _ => HealthStatus.unsupported,
      };

  @override
  Future<HealthAccess> access() async {
    await _ready;
    // One at a time, since the user can allow only some of them.
    Future<bool> has(HealthDataType type) async =>
        await _health.hasPermissions([type]) ?? false;
    return (
      steps: await has(HealthDataType.STEPS),
      distance: await has(HealthDataType.DISTANCE_DELTA),
      runs: await has(HealthDataType.WORKOUT),
    );
  }

  @override
  Future<void> askPermission() async {
    await _ready;
    await _health.requestAuthorization(_types);
  }

  @override
  Future<void> install() => _health.installHealthConnect();

  @override
  Future<int> steps(DateTime from, DateTime to) async =>
      from.isBefore(to) ? await _health.getTotalStepsInInterval(from, to) : 0;

  /// Added up by Health Connect, which leaves out what two apps both recorded.
  @override
  Future<int> meters(DateTime from, DateTime to) async {
    final seconds = to.difference(from).inSeconds;
    if (seconds <= 0) return 0;
    await _ready;
    final points = await _health.getHealthIntervalDataFromTypes(
      startDate: from,
      endDate: to,
      types: const [HealthDataType.DISTANCE_DELTA],
      interval: seconds,
    );
    return points
        .map((p) => p.value)
        .whereType<NumericHealthValue>()
        .fold(0.0, (sum, v) => sum + v.numericValue)
        .round();
  }

  @override
  Future<List<HealthRun>> runs(
    DateTime from,
    DateTime to, {
    required bool distance,
  }) async {
    await _ready;
    final points = await _health.getHealthDataFromTypes(
      types: const [HealthDataType.WORKOUT],
      startTime: from,
      endTime: to,
    );
    final runs = <HealthRun>[];
    for (final p in points) {
      final value = p.value;
      if (value is! WorkoutHealthValue ||
          !_runTypes.contains(value.workoutActivityType)) {
        continue;
      }
      var meters = value.totalDistance;
      if (meters == null && distance) {
        // The distance may come from another app than the run.
        try {
          final found = await this.meters(p.dateFrom, p.dateTo);
          if (found > 0) meters = found;
        } catch (e) {
          debugPrint('No distance for a run: $e');
        }
      }
      runs.add(HealthRun(
        id: p.uuid,
        startedAt: p.dateFrom.toUtc(),
        endedAt: p.dateTo.toUtc(),
        meters: meters,
      ));
    }
    return runs;
  }
}
