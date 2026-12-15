import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class HisaabColors {
  // User-specified brand tokens (Light Mode)
  static const primary = Color(0xFF6741C8);
  static const primaryLight = Color(0xFF8360DF);
  static const primaryDark = Color(0xFF512EAD);
  static const secondary = Color(0xFFE9DFFF);
  static const secondarySoft = Color(0xFFF3ECFF);
  static const background = Color(0xFFFAF7FF);
  static const surface = Color(0xFFFFFFFF);
  static const textPrimary = Color(0xFF29213D);
  static const textSecondary = Color(0xFF6E6587);
  static const border = Color(0xFFEAE0FF);
  static const shadow = Color(0x126741C8);

  // Dark counterpart
  static const darkBackground = Color(0xFF161124);
  static const darkSurface = Color(0xFF211A36);
  static const darkSurfaceElevated = Color(0xFF2B2245);
  static const darkPrimary = Color(0xFF9C7CF5);
  static const darkSecondary = Color(0xFF392B61);
  static const darkTextPrimary = Color(0xFFF3ECFF);
  static const darkTextSecondary = Color(0xFFB3A7D1);
  static const darkBorder = Color(0xFF3A3059);

  // Semantic financial colors
  static const positive = Color(0xFF138A63);
  static const positiveBg = Color(0xFFE6F7F0);
  static const positiveDarkBg = Color(0xFF16382E);

  static const negative = Color(0xFFD6456B);
  static const negativeBg = Color(0xFFFCEBF0);
  static const negativeDarkBg = Color(0xFF3D1C2B);

  static const warning = Color(0xFFC97A16);
  static const warningBg = Color(0xFFFFF4E3);
  static const warningDarkBg = Color(0xFF3A2A14);

  // Soft youthful chart palette
  static const chartPalette = <Color>[
    Color(0xFF6741C8),
    Color(0xFFE86A8D),
    Color(0xFF2FA37C),
    Color(0xFF4B84E8),
    Color(0xFFE38B29),
    Color(0xFFB05AE6),
    Color(0xFF2AA7C9),
    Color(0xFF8C6CE6),
  ];

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF6741C8),
      Color(0xFF835CE6),
    ],
  );
}

class HisaabThemeExtension extends ThemeExtension<HisaabThemeExtension> {
  const HisaabThemeExtension({
    required this.cardSurface,
    required this.softSurface,
    required this.borderColor,
    required this.mutedText,
    required this.positiveColor,
    required this.positiveSurface,
    required this.negativeColor,
    required this.negativeSurface,
    required this.warningColor,
    required this.warningSurface,
  });

  final Color cardSurface;
  final Color softSurface;
  final Color borderColor;
  final Color mutedText;
  final Color positiveColor;
  final Color positiveSurface;
  final Color negativeColor;
  final Color negativeSurface;
  final Color warningColor;
  final Color warningSurface;

  static const light = HisaabThemeExtension(
    cardSurface: HisaabColors.surface,
    softSurface: HisaabColors.secondarySoft,
    borderColor: HisaabColors.border,
    mutedText: HisaabColors.textSecondary,
    positiveColor: HisaabColors.positive,
    positiveSurface: HisaabColors.positiveBg,
    negativeColor: HisaabColors.negative,
    negativeSurface: HisaabColors.negativeBg,
    warningColor: HisaabColors.warning,
    warningSurface: HisaabColors.warningBg,
  );

  static const dark = HisaabThemeExtension(
    cardSurface: HisaabColors.darkSurface,
    softSurface: HisaabColors.darkSurfaceElevated,
    borderColor: HisaabColors.darkBorder,
    mutedText: HisaabColors.darkTextSecondary,
    positiveColor: Color(0xFF56D4A4),
    positiveSurface: HisaabColors.positiveDarkBg,
    negativeColor: Color(0xFFFF7E9D),
    negativeSurface: HisaabColors.negativeDarkBg,
    warningColor: Color(0xFFF6B756),
    warningSurface: HisaabColors.warningDarkBg,
  );

