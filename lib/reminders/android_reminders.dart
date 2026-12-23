import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/zone.dart';
import '../data/json_store.dart';
import '../levels/xp_repository.dart';
import '../medicine/dose_record.dart';
import '../medicine/medicine_repository.dart';
import 'dose_service.dart';
import 'reminder_planner.dart';
import 'reminder_platform.dart';

const _taken = 'taken';
const _snooze = 'snooze';
const _skip = 'skip';

const _channelId = 'medicine_reminders';
const _channelName = 'Medicine reminders';

/// The name under which the open app listens for background changes.
const reminderAnsweredPort = 'life_track.reminder_answered';

/// Runs in the background when a reminder button is tapped, even if the app is
/// closed.
@pragma('vm:entry-point')
Future<void> onReminderButton(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();

  final store = SharedPreferencesJsonStore();
  final service = DoseService(
    repository: MedicineRepository(store),
    xp: XpRepository(store),
    platform: AndroidReminders(),
    clock: DateTime.now,
    zone: const DeviceZone(),
  );
  final record = switch (response.actionId) {
    _taken => () => service.answered(DoseAnswer.taken),
    _skip => () => service.answered(DoseAnswer.skipped),
    _snooze => service.snoozed,
    _ => null,
  };
  if (record == null) return;
  try {
    await service.answerFromReminder(
      Reminder.dosesIn(response.payload),
      record,
    );
  } finally {
    IsolateNameServer.lookupPortByName(reminderAnsweredPort)?.send(null);
  }
}

class AndroidReminders implements ReminderPlatform {
  AndroidReminders();

  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()!;

  /// Call once when the app starts. [onOpened] runs when a reminder is tapped
  /// while the app is running.
  Future<void> start({required VoidCallback onOpened}) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_reminder'),
      ),
      onDidReceiveNotificationResponse: (_) => onOpened(),
      onDidReceiveBackgroundNotificationResponse: onReminderButton,
    );
  }

  @override
  Future<Map<int, String?>> pending() async => {
        for (final r in await _plugin.pendingNotificationRequests())
          r.id: r.payload,
      };

  @override
  Future<Set<int>> showing() async => {
        for (final n in await _plugin.getActiveNotifications()) ?n.id,
      };

  @override
  Future<void> schedule(Reminder reminder) =>
      _schedule(reminder, withButtons: reminder.doses.isNotEmpty);

  @override
  Future<void> scheduleTest(DateTime at) => _schedule(
        Reminder(
          id: testReminderId,
          at: at,
          title: 'Test reminder',
          body: 'Reminders are working on this phone.',
        ),
        withButtons: false,
      );

  Future<void> _schedule(Reminder reminder, {required bool withButtons}) async {
    // Setting many reminders takes a moment, and one may become due meanwhile.
    final soonest = DateTime.now().add(const Duration(seconds: 1));
    final at = reminder.at.isAfter(soonest) ? reminder.at : soonest;
    final exact = await _android.canScheduleExactNotifications() ?? false;
    final several = reminder.doses.length > 1;

    await _plugin.zonedSchedule(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      payload: reminder.payload,
      scheduledDate: tz.TZDateTime.from(at, tz.UTC),
      // Android limits other exact alarms to one per nine minutes while the
      // phone sleeps. Alarm-clock alarms are always on time.
      androidScheduleMode: exact
          ? AndroidScheduleMode.alarmClock
          : AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'Rings at the times you set for a medicine.',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.private,
          // Makes way for the next nudge, so that they do not pile up.
          timeoutAfter: exact && !reminder.isLast
              ? (nudgeEvery + const Duration(seconds: 30)).inMilliseconds
              : null,
          // The buttons leave the reminder on screen. It is removed once the
          // answer is saved, so it never disappears without being recorded.
          actions: withButtons
              ? [
                  AndroidNotificationAction(
                    _taken,
                    several ? 'All taken' : 'Taken',
                    cancelNotification: false,
                  ),
                  const AndroidNotificationAction(
                    _snooze,
                    'Snooze',
                    cancelNotification: false,
                  ),
                  AndroidNotificationAction(
                    _skip,
                    several ? 'Skip all' : 'Skip',
                    cancelNotification: false,
                  ),
                ]
              : null,
        ),
      ),
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<ReminderHealth> health() async {
    if (await _android.areNotificationsEnabled() == false) {
      return ReminderHealth.blocked;
    }
    final channels = await _android.getNotificationChannels() ?? const [];
    if (channels.any(
      (c) => c.id == _channelId && c.importance == Importance.none,
    )) {
      return ReminderHealth.blocked;
    }
    return await _android.canScheduleExactNotifications() == false
        ? ReminderHealth.mayBeLate
        : ReminderHealth.ok;
  }

  @override
  Future<void> askPermission() async {
    if (await health() == ReminderHealth.mayBeLate) {
      await _android.requestExactAlarmsPermission();
      return;
    }
    final before = DateTime.now();
    final allowed = await _android.requestNotificationsPermission() ?? false;
    // An instant "no" means Android did not show the question.
    final asked =
        DateTime.now().difference(before) > const Duration(milliseconds: 500);
    if (allowed && await health() != ReminderHealth.blocked) return;
    if (allowed || !asked) await _plugin.openAppNotificationSettings();
  }
}

bool get deviceHasReminders =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
