import 'package:flutter/material.dart';

import 'tokens.dart';

/// Builds the shared Material theme.
///
/// * default: the OSCA staff dashboard. Inter, compact controls, small radii,
///   sentence-case buttons, flat bordered surfaces.
/// * [large]: the senior citizen app. Roboto, larger text and controls,
///   softer shapes for older users.
ThemeData buildPsbcTheme({bool large = false}) => large ? _seniorTheme() : _staffTheme();

ColorScheme get _scheme => ColorScheme.fromSeed(
  seedColor: PsbcColors.primary,
  primary: PsbcColors.primary,
  onPrimary: Colors.white,
  surface: PsbcColors.surface,
  error: PsbcColors.danger,
);

// ---------------------------------------------------------------- staff dashboard

ThemeData _staffTheme() {
  const family = 'Inter';
  final base = ThemeData(useMaterial3: true, colorScheme: _scheme, fontFamily: family, package: 'psbc_ui');
  TextStyle s(double size, FontWeight weight, {Color color = PsbcColors.text, double height = 1.4}) => TextStyle(
    fontFamily: family,
    package: 'psbc_ui',
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: 0,
  );
  const w4 = FontWeight.w400, w5 = FontWeight.w500, w6 = FontWeight.w600, w7 = FontWeight.w700;

  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(PsbcRadii.control),
    borderSide: BorderSide(color: color, width: width),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.control));
  final buttonText = s(14, w6, height: 1.2);

  return base.copyWith(
    scaffoldBackgroundColor: PsbcColors.cream,
    visualDensity: VisualDensity.standard,
    textTheme: base.textTheme.copyWith(
      // Scale: 24 / 20 / 16 / 14 / 13 / 12 — weights 400–700 only.
      displaySmall: s(24, w7, color: PsbcColors.primaryInk, height: 1.25),
      headlineMedium: s(22, w6, color: PsbcColors.primaryInk, height: 1.3),
      headlineSmall: s(20, w6, color: PsbcColors.primaryInk, height: 1.3),
      titleLarge: s(16, w6, color: PsbcColors.primaryInk),
      titleMedium: s(15, w6, color: PsbcColors.heading),
      titleSmall: s(14, w6, color: PsbcColors.heading),
      bodyLarge: s(15, w4, height: 1.5),
      bodyMedium: s(14, w4),
      bodySmall: s(13, w4, color: PsbcColors.textMuted),
      labelLarge: s(14, w6),
      labelMedium: s(13, w5),
      labelSmall: s(12, w5, color: PsbcColors.textMuted),
    ),
    dividerTheme: const DividerThemeData(color: PsbcColors.border, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: PsbcColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PsbcRadii.card),
        side: const BorderSide(color: PsbcColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PsbcColors.inputFill,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: s(14, w4, color: PsbcColors.textSubtle),
      labelStyle: s(14, w5, color: PsbcColors.textMuted),
      prefixIconColor: PsbcColors.textSubtle,
      suffixIconColor: PsbcColors.textMuted,
      border: border(PsbcColors.borderStrong),
      enabledBorder: border(PsbcColors.border),
      focusedBorder: border(PsbcColors.primary, 2),
      errorBorder: border(PsbcColors.danger),
      focusedErrorBorder: border(PsbcColors.danger, 2),
      errorStyle: s(12.5, w5, color: PsbcColors.danger),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PsbcColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: PsbcColors.neutralBg,
        disabledForegroundColor: PsbcColors.textSubtle,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: shape,
        textStyle: buttonText,
        elevation: 0,
      ),
    ),
    // Secondary action: neutral outline, dark text (green is reserved for primary actions).
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PsbcColors.text,
        backgroundColor: PsbcColors.surface,
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        side: const BorderSide(color: PsbcColors.borderStrong),
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: PsbcColors.primary,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: PsbcColors.textMuted, shape: shape),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: PsbcColors.surface,
      selectedColor: PsbcColors.mint,
      side: const BorderSide(color: PsbcColors.border),
      shape: shape,
      labelStyle: s(13, w5),
      showCheckmark: false,
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
      side: const BorderSide(color: PsbcColors.borderStrong, width: 1.5),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: PsbcColors.mint,
        selectedForegroundColor: PsbcColors.primaryInk,
        side: const BorderSide(color: PsbcColors.borderStrong),
        shape: shape,
        textStyle: s(13, w5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: PsbcColors.surface,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.card)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: PsbcColors.surface,
      elevation: 2,
      textStyle: s(14, w4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PsbcRadii.control),
        side: const BorderSide(color: PsbcColors.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: PsbcColors.panel,
      contentTextStyle: s(14, w5, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.control)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: PsbcColors.panel, borderRadius: BorderRadius.circular(4)),
      textStyle: s(12, w5, color: Colors.white),
    ),
  );
}