  @override
  ThemeExtension<HisaabThemeExtension> copyWith({
    Color? cardSurface,
    Color? softSurface,
    Color? borderColor,
    Color? mutedText,
    Color? positiveColor,
    Color? positiveSurface,
    Color? negativeColor,
    Color? negativeSurface,
    Color? warningColor,
    Color? warningSurface,
  }) {
    return HisaabThemeExtension(
      cardSurface: cardSurface ?? this.cardSurface,
      softSurface: softSurface ?? this.softSurface,
      borderColor: borderColor ?? this.borderColor,
      mutedText: mutedText ?? this.mutedText,
      positiveColor: positiveColor ?? this.positiveColor,
      positiveSurface: positiveSurface ?? this.positiveSurface,
      negativeColor: negativeColor ?? this.negativeColor,
      negativeSurface: negativeSurface ?? this.negativeSurface,
      warningColor: warningColor ?? this.warningColor,
      warningSurface: warningSurface ?? this.warningSurface,
    );
  }

  @override
  ThemeExtension<HisaabThemeExtension> lerp(
    covariant ThemeExtension<HisaabThemeExtension>? other,
    double t,
  ) {
    if (other is! HisaabThemeExtension) return this;
    return HisaabThemeExtension(
      cardSurface: Color.lerp(cardSurface, other.cardSurface, t)!,
      softSurface: Color.lerp(softSurface, other.softSurface, t)!,
      borderColor: Color.lerp(borderColor, other.borderColor, t)!,
      mutedText: Color.lerp(mutedText, other.mutedText, t)!,
      positiveColor: Color.lerp(positiveColor, other.positiveColor, t)!,
      positiveSurface: Color.lerp(positiveSurface, other.positiveSurface, t)!,
      negativeColor: Color.lerp(negativeColor, other.negativeColor, t)!,
      negativeSurface: Color.lerp(negativeSurface, other.negativeSurface, t)!,
      warningColor: Color.lerp(warningColor, other.warningColor, t)!,
      warningSurface: Color.lerp(warningSurface, other.warningSurface, t)!,
    );
  }
}

extension HisaabThemeX on BuildContext {
  HisaabThemeExtension get hisaab =>
      Theme.of(this).extension<HisaabThemeExtension>() ??
      HisaabThemeExtension.light;
}

