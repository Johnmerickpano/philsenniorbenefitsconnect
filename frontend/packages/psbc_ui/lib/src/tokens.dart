import 'package:flutter/material.dart';

/// PhilSenior Benefits Connect colours.
///
/// Green is the institutional identity colour: used for primary actions, the
/// active navigation item and links, not as decoration. Status colours are
/// restrained and always paired with a text label.
abstract final class PsbcColors {
  // Brand (from the PhilSenior logo)
  static const brandEmerald = Color(0xFF157347); // logo emerald
  static const brandMint = Color(0xFF5FC79A); // logo mint: accents on dark panels

  // Identity
  static const primary = Color(0xFF186B61); // primary buttons, active nav, links
  static const primaryDark = Color(0xFF13574F); // pressed / hover
  static const panel = Color(0xFF183A36); // dark panel / header (login left panel, toasts, tooltips)
  static const heading = Color(0xFF0E2D28); // heading text
  static const primaryInk = heading; // dark institutional green for headings and emphasis
  static const mint = Color(0xFFE5F2EB); // soft mint panel: selected rows, active nav, match boxes
  static const mintStrong = Color(0xFFD0E8DB);
  static const cream = Color(0xFFF6F7EF); // page background
  static const surface = Color(0xFFFFFFFF); // cards
  static const surfaceMuted = Color(0xFFFAFAF5); // table header, read-only fields
  static const inputFill = Color(0xFFF7FAF3); // text fields
  static const info = Color(0xFFEAF1F4);
  static const infoInk = Color(0xFF2F5568);

  // Text
  static const text = Color(0xFF4A5750); // body text
  static const textMuted = Color(0xFF545655); // muted / helper text
  static const textSubtle = Color(0xFF8A928E); // placeholders, disabled

  // Lines
  static const border = Color(0xFFE1E0D8);
  static const borderStrong = Color(0xFFC8C8BF);

  // Status: green = active/verified, amber = pending/needs review,
  // red = rejected/critical, gray = inactive/archived, blue = informational.
  static const success = Color(0xFF237047);
  static const successBg = Color(0xFFE6F2EA);
  static const warning = Color(0xFF8A5300);
  static const warningBg = Color(0xFFFFF3D9);
  static const warningBorder = Color(0xFFE9C46A);
  static const attentionBg = Color(0xFFFFFBEE); // soft yellow: rows and cards that need attention
  static const danger = Color(0xFFB42318);
  static const dangerBg = Color(0xFFFDECEA);
  static const dangerBorder = Color(0xFFF1B5AF);
  static const neutralBg = Color(0xFFEEEEE9);
  static const neutralInk = Color(0xFF555D5A);
  static const blueBg = Color(0xFFE7EFF5);
  static const blueInk = Color(0xFF2E5A78);
}

abstract final class PsbcRadii {
  // Staff dashboard: small, consistent corners.
  static const control = 6.0; // buttons, inputs, badges, chips
  static const card = 8.0; // panels, tables, dialogs

  // Senior citizen app (larger, softer shapes for older users).
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const pill = 999.0;
}

abstract final class PsbcSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

/// Shared text styles that are not part of the Material text theme.
abstract final class PsbcTextStyles {
  /// OSCA IDs and other reference numbers: fixed-width digits and a slashed zero,
  /// so IDs line up and 0/O are easy to tell apart (design: ui.pdf).
  static const idFeatures = [FontFeature.tabularFigures(), FontFeature('zero')];

  static TextStyle id(BuildContext context, {Color color = PsbcColors.textMuted, double size = 12.5}) =>
      Theme.of(context).textTheme.bodySmall!.copyWith(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w500,
        letterSpacing: 0.4,
        fontFeatures: idFeatures,
      );
}