// ---------------------------------------------------------------- senior citizen app

ThemeData _seniorTheme() {
  const scale = 1.18;
  final base = ThemeData(useMaterial3: true, colorScheme: _scheme, fontFamily: 'Roboto', package: 'psbc_ui');
  TextStyle s(double size, FontWeight weight, {Color color = PsbcColors.text, double? spacing, double? height}) =>
      TextStyle(
        fontFamily: 'Roboto',
        package: 'psbc_ui',
        fontSize: size * scale,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        height: height,
      );

  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(PsbcRadii.lg),
    borderSide: const BorderSide(color: PsbcColors.border),
  );

  return base.copyWith(
    scaffoldBackgroundColor: PsbcColors.cream,
    textTheme: base.textTheme.copyWith(
      displaySmall: s(34, FontWeight.w900, color: PsbcColors.primaryInk, spacing: -0.8),
      headlineMedium: s(26, FontWeight.w800, color: PsbcColors.primaryInk, spacing: -0.4),
      headlineSmall: s(22, FontWeight.w800, color: PsbcColors.primaryInk, spacing: -0.3),
      titleLarge: s(18, FontWeight.w700, color: PsbcColors.primaryInk),
      titleMedium: s(15, FontWeight.w700, color: PsbcColors.heading),
      titleSmall: s(13.5, FontWeight.w700, color: PsbcColors.heading),
      bodyLarge: s(16, FontWeight.w400, height: 1.45),
      bodyMedium: s(14, FontWeight.w400, height: 1.4),
      bodySmall: s(12.5, FontWeight.w400, color: PsbcColors.textMuted, height: 1.35),
      labelLarge: s(14, FontWeight.w700, spacing: 0.6),
      labelMedium: s(12, FontWeight.w700, spacing: 0.4),
      labelSmall: s(11, FontWeight.w700, color: PsbcColors.textMuted, spacing: 1.2),
    ),
    dividerTheme: const DividerThemeData(color: PsbcColors.border, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: PsbcColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PsbcRadii.xl),
        side: const BorderSide(color: PsbcColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PsbcColors.inputFill,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 22),
      hintStyle: s(16, FontWeight.w400, color: PsbcColors.textSubtle),
      labelStyle: s(14, FontWeight.w500, color: PsbcColors.textMuted),
      border: inputBorder,
      enabledBorder: inputBorder,
      focusedBorder: inputBorder.copyWith(borderSide: const BorderSide(color: PsbcColors.primary, width: 2)),
      errorBorder: inputBorder.copyWith(borderSide: const BorderSide(color: PsbcColors.danger)),
      focusedErrorBorder: inputBorder.copyWith(borderSide: const BorderSide(color: PsbcColors.danger, width: 2)),
      errorStyle: s(12.5, FontWeight.w500, color: PsbcColors.danger),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: PsbcColors.primary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: PsbcColors.primary.withValues(alpha: 0.45),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(0, 64),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.lg)),
        textStyle: s(16, FontWeight.w800, spacing: 1.0),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: PsbcColors.primary,
        backgroundColor: PsbcColors.surface,
        minimumSize: const Size(0, 60),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        side: const BorderSide(color: PsbcColors.primary, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.lg)),
        textStyle: s(15, FontWeight.w800, spacing: 1.0),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: PsbcColors.primary, textStyle: s(13, FontWeight.w800, spacing: 0.8)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: PsbcColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.xl)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: PsbcColors.panel,
      contentTextStyle: s(14, FontWeight.w500, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.md)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: PsbcColors.panel, borderRadius: BorderRadius.circular(6)),
      textStyle: s(12, FontWeight.w500, color: Colors.white),
    ),
  );
}
