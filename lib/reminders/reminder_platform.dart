import 'reminder_planner.dart';

enum ReminderHealth {
  /// Reminders will ring on time.
  ok,

  /// Android is not allowing notifications.
  blocked,

  /// Notifications work, but Android may deliver them late.
  mayBeLate,

  /// This device cannot show reminders, such as a computer.
  unsupported,
}

/// The phone's own alarms and notifications.
abstract interface class ReminderPlatform {
  /// The payloads of the reminders that are set, by id.
  Future<Map<int, String?>> pending();

  /// The ids of reminders that are on screen now.
  Future<Set<int>> showing();

  Future<void> schedule(Reminder reminder);

  /// Stops a reminder that is set, and hides it if it is showing.
  Future<void> cancel(int id);

  Future<ReminderHealth> health();

  /// Shows Android's permission question. If Android will not ask again, opens
  /// the settings page.
  Future<void> askPermission();

  Future<void> scheduleTest(DateTime at);
}

const testReminderId = 1;

/// For devices without reminders. The rest of the app works as usual.
class NoReminders implements ReminderPlatform {
  const NoReminders();

  @override
  Future<Map<int, String?>> pending() async => const {};
  @override
  Future<Set<int>> showing() async => const {};
  @override
  Future<void> schedule(Reminder reminder) async {}
  @override
  Future<void> cancel(int id) async {}
  @override
  Future<ReminderHealth> health() async => ReminderHealth.unsupported;
  @override
  Future<void> askPermission() async {}
  @override
  Future<void> scheduleTest(DateTime at) async {}
}
