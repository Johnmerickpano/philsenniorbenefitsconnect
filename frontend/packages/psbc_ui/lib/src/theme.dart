import 'package:flutter/material.dart';

import 'tokens.dart';

/// Builds the shared Material theme.
///
/// * default: the OSCA staff dashboard. Plus Jakarta Sans, soft off-white
///   surfaces with paired light/dark shadows, sentence-case buttons.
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
  // Plus Jakarta Sans on soft off-white surfaces (design screenshots).
  const family = 'PlusJakartaSans';
  const primary = PsbcSoft.primary;
  final scheme = _scheme.copyWith(primary: primary, surface: PsbcSoft.canvas, surfaceTint: Colors.transparent);
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: family, package: 'psbc_ui');
  TextStyle s(double size, FontWeight weight, {Color color = PsbcColors.text, double height = 1.4, double spacing = 0}) =>
      TextStyle(
        fontFamily: family,
        package: 'psbc_ui',
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: spacing,
      );
  const w4 = FontWeight.w400, w5 = FontWeight.w500, w6 = FontWeight.w600, w7 = FontWeight.w700;

  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(PsbcRadii.control),
    borderSide: BorderSide(color: color, width: width),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.control));
  final buttonText = s(14, w6, height: 1.2);
  WidgetStateProperty<double> lift(double rest) =>
      WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.disabled) ? 0 : (st.contains(WidgetState.pressed) ? 1 : rest));

  return base.copyWith(
    scaffoldBackgroundColor: PsbcSoft.canvas,
    canvasColor: PsbcSoft.canvas,
    visualDensity: VisualDensity.standard,
    extensions: const [PsbcSurfaces(soft: true)],
    textTheme: base.textTheme.copyWith(
      // Page titles bold 28, card titles 20, section headers 16.
      displaySmall: s(26, w7, color: PsbcColors.heading, height: 1.2, spacing: -0.6),
      headlineMedium: s(23, w7, color: PsbcColors.heading, height: 1.2, spacing: -0.5),
      headlineSmall: s(18, w6, color: PsbcColors.heading, height: 1.3, spacing: -0.3),
      titleLarge: s(15.5, w6, color: PsbcColors.heading, spacing: -0.2),
      titleMedium: s(14.5, w6, color: PsbcColors.heading),
      titleSmall: s(14, w6, color: PsbcColors.heading),
      bodyLarge: s(14.5, w4, height: 1.5),
      bodyMedium: s(14, w4),
      bodySmall: s(12.5, w4, color: PsbcColors.textMuted),
      labelLarge: s(14, w6),
      labelMedium: s(13, w5),
      labelSmall: s(12, w5, color: PsbcColors.textMuted),
    ),
    dividerTheme: const DividerThemeData(color: PsbcSoft.line, thickness: 1, space: 1),
    cardTheme: CardThemeData(
      color: PsbcSoft.canvas,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.card)),
    ),
    // Inputs sit in soft, slightly darker wells.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: PsbcSoft.well,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      hintStyle: s(14.5, w4, color: PsbcColors.textSubtle),
      labelStyle: s(14.5, w5, color: PsbcColors.textMuted),
      prefixIconColor: PsbcColors.textMuted,
      suffixIconColor: PsbcColors.textMuted,
      border: border(PsbcSoft.wellBorder),
      enabledBorder: border(PsbcSoft.wellBorder),
      focusedBorder: border(primary, 1.6),
      errorBorder: border(PsbcColors.danger),
      focusedErrorBorder: border(PsbcColors.danger, 1.6),
      errorStyle: s(12.5, w5, color: PsbcColors.danger),
    ),
    // Primary: deep green with a soft green glow underneath.
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.disabled) ? PsbcSoft.well : primary,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.disabled) ? PsbcColors.textSubtle : Colors.white,
        ),
        overlayColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.08)),
        minimumSize: const WidgetStatePropertyAll(Size(0, 42)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 22)),
        shape: WidgetStatePropertyAll(shape),
        textStyle: WidgetStatePropertyAll(buttonText),
        elevation: lift(5),
        shadowColor: WidgetStatePropertyAll(primary.withValues(alpha: 0.55)),
      ),
    ),
    // Secondary: raised off-white button, white top edge, soft shadow.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.disabled) ? PsbcColors.textSubtle : PsbcColors.text,
        ),
        backgroundColor: const WidgetStatePropertyAll(PsbcSoft.canvas),
        overlayColor: WidgetStatePropertyAll(primary.withValues(alpha: 0.05)),
        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 18)),
        side: const WidgetStatePropertyAll(BorderSide(color: Colors.white, width: 1.2)),
        elevation: lift(4),
        shadowColor: const WidgetStatePropertyAll(Color(0x8C7C887F)),
        shape: WidgetStatePropertyAll(shape),
        textStyle: WidgetStatePropertyAll(buttonText),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: primary,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: shape,
        textStyle: buttonText,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: PsbcColors.textMuted, shape: shape),
    ),
    // Filter chips: raised when off, soft green with an outline when selected.
    chipTheme: ChipThemeData(
      backgroundColor: PsbcSoft.canvas,
      selectedColor: PsbcSoft.selected,
      side: WidgetStateBorderSide.resolveWith(
        (st) => BorderSide(color: st.contains(WidgetState.selected) ? PsbcSoft.selectedBorder : Colors.white, width: 1.2),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelStyle: s(14, w6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      elevation: 3,
      pressElevation: 1,
      shadowColor: const Color(0x8C7C887F),
      selectedShadowColor: Colors.transparent,
      showCheckmark: false,
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      fillColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? primary : PsbcSoft.well),
      side: const BorderSide(color: PsbcSoft.wellBorder, width: 1.5),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: primary,
      inactiveTrackColor: PsbcSoft.well,
      thumbColor: primary,
      trackHeight: 8,
      overlayColor: Color(0x1F144237),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: PsbcSoft.canvas,
        selectedBackgroundColor: PsbcSoft.selected,
        selectedForegroundColor: PsbcColors.heading,
        side: const BorderSide(color: PsbcSoft.wellBorder),
        shape: shape,
        textStyle: s(13.5, w6),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: PsbcSoft.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x667C887F),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.card + 4)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: PsbcSoft.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 6,
      shadowColor: const Color(0x667C887F),
      textStyle: s(14.5, w5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PsbcRadii.control),
        side: const BorderSide(color: Colors.white),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: primary,
      contentTextStyle: s(14, w5, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.control)),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: primary, borderRadius: BorderRadius.circular(6)),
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
