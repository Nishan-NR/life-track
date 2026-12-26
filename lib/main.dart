import 'dart:isolate';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'forge/android_health.dart';
import 'forge/health.dart';
import 'medicine/medicine_controller.dart';
import 'reminders/android_reminders.dart';
import 'screens/home_shell.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final AndroidReminders? reminders =
      deviceHasReminders ? AndroidReminders() : null;
  final container = ProviderContainer(
    // No automatic retry: if saved data can't be read, say so right away.
    retry: (_, _) => null,
    overrides: [
      if (reminders != null)
        reminderPlatformProvider.overrideWithValue(reminders),
      // Health Connect is also only on Android.
      if (reminders != null)
        healthPlatformProvider.overrideWithValue(AndroidHealth()),
    ],
  );

  if (reminders != null) {
    try {
      await reminders.start(
        onOpened: () => openToday(container),
      );
    } catch (e, stack) {
      // The app still works. Setting reminders will fail and show a warning.
      debugPrint('Starting reminders failed: $e\n$stack');
    }
    _listenForAnswers(
      () => container.read(medicineProvider.notifier).refreshQuietly(),
    );
  }

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const LifeTrackApp(),
    ),
  );
}

/// Reminder buttons are handled by separate background code. It sends a message
/// here so that an open app shows the answer straight away.
void _listenForAnswers(VoidCallback onAnswered) {
  final port = ReceivePort()..listen((_) => onAnswered());
  IsolateNameServer.removePortNameMapping(reminderAnsweredPort);
  IsolateNameServer.registerPortWithName(port.sendPort, reminderAnsweredPort);
}

class LifeTrackApp extends StatelessWidget {
  const LifeTrackApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Life_Track',
        navigatorKey: appNavigator,
        debugShowCheckedModeBanner: false,
        // Always dark, whatever the phone's own setting.
        theme: appTheme,
        home: const HomeShell(),
      );
}
