import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Every colour in the app is chosen here. Screens use them by role, through
/// `Theme.of(context).colorScheme`.
///
/// After a change, run `flutter test test/theme_test.dart`. It checks that text
/// and icons are still easy to read.
abstract final class AppColors {
  // Neutrals, darkest first. If you change the background, also change
  // android/app/src/main/res/values/colors.xml, so the app opens in the same
  // colour.
  static const background = Color(0xFF15171B);
  static const card = Color(0xFF1E2126);
  static const dialog = Color(0xFF262A30);
  static const raised = Color(0xFF30353C);

  static const text = Color(0xFFE6E3DD);
  static const quietText = Color(0xFFB5B8BE);

  /// Edges of text fields and tick boxes.
  static const outline = Color(0xFF969BA4);

  /// Card edges and dividers, which are only decoration.
  static const divider = Color(0xFF3B4048);

  /// The one accent, a soft blue.
  static const accent = Color(0xFFA9BCE0);
  static const onAccent = Color(0xFF18233A);

  /// Behind the focus card and doses that are taken.
  static const accentCard = Color(0xFF2A3447);

  /// Behind selected items, quieter buttons and notices.
  static const accentQuiet = Color(0xFF323B4A);
  static const onAccentCard = Color(0xFFE0E7F5);
}

const _scheme = ColorScheme(
  brightness: Brightness.dark,
  surface: AppColors.background,
  surfaceDim: AppColors.background,
  surfaceBright: AppColors.raised,
  surfaceContainerLowest: AppColors.background,
  surfaceContainerLow: AppColors.card,
  surfaceContainer: AppColors.card,
  surfaceContainerHigh: AppColors.dialog,
  surfaceContainerHighest: AppColors.raised,
  onSurface: AppColors.text,
  onSurfaceVariant: AppColors.quietText,
  outline: AppColors.outline,
  outlineVariant: AppColors.divider,
  surfaceTint: Colors.transparent,
  primary: AppColors.accent,
  onPrimary: AppColors.onAccent,
  primaryContainer: AppColors.accentCard,
  onPrimaryContainer: AppColors.onAccentCard,
  secondary: AppColors.accent,
  onSecondary: AppColors.onAccent,
  secondaryContainer: AppColors.accentQuiet,
  onSecondaryContainer: AppColors.onAccentCard,
  tertiary: AppColors.accent,
  onTertiary: AppColors.onAccent,
  tertiaryContainer: AppColors.accentQuiet,
  onTertiaryContainer: AppColors.onAccentCard,
  // Nothing in this app is styled as an error, so there is no red.
  error: AppColors.accent,
  onError: AppColors.onAccent,
  errorContainer: AppColors.accentQuiet,
  onErrorContainer: AppColors.onAccentCard,
  inverseSurface: AppColors.raised,
  onInverseSurface: AppColors.text,
  inversePrimary: AppColors.accent,
);

final ThemeData appTheme = ThemeData(
  colorScheme: _scheme,
  scaffoldBackgroundColor: AppColors.background,
  cardTheme: const CardThemeData(color: AppColors.card),
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColors.background,
    // Keeps the phone's own bars dark, with light icons.
    systemOverlayStyle: SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.card,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  ),
);
