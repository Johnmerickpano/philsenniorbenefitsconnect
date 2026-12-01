import 'package:flutter/material.dart';

/// PhilSenior Benefits Connect colours.
///
/// Green is the institutional identity colour: used for primary actions, the
/// active navigation item and links, not as decoration. Status colours are
/// restrained and always paired with a text label.
abstract final class PsbcColors {
  // Identity
  static const primary = Color(0xFF176B62); // primary actions, active nav, links
  static const primaryDark = Color(0xFF125A52); // pressed / hover
  static const primaryInk = Color(0xFF173B38); // dark institutional green: headings, sidebar text
  static const mint = Color(0xFFE6F0EC); // selected rows / active nav background
  static const mintStrong = Color(0xFFD4E6DE);
  static const cream = Color(0xFFF7F7F0); // page background
  static const surface = Colors.white;
  static const surfaceMuted = Color(0xFFFAFAF7); // table header, read-only fields
  static const info = Color(0xFFEAF1F4);
  static const infoInk = Color(0xFF2F5568);

  // Text (dark charcoal scale)
  static const text = Color(0xFF1F2624);
  static const textMuted = Color(0xFF5A6461);
  static const textSubtle = Color(0xFF858E8B);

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
