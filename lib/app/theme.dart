import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class PayBackColors {
  const PayBackColors._();

  // Brand Emerald
  static const Color emerald = Color(0xFF059669);
  static const Color emeraldBright = Color(0xFF10B981);
  static const Color emeraldDeep = Color(0xFF047857);
  static const Color emeraldForest = Color(0xFF065F46);
  static const Color emeraldSoftLight = Color(0xFFD1FAE5);
  static const Color emeraldSoftDark = Color(0xFF064E3B);

  // Semantic Accents
  static const Color amber = Color(0xFFD97706);
  static const Color amberSoftLight = Color(0xFFFEF3C7);
  static const Color amberSoftDark = Color(0xFF451A03);

  static const Color rose = Color(0xFFE11D48);
  static const Color roseSoftLight = Color(0xFFFFE4E6);
  static const Color roseSoftDark = Color(0xFF4C0519);

  static const Color sky = Color(0xFF0284C7);
  static const Color skySoftLight = Color(0xFFE0F2FE);
  static const Color skySoftDark = Color(0xFF082F49);

  // Light Slate Neutrals
  static const Color lightBg = Color(0xFFF4F6F9);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceVariant = Color(0xFFEDF1F5);
  static const Color lightBorder = Color(0xFFE2E8F0);
  static const Color lightTextPrimary = Color(0xFF0B1220);
  static const Color lightTextSecondary = Color(0xFF475569);
  static const Color lightTextMuted = Color(0xFF64748B);

  // Dark Slate Neutrals (crisp OLED-friendly deep slate)
  static const Color darkBg = Color(0xFF090E14);
  static const Color darkSurface = Color(0xFF111822);
  static const Color darkSurfaceVariant = Color(0xFF1A2432);
  static const Color darkBorder = Color(0xFF233042);
  static const Color darkTextPrimary = Color(0xFFF1F5F9);
  static const Color darkTextSecondary = Color(0xFFCBD5E1);
  static const Color darkTextMuted = Color(0xFF94A3B8);
}

class PayBackTheme {
  const PayBackTheme._();

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: PayBackColors.emerald,
      brightness: Brightness.light,
      primary: PayBackColors.emeraldDeep,
      onPrimary: Colors.white,
      primaryContainer: PayBackColors.emeraldSoftLight,
      onPrimaryContainer: PayBackColors.emeraldDeep,
      secondary: const Color(0xFF334155),
      onSecondary: Colors.white,
      secondaryContainer: PayBackColors.lightSurfaceVariant,
      onSecondaryContainer: PayBackColors.lightTextPrimary,
      tertiary: PayBackColors.amber,
      error: PayBackColors.rose,
      surface: PayBackColors.lightSurface,
      onSurface: PayBackColors.lightTextPrimary,
      surfaceContainerHighest: PayBackColors.lightSurfaceVariant,
      outline: PayBackColors.lightBorder,
      outlineVariant: PayBackColors.lightBorder,
    );

    return _buildTheme(
      scheme: scheme,
      scaffoldBg: PayBackColors.lightBg,
      cardColor: PayBackColors.lightSurface,
      borderColor: PayBackColors.lightBorder,
      mutedText: PayBackColors.lightTextMuted,
      secondaryText: PayBackColors.lightTextSecondary,
      isDark: false,
    );
  }

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: PayBackColors.emeraldBright,
      brightness: Brightness.dark,
      primary: PayBackColors.emeraldBright,
      onPrimary: const Color(0xFF022C22),
      primaryContainer: PayBackColors.emeraldSoftDark,
      onPrimaryContainer: const Color(0xFFA7F3D0),
      secondary: const Color(0xFF94A3B8),
      onSecondary: const Color(0xFF0F172A),
      secondaryContainer: PayBackColors.darkSurfaceVariant,
      onSecondaryContainer: PayBackColors.darkTextPrimary,
      tertiary: const Color(0xFFF59E0B),
      error: const Color(0xFFFB7185),
      surface: PayBackColors.darkSurface,
      onSurface: PayBackColors.darkTextPrimary,
      surfaceContainerHighest: PayBackColors.darkSurfaceVariant,
      outline: PayBackColors.darkBorder,
      outlineVariant: PayBackColors.darkBorder,
    );

    return _buildTheme(
      scheme: scheme,
      scaffoldBg: PayBackColors.darkBg,
      cardColor: PayBackColors.darkSurface,
      borderColor: PayBackColors.darkBorder,
      mutedText: PayBackColors.darkTextMuted,
      secondaryText: PayBackColors.darkTextSecondary,
      isDark: true,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme scheme,
    required Color scaffoldBg,
    required Color cardColor,
    required Color borderColor,
    required Color mutedText,
    required Color secondaryText,
    required bool isDark,
  }) {
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scaffoldBg,
      splashFactory: InkSparkle.splashFactory,
    );

    final textTheme = base.textTheme.copyWith(
      displaySmall: base.textTheme.displaySmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -1.1,
        color: scheme.onSurface,
      ),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.7,
        color: scheme.onSurface,
      ),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.45,
        color: scheme.onSurface,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
        color: scheme.onSurface,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
        color: scheme.onSurface,
      ),
      titleSmall: base.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.05,
        color: secondaryText,
      ),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(
        color: scheme.onSurface,
      ),
      bodySmall: base.textTheme.bodySmall?.copyWith(
        color: mutedText,
      ),
      labelMedium: base.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
      ),
    );

    final overlayStyle = isDark
        ? SystemUiOverlayStyle.light.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.light,
          )
        : SystemUiOverlayStyle.dark.copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarIconBrightness: Brightness.dark,
          );

    return base.copyWith(
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: overlayStyle,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          fontSize: 21,
          letterSpacing: -0.4,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: isDark
                ? borderColor.withValues(alpha: 0.9)
                : borderColor.withValues(alpha: 0.85),
            width: 1,
          ),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: borderColor.withValues(alpha: 0.75),
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? PayBackColors.darkSurfaceVariant.withValues(alpha: 0.6)
            : PayBackColors.lightSurfaceVariant.withValues(alpha: 0.65),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor.withValues(alpha: 0.85)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.error),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 15,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            letterSpacing: -0.1,
          ),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cardColor,
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: borderColor),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        labelStyle: textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          fontSize: 13,
          color: scheme.onSurface,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.primaryContainer,
        height: 68,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? scheme.primary : mutedText,
            letterSpacing: -0.1,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cardColor,
        indicatorColor: scheme.primaryContainer,
        selectedIconTheme: IconThemeData(color: scheme.primary),
        unselectedIconTheme: IconThemeData(color: mutedText),
        selectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: scheme.primary,
        ),
        unselectedLabelTextStyle: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: mutedText,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 3,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardColor,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: borderColor),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        elevation: 4,
      ),
    );
  }
}
