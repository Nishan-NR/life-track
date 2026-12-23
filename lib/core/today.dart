import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'day.dart';

/// The device clock. Tests override this to choose the date.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The current date. It changes by itself if the app is open past midnight or
/// comes back on a later day.
final todayProvider = NotifierProvider<TodayNotifier, Day>(TodayNotifier.new);

class TodayNotifier extends Notifier<Day> {
  @override
  Day build() {
    final clock = ref.watch(clockProvider);
    void refresh() => state = Day.of(clock());

    final timer = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
    final lifecycle = AppLifecycleListener(onResume: refresh);
    ref.onDispose(timer.cancel);
    ref.onDispose(lifecycle.dispose);
    return Day.of(clock());
  }
}

/// The current time, refreshed often enough to show when a dose becomes due.
final nowProvider = NotifierProvider<NowNotifier, DateTime>(NowNotifier.new);

class NowNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final clock = ref.watch(clockProvider);
    void refresh() => state = clock();

    final timer = Timer.periodic(const Duration(seconds: 15), (_) => refresh());
    final lifecycle = AppLifecycleListener(onResume: refresh);
    ref.onDispose(timer.cancel);
    ref.onDispose(lifecycle.dispose);
    return clock();
  }

  /// Call after recording something, so that it never appears to be in the
  /// future.
  void refresh() => state = ref.read(clockProvider)();
}
