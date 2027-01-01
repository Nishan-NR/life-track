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
    'XP label on card': (AppColors.violet, AppColors.card),
    'XP label on player card': (AppColors.violet, AppColors.accentCard),
    'streak label on player card': (AppColors.cyan, AppColors.accentCard),
    'done XP label on card': (AppColors.green, AppColors.card),
    'done XP label on taken dose': (AppColors.green, AppColors.accentCard),
    'completed burst on background': (AppColors.green, AppColors.background),
    'locked boss button': (AppColors.violet, AppColors.background),
    'ready boss button': (AppColors.onViolet, AppColors.violet),
    'number on the bell': (AppColors.onCyan, AppColors.cyan),
    'text on the bright corner': (AppColors.text, AppColors.playerCard),
    'XP label on the bright corner': (AppColors.violet, AppColors.playerCard),
    'streak label on the bright corner': (AppColors.cyan, AppColors.playerCard),
    for (final xp in [0, 1, 30, 70, 120])
      'XP number on a day with $xp XP': (onXpColor(xp), xpColor(xp)),
    for (final n in [1, 2, 4, 7])
      'number on a day with $n things done': (onLivedColor(n), livedColor(n)),
    'XP on a chosen day in the year': (AppColors.violet, AppColors.background),
    'quiet text on the bright corner':
        (AppColors.quietText, AppColors.playerCard),
    'snackbar button': (c.inversePrimary, c.inverseSurface),
  };
  final icons = {
    'field and tick box edge on background': (c.outline, c.surface),
    'field edge on dialog': (c.outline, c.surfaceContainerHigh),
    'switch that is off': (c.outline, c.surfaceContainerHighest),
    'tick box edge on focus card': (c.onSurfaceVariant, c.primaryContainer),
    'star and taken icon': (c.primary, c.primaryContainer),
    'XP bar on its track': (AppColors.violet, AppColors.background),
    'done icon': (AppColors.green, AppColors.card),
    'tick in a finished step': (AppColors.onGreen, AppColors.green),
    'open task circle': (AppColors.outline, AppColors.card),
    'avatar ring': (AppColors.violet, AppColors.accentCard),
    'badge icon': (AppColors.violet, AppColors.background),
    'locked badge icon': (AppColors.outline, AppColors.background),
    'edge of the chosen day': (AppColors.cyan, AppColors.background),
    'day ahead in the year': (aheadColor, AppColors.background),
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

  for (final section in Section.values) {
    test('${section.name} is easy to read', () {
      final accent = section.accent;
      final pairs = {
        for (final back in [
          AppColors.background,
          AppColors.card,
          AppColors.dialog,
          AppColors.accentCard,
          section.corner,
        ])
          'accent on $back': (accent, back),
        'button': (section.onAccent, accent),
        'text on a chosen item': (AppColors.onAccentCard, section.chosen),
        'text on the corner': (AppColors.text, section.corner),
        'quiet text on the corner': (AppColors.quietText, section.corner),
        'quiet text on a chosen item': (AppColors.quietText, section.chosen),
      };
      for (final MapEntry(key: name, value: (front, back)) in pairs.entries) {
        final ratio = contrast(front, back);
        if (Platform.environment['SHOW_CONTRAST'] != null) {
          // ignore: avoid_print
          print('${ratio.toStringAsFixed(1)}  ${section.name}  $name');
        }
        expect(ratio, greaterThanOrEqualTo(4.5), reason: name);
      }
    });
  }

  test('every section has its own accent', () {
    expect({for (final s in Section.values) s.accent}, hasLength(5));
  });

  test('the Android launch screen matches the background', () {
    final xml =
        File('android/app/src/main/res/values/colors.xml').readAsStringSync();
    final hex = RegExp('#([0-9A-F]{6})<').firstMatch(xml)![1]!;
    expect(Color(int.parse('FF$hex', radix: 16)), AppColors.background);
  });
}
