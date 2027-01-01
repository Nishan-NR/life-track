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

  /// The Calendar, and links in messages.
  static const cyan = Color(0xFF54E6F2);
  static const onCyan = Color(0xFF05262B);

  /// Today, the profile and the recap.
  static const violet = Color(0xFFBBA2FF);
  static const onViolet = Color(0xFF1F1147);

  /// The Forge. It is only decoration: nothing unfinished is ever red, and a real
  /// problem has an icon and says what is wrong.
  static const red = Color(0xFFFF5566);
  static const onRed = Color(0xFF2B0308);

  /// The Skill Tree.
  static const neonGreen = Color(0xFF5CFF7A);
  static const onNeonGreen = Color(0xFF04290F);

  /// Medicine and reminders.
  static const amber = Color(0xFFFFC05C);
  static const onAmber = Color(0xFF2E1D00);

  /// Done, and the days ahead in the year calendar.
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

/// The parts of the app. Each has one accent, for its chosen tab, titles, main
/// buttons, progress and glow.
enum Section {
  today(AppColors.violet, AppColors.onViolet),
  calendar(AppColors.cyan, AppColors.onCyan),
  forge(AppColors.red, AppColors.onRed),
  skills(AppColors.neonGreen, AppColors.onNeonGreen),
  medicine(AppColors.amber, AppColors.onAmber);

  const Section(this.accent, this.onAccent);

  final Color accent;
  final Color onAccent;

  /// The brighter corner of the card on top of a page.
  Color get corner => Color.lerp(AppColors.card, accent, 0.15)!;

  /// Behind chosen items.
  Color get chosen => Color.lerp(AppColors.card, accent, 0.2)!;

  ThemeData get theme => _sectionThemes[this]!;
}

final _sectionThemes = {for (final s in Section.values) s: _themeOf(s)};

/// Gives everything below it the accent of a [section].
class SectionTheme extends StatelessWidget {
  const SectionTheme(this.section, {super.key, required this.child});

  final Section section;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Theme(data: section.theme, child: child);
}

/// A page in the accent of its [section].
MaterialPageRoute<T> sectionRoute<T>(
  Section section,
  WidgetBuilder builder, {
  RouteSettings? settings,
}) =>
    MaterialPageRoute<T>(
      settings: settings,
      builder: (_) =>
          SectionTheme(section, child: Builder(builder: builder)),
    );

extension SectionAccent on BuildContext {
  /// The accent of the section this is in.
  Color get accent => Theme.of(this).colorScheme.primary;
  Color get onAccent => Theme.of(this).colorScheme.onPrimary;

  /// See [Section.corner].
  Color get corner => Color.lerp(AppColors.card, accent, 0.15)!;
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

/// How strongly a day with [count] finished things glows, in five clear steps.
/// Every day that was lived is at least a dim purple.
double activityGlow(int count) => switch (count) {
      <= 0 => 0.2,
      1 => 0.4,
      <= 3 => 0.72,
      <= 6 => 0.86,
      _ => 1,
    };

/// A day up to today in the year calendar.
Color livedColor(int count) =>
    Color.lerp(AppColors.background, AppColors.violet, activityGlow(count))!;

/// Text on top of [livedColor].
Color onLivedColor(int count) =>
    activityGlow(count) > 0.5 ? AppColors.onViolet : AppColors.text;

/// A day after today in the year calendar.
final aheadColor = Color.lerp(AppColors.background, AppColors.green, 0.45)!;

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
  primary: AppColors.violet,
  onPrimary: AppColors.onViolet,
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
  // Not red, which is The Forge. Problems have an icon and words.
  error: AppColors.text,
  onError: AppColors.background,
  errorContainer: AppColors.accentQuiet,
  onErrorContainer: AppColors.onAccentCard,
  inverseSurface: AppColors.raised,
  onInverseSurface: AppColors.text,
  inversePrimary: AppColors.cyan,
);

/// Outside of any section.
final ThemeData appTheme = Section.today.theme;

ThemeData _themeOf(Section s) => ThemeData(
  colorScheme: _scheme.copyWith(
    primary: s.accent,
    onPrimary: s.onAccent,
    secondaryContainer: s.chosen,
  ),
  navigationBarTheme: NavigationBarThemeData(
    iconTheme: WidgetStateProperty.resolveWith(
      (states) => IconThemeData(
        color: states.contains(WidgetState.selected)
            ? s.accent
            : AppColors.quietText,
      ),
    ),
  ),
  floatingActionButtonTheme: FloatingActionButtonThemeData(
    backgroundColor: s.accent,
    foregroundColor: s.onAccent,
  ),
  scaffoldBackgroundColor: AppColors.background,
  cardTheme: const CardThemeData(
    color: AppColors.card,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: AppColors.divider),
      borderRadius: BorderRadius.all(Radius.circular(16)),
    ),
  ),
  appBarTheme: AppBarTheme(
    backgroundColor: AppColors.background,
    titleTextStyle: TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w600,
      color: AppColors.text,
      shadows: neonGlow(s.accent, strength: 2),
    ),
    shape: Border(bottom: BorderSide(color: s.accent.withValues(alpha: 0.4))),
    // Keeps the phone's own bars dark, with light icons.
    systemOverlayStyle: const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.card,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  ),
);