abstract final class HisaabTheme {
  static ThemeData light() {
    final baseText = GoogleFonts.plusJakartaSansTextTheme();
    final headingStyle = GoogleFonts.outfit(color: HisaabColors.textPrimary);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: HisaabColors.primary,
      brightness: Brightness.light,
      primary: HisaabColors.primary,
      onPrimary: Colors.white,
      secondary: HisaabColors.secondary,
      onSecondary: HisaabColors.textPrimary,
      surface: HisaabColors.surface,
      onSurface: HisaabColors.textPrimary,
      error: HisaabColors.negative,
      onError: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: HisaabColors.background,
      extensions: const [HisaabThemeExtension.light],
      textTheme: baseText.copyWith(
        displayLarge: headingStyle.copyWith(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -0.6),
        displayMedium: headingStyle.copyWith(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.4),
        headlineMedium: headingStyle.copyWith(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleLarge: headingStyle.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
        titleMedium: baseText.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: HisaabColors.textPrimary),
        bodyLarge: baseText.bodyLarge?.copyWith(fontSize: 15, color: HisaabColors.textPrimary),
        bodyMedium: baseText.bodyMedium?.copyWith(fontSize: 13.5, color: HisaabColors.textPrimary),
        bodySmall: baseText.bodySmall?.copyWith(fontSize: 12, color: HisaabColors.textSecondary),
        labelLarge: baseText.labelLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: HisaabColors.background,
        foregroundColor: HisaabColors.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: headingStyle.copyWith(
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: HisaabColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: HisaabColors.border, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: HisaabColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: HisaabColors.textSecondary, fontSize: 14),
        labelStyle: const TextStyle(color: HisaabColors.textSecondary, fontSize: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: HisaabColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: HisaabColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: HisaabColors.primary, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: HisaabColors.negative),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: HisaabColors.negative, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: HisaabColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: HisaabColors.primary,
          backgroundColor: HisaabColors.surface,
          side: const BorderSide(color: HisaabColors.border, width: 1.3),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(999),
          ),
          textStyle: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: HisaabColors.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          textStyle: baseText.labelLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: HisaabColors.surface,
          foregroundColor: HisaabColors.textPrimary,
          selectedBackgroundColor: HisaabColors.secondary,
          selectedForegroundColor: HisaabColors.primary,
          side: const BorderSide(color: HisaabColors.border),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: baseText.labelLarge?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: HisaabColors.secondarySoft,
        selectedColor: HisaabColors.secondary,
        labelStyle: const TextStyle(
          color: HisaabColors.textPrimary,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        side: const BorderSide(color: HisaabColors.border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: HisaabColors.textPrimary,
        contentTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: const DividerThemeData(
        color: HisaabColors.border,
        thickness: 1,
        space: 1,
      ),
    );
  }

  static ThemeData dark() {
    final baseText = GoogleFonts.plusJakartaSansTextTheme(ThemeData.dark().textTheme);
    final headingStyle = GoogleFonts.outfit(color: HisaabColors.darkTextPrimary);

    final colorScheme = ColorScheme.fromSeed(
      seedColor: HisaabColors.darkPrimary,
      brightness: Brightness.dark,
      primary: HisaabColors.darkPrimary,
      onPrimary: Colors.white,
      secondary: HisaabColors.darkSecondary,
      onSecondary: HisaabColors.darkTextPrimary,
      surface: HisaabColors.darkSurface,
      onSurface: HisaabColors.darkTextPrimary,
      error: const Color(0xFFFF7E9D),
      onError: Colors.black,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: HisaabColors.darkBackground,
      extensions: const [HisaabThemeExtension.dark],
      textTheme: baseText.copyWith(
        displayLarge: headingStyle.copyWith(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -0.6),
        displayMedium: headingStyle.copyWith(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.4),
        headlineMedium: headingStyle.copyWith(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleLarge: headingStyle.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
        titleMedium: baseText.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: HisaabColors.darkTextPrimary),
        bodyLarge: baseText.bodyLarge?.copyWith(fontSize: 15, color: HisaabColors.darkTextPrimary),
        bodyMedium: baseText.bodyMedium?.copyWith(fontSize: 13.5, color: HisaabColors.darkTextPrimary),
        bodySmall: baseText.bodySmall?.copyWith(fontSize: 12, color: HisaabColors.darkTextSecondary),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: HisaabColors.darkBackground,
        foregroundColor: HisaabColors.darkTextPrimary,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: headingStyle.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      cardTheme: CardThemeData(
        color: HisaabColors.darkSurface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: HisaabColors.darkBorder, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: HisaabColors.darkSurfaceElevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: HisaabColors.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: HisaabColors.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: HisaabColors.darkPrimary, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: HisaabColors.darkPrimary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: HisaabColors.darkTextPrimary,
          backgroundColor: HisaabColors.darkSurface,
          side: const BorderSide(color: HisaabColors.darkBorder, width: 1.3),
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: HisaabColors.darkSurface,
          foregroundColor: HisaabColors.darkTextPrimary,
          selectedBackgroundColor: HisaabColors.darkSecondary,
          selectedForegroundColor: HisaabColors.darkTextPrimary,
          side: const BorderSide(color: HisaabColors.darkBorder),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: baseText.labelLarge?.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: HisaabColors.darkSurfaceElevated,
        contentTextStyle: const TextStyle(color: HisaabColors.darkTextPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      dividerTheme: const DividerThemeData(color: HisaabColors.darkBorder, thickness: 1),
    );
  }
}

/// Tabular numeral text style helper so monetary values align crisply.
TextStyle tabularStyle(TextStyle? base) {
  return (base ?? const TextStyle()).copyWith(
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

IconData categoryIconData(String key) {
  return switch (key) {
    'restaurant' || 'utensils' => Icons.restaurant_rounded,
    'shopping_basket' || 'shopping-basket' => Icons.shopping_basket_rounded,
    'directions_car' || 'car' => Icons.directions_car_rounded,
    'home' => Icons.home_rounded,
    'shopping_bag' || 'shopping-bag' => Icons.shopping_bag_rounded,
    'flight' || 'plane' => Icons.flight_takeoff_rounded,
    'movie' || 'film' => Icons.movie_rounded,
    'favorite' || 'heart-pulse' => Icons.favorite_rounded,
    'bolt' || 'zap' => Icons.bolt_rounded,
    'account_balance_wallet' || 'wallet' => Icons.account_balance_wallet_rounded,
    'laptop_mac' || 'briefcase' => Icons.laptop_mac_rounded,
    'trending_up' || 'trending-up' => Icons.trending_up_rounded,
    'card_giftcard' || 'gift' => Icons.card_giftcard_rounded,
    'attach_money' || 'plus-circle' => Icons.currency_rupee_rounded,
    'coffee' => Icons.local_cafe_rounded,
    'pets' => Icons.pets_rounded,
    'school' => Icons.school_rounded,
    'sports' => Icons.sports_esports_rounded,
    'fitness' => Icons.fitness_center_rounded,
    'circle-dot' || 'tag' => Icons.category_rounded,
    _ => Icons.category_rounded,
  };
}
