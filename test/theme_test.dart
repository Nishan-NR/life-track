import 'dart:io';
import 'dart:math';

import 'package:flutter_application_1/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The WCAG contrast ratio, from 1 to 21.
double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  final c = appTheme.colorScheme;

  // WCAG AA: 4.5 for normal text, 3 for large text and icons that matter.
  final text = {
    'text on background': (c.onSurface, c.surface),
    'text on card': (c.onSurface, appTheme.cardTheme.color!),
    'text on dialog': (c.onSurface, c.surfaceContainerHigh),
    'text on raised, such as snackbars and the time dial':
        (c.onInverseSurface, c.inverseSurface),
    'text on focus card and taken dose': (c.onSurface, c.primaryContainer),
    'text on notice': (c.onSecondaryContainer, c.secondaryContainer),
    'text on selected time': (c.onPrimaryContainer, c.primaryContainer),
    'text on accent button and selected day': (c.onPrimary, c.primary),
    'quiet text on background': (c.onSurfaceVariant, c.surface),
    'quiet text on card': (c.onSurfaceVariant, c.surfaceContainer),
    'quiet text on dialog': (c.onSurfaceVariant, c.surfaceContainerHigh),
    'quiet text on raised': (c.onSurfaceVariant, c.surfaceContainerHighest),
    'quiet text on focus card': (c.onSurfaceVariant, c.primaryContainer),
    'text button on background': (c.primary, c.surface),
    'text button on card': (c.primary, c.surfaceContainer),
    'text button on dialog': (c.primary, c.surfaceContainerHigh),
    'text button on taken dose': (c.primary, c.primaryContainer),
    'snackbar button': (c.inversePrimary, c.inverseSurface),
  };
  final icons = {
    'field and tick box edge on background': (c.outline, c.surface),
    'field edge on dialog': (c.outline, c.surfaceContainerHigh),
    'switch that is off': (c.outline, c.surfaceContainerHighest),
    'tick box edge on focus card': (c.onSurfaceVariant, c.primaryContainer),
    'star and taken icon': (c.primary, c.primaryContainer),
    'warning edge against background': (c.primary, c.surface),
    'warning icon': (c.primary, c.secondaryContainer),
    'calendar dot': (c.primary, c.surface),
    'calendar dot on the selected day': (c.onPrimary, c.primary),
  };

  for (final (group, pairs, needed) in [('text', text, 4.5), ('icons', icons, 3.0)]) {
    test('$group is easy to read', () {
      for (final MapEntry(key: name, value: (front, back)) in pairs.entries) {
        final ratio = contrast(front, back);
        printOnFailure('$name: $ratio');
        if (Platform.environment['SHOW_CONTRAST'] != null) {
          // ignore: avoid_print
          print('${ratio.toStringAsFixed(1)}  (needs $needed)  $name');
        }
        expect(ratio, greaterThanOrEqualTo(needed), reason: name);
      }
    });
  }

  test('the Android launch screen matches the background', () {
    final xml =
        File('android/app/src/main/res/values/colors.xml').readAsStringSync();
    final hex = RegExp('#([0-9A-F]{6})<').firstMatch(xml)![1]!;
    expect(Color(int.parse('FF$hex', radix: 16)), AppColors.background);
  });
}
