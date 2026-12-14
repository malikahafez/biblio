import 'package:flutter/material.dart';

/// Custom semantic colors that automatically adapt to Light and Dark modes
@immutable
class AppCustomColors extends ThemeExtension<AppCustomColors> {
  final Color surfaceCard;
  final Color topBarBackground;
  final Color inputFill;
  final Color unreadNotificationBg;
  final Color readNotificationBg;
  final Color textMuted;

  const AppCustomColors({
    required this.surfaceCard,
    required this.topBarBackground,
    required this.inputFill,
    required this.unreadNotificationBg,
    required this.readNotificationBg,
    required this.textMuted,
  });

  @override
  AppCustomColors copyWith({
    Color? surfaceCard,
    Color? topBarBackground,
    Color? inputFill,
    Color? unreadNotificationBg,
    Color? readNotificationBg,
    Color? textMuted,
  }) {
    return AppCustomColors(
      surfaceCard: surfaceCard ?? this.surfaceCard,
      topBarBackground: topBarBackground ?? this.topBarBackground,
      inputFill: inputFill ?? this.inputFill,
      unreadNotificationBg: unreadNotificationBg ?? this.unreadNotificationBg,
      readNotificationBg: readNotificationBg ?? this.readNotificationBg,
      textMuted: textMuted ?? this.textMuted,
    );
  }

  @override
  AppCustomColors lerp(ThemeExtension<AppCustomColors>? other, double t) {
    if (other is! AppCustomColors) return this;
    return AppCustomColors(
      surfaceCard: Color.lerp(surfaceCard, other.surfaceCard, t)!,
      topBarBackground: Color.lerp(topBarBackground, other.topBarBackground, t)!,
      inputFill: Color.lerp(inputFill, other.inputFill, t)!,
      unreadNotificationBg: Color.lerp(unreadNotificationBg, other.unreadNotificationBg, t)!,
      readNotificationBg: Color.lerp(readNotificationBg, other.readNotificationBg, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
    );
  }
}

class AppTheme {
  static const Color primaryTeal = Color(0xFF67B9B1);
  static const Color primaryTealDark = Color(0xFF4F9D95);

  // ===========================================================================
  // LIGHT THEME
  // ===========================================================================
  static ThemeData get lightTheme {
    const customColors = AppCustomColors(
      surfaceCard: Color(0xFFF2F2F2),
      topBarBackground: Color.fromARGB(255, 255, 255, 255),
      inputFill: Color(0xFFECECEC),
      unreadNotificationBg: Color(0xFFD2ECE9),
      readNotificationBg: Color(0xFFE5E5E5),
      textMuted: Color(0xFF7A7A7A),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: Colors.white,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryTeal,
        brightness: Brightness.light,
        primary: primaryTeal,
        surface: Colors.white,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color.fromARGB(255, 255, 255, 255),
        foregroundColor: Color(0xFF333333),
        elevation: 0,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryTeal,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: customColors.inputFill,
        hintStyle: const TextStyle(color: Color(0xFF8E8E8E)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primaryTeal, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.2),
        ),
      ),
      extensions: const [customColors],
    );
  }

  // ===========================================================================
  // DARK THEME
  // ===========================================================================
  static ThemeData get darkTheme {
    const customColors = AppCustomColors(
      surfaceCard: Color(0xFF1E2226),
      topBarBackground: Color(0xFF181B1E),
      inputFill: Color(0xFF252A30),
      unreadNotificationBg: Color(0xFF1E3A38),
      readNotificationBg: Color(0xFF1E2226),
      textMuted: Color(0xFF9EA6B0),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF121417),
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryTeal,
        brightness: Brightness.dark,
        primary: primaryTeal,
        surface: const Color(0xFF121417),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF181B1E),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryTealDark,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: customColors.inputFill,
        hintStyle: const TextStyle(color: Color(0xFF7D8590)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primaryTeal, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Colors.redAccent, width: 1.2),
        ),
      ),
      extensions: const [customColors],
    );
  }
}

/// Helper extension so any widget can cleanly read custom theme colors via:
/// `context.appColors.surfaceCard`
extension ThemeContextExtension on BuildContext {
  AppCustomColors get appColors =>
      Theme.of(this).extension<AppCustomColors>()!;
}