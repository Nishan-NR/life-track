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
  static const background = Color(0xFF0D0F16);
  static const card = Color(0xFF161A24);
  static const dialog = Color(0xFF1F2431);
  static const raised = Color(0xFF2A3040);

  static const text = Color(0xFFEAEDF5);
  static const quietText = Color(0xFFB3BACB);

  /// Edges of text fields and tick boxes.
  static const outline = Color(0xFF8F98AD);

  /// Card edges and dividers, which are only decoration.
  static const divider = Color(0xFF323A4C);

  // Neon. Each colour has one meaning.

  /// What you can do: buttons, links and the next mission.
  static const cyan = Color(0xFF54E6F2);
  static const onCyan = Color(0xFF05262B);

  /// XP and the Skill Tree.
  static const violet = Color(0xFFBBA2FF);
  static const onViolet = Color(0xFF1F1147);

  /// Done.
  static const green = Color(0xFF72F0A8);
  static const onGreen = Color(0xFF04291A);

  /// Behind the player card, taken doses and finished tasks.
  static const accentCard = Color(0xFF1B2436);

  /// The brighter corner of the player card.
  static const playerCard = Color(0xFF332B5E);

  // The avatar. If a colour changes, look at the picture again.
  static const avatarHair = Color(0xFF6B4BD8);
  static const avatarHairLight = Color(0xFF9A80FF);
  static const avatarSkin = Color(0xFFC98F6B);
  static const avatarShade = Color(0xFFA36D4E);
  static const avatarEyes = Color(0xFF1A1326);
  static const avatarShirt = Color(0xFF2B5C78);
  static const avatarShirtLight = Color(0xFF3F86A8);

  /// Behind selected items, quieter buttons and notices.
  static const accentQuiet = Color(0xFF26324A);
  static const onAccentCard = Color(0xFFE3EBFA);
}

/// A soft neon light around a card or a bar.
List<BoxShadow> neonGlow(Color color, {double strength = 1}) => [
      BoxShadow(
        color: color.withValues(alpha: 0.35 * strength),
        blurRadius: 18,
      ),
    ];

/// How strongly a day with [xp] glows, in five clear steps from 0 to 1.
double xpGlow(int xp) => switch (xp) {
      <= 0 => 0,
      < 30 => 0.18,
      < 70 => 0.36,
      < 120 => 0.72,
      _ => 1,
    };

/// The colour of a day with [xp].
Color xpColor(int xp) =>
    Color.lerp(AppColors.background, AppColors.violet, xpGlow(xp))!;

/// Text on top of [xpColor].
Color onXpColor(int xp) => xpGlow(xp) > 0.5 ? AppColors.onViolet : AppColors.text;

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
  primary: AppColors.cyan,
  onPrimary: AppColors.onCyan,
  primaryContainer: AppColors.accentCard,
  onPrimaryContainer: AppColors.onAccentCard,
  secondary: AppColors.violet,
  onSecondary: AppColors.onViolet,
  secondaryContainer: AppColors.accentQuiet,
  onSecondaryContainer: AppColors.onAccentCard,
  tertiary: AppColors.green,
  onTertiary: AppColors.onGreen,
  tertiaryContainer: AppColors.accentQuiet,
  onTertiaryContainer: AppColors.onAccentCard,
  // Nothing in this app is styled as an error, so there is no red.
  error: AppColors.cyan,
  onError: AppColors.onCyan,
  errorContainer: AppColors.accentQuiet,
  onErrorContainer: AppColors.onAccentCard,
  inverseSurface: AppColors.raised,
  onInverseSurface: AppColors.text,
  inversePrimary: AppColors.cyan,
);

final ThemeData appTheme = ThemeData(
  colorScheme: _scheme,
  scaffoldBackgroundColor: AppColors.background,
  cardTheme: const CardThemeData(
    color: AppColors.card,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: AppColors.divider),
      borderRadius: BorderRadius.all(Radius.circular(16)),
    ),
  ),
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
