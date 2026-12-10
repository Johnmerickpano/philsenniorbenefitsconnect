import 'package:flutter/material.dart';

/// PhilSenior Benefits Connect colours.
///
/// Green is the institutional identity colour: used for primary actions, the
/// active navigation item and links, not as decoration. Status colours are
/// restrained and always paired with a text label.
abstract final class PsbcColors {
  // Brand (from the PhilSenior logo; used by the senior app)
  static const brandEmerald = Color(0xFF157347);
  static const brandMint = Color(0xFF5FC79A);

  // Identity: deep forest green for the active nav pill, primary buttons and active controls.
  static const primary = Color(0xFF1E463A);
  static const primaryDark = Color(0xFF163529); // pressed / hover
  static const panel = Color(0xFF1E463A); // dark brand tiles, toasts, tooltips
  static const heading = Color(0xFF1A1F1C); // primary text
  static const primaryInk = heading;
  static const mint = Color(0xFFE5EEE9); // soft green tint: selected chips, match boxes, avatars
  static const mintStrong = Color(0xFFD3E2D9);
  static const cream = Color(0xFFF6F7F4); // app canvas
  static const sidebar = Color(0xFFEEF1EC); // left navigation surface
  static const surface = Color(0xFFFFFFFF); // cards and tables
  static const surfaceMuted = Color(0xFFF3F5F2); // table header, read-only fields
  static const inputFill = Color(0xFFF1F3EF); // text fields
  static const info = Color(0xFFEAF0EC); // informational callouts
  static const infoInk = Color(0xFF2E4A40);

  // Text
  static const text = Color(0xFF1A1F1C); // primary text
  static const textMuted = Color(0xFF5E6862); // secondary / muted text
  static const textSubtle = Color(0xFF8C948F); // placeholders, disabled

  // Lines
  static const border = Color(0xFFE2E7E3);
  static const borderStrong = Color(0xFFCCD3CE);

  // Status pills: positive (Active, Published, Success), warning (Pending, In review,
  // Awaiting confirmation), alert (Deceased, Cancelled, Restricted, New),
  // info (Bedridden/Proxy, Transferred). Always paired with a text label.
  static const success = Color(0xFF1E7E34);
  static const successBg = Color(0xFFE6F4EA);
  static const warning = Color(0xFFB45309);
  static const warningBg = Color(0xFFFEF3C7);
  static const warningBorder = Color(0xFFF2C94C);
  static const attentionBg = Color(0xFFFFFBEB); // soft yellow: rows and cards that need attention
  static const danger = Color(0xFFB91C1C);
  static const dangerBg = Color(0xFFFEE2E2);
  static const dangerBorder = Color(0xFFF5B5B5);
  static const neutralBg = Color(0xFFEDEFEC);
  static const neutralInk = Color(0xFF5E6862);
  static const blueBg = Color(0xFFE0E7FF);
  static const blueInk = Color(0xFF3730A3);
}

abstract final class PsbcRadii {
  // Staff dashboard: soft, consistent corners.
  static const control = 12.0; // buttons, inputs, chips
  static const card = 18.0; // cards, tables, dialogs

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

  /// Monospace face for IDs on the staff dashboard (design screenshots).
  static const monoFamily = 'JetBrainsMono';

  static TextStyle id(BuildContext context, {Color color = PsbcColors.textMuted, double size = 12.5}) {
    final soft = PsbcSurfaces.of(context).soft;
    return Theme.of(context).textTheme.bodySmall!.copyWith(
      color: color,
      fontSize: soft ? size + 0.5 : size,
      fontWeight: FontWeight.w500,
      letterSpacing: soft ? 0 : 0.4,
      fontFamily: soft ? monoFamily : null,
      package: soft ? 'psbc_ui' : null,
      fontFeatures: idFeatures,
    );
  }
}

/// Soft ("neumorphic") surfaces of the staff dashboard: canvas, sidebar and
/// cards share one off-white tone and are separated by paired light/dark
/// shadows; inputs sit in slightly darker wells (design screenshots).
abstract final class PsbcSoft {
  static const canvas = Color(0xFFF4F5F0);
  static const well = Color(0xFFECEFE8); // inputs, drop zone, search
  static const wellBorder = Color(0xFFDCE0D9);
  static const line = Color(0xFFDFE1DB); // table edges, dividers
  static const tableHead = Color(0xFFEDEFEA);
  static const selected = Color(0xFFE4ECE9); // selected filter chip / tab
  static const selectedBorder = Color(0xFFB7C2BC);
  static const primary = Color(0xFF144237);
  static const avatar = Color(0xFFE6EBE9);

  static const _dark = Color(0x2B7C887F);
  static const card = [
    BoxShadow(color: _dark, blurRadius: 36, offset: Offset(10, 12)),
    BoxShadow(color: Color(0xF2FFFFFF), blurRadius: 28, offset: Offset(-8, -8)),
  ];
  static const raised = [
    BoxShadow(color: Color(0x337C887F), blurRadius: 14, offset: Offset(4, 5)),
    BoxShadow(color: Color(0xFFFFFFFF), blurRadius: 10, offset: Offset(-4, -4)),
  ];
  static const pressedPrimary = [BoxShadow(color: Color(0x47144237), blurRadius: 16, offset: Offset(3, 6))];
}

/// How shared surfaces (cards, tables, IDs) look under the current theme.
/// The staff dashboard theme registers the soft style; the senior app uses
/// the default white cards with hairline borders.
@immutable
class PsbcSurfaces extends ThemeExtension<PsbcSurfaces> {
  const PsbcSurfaces({required this.soft});
  final bool soft;

  static const classic = PsbcSurfaces(soft: false);
  static PsbcSurfaces of(BuildContext context) => Theme.of(context).extension<PsbcSurfaces>() ?? classic;

  @override
  PsbcSurfaces copyWith({bool? soft}) => PsbcSurfaces(soft: soft ?? this.soft);

  @override
  PsbcSurfaces lerp(PsbcSurfaces? other, double t) => t < 0.5 ? this : (other ?? this);
}

/// Elevation used across the staff dashboard: soft and low.
abstract final class PsbcShadows {
  static const card = [
    BoxShadow(color: Color(0x0F1E463A), blurRadius: 24, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0A1A1F1C), blurRadius: 3, offset: Offset(0, 1)),
  ];
  static const control = [BoxShadow(color: Color(0x0D1A1F1C), blurRadius: 6, offset: Offset(0, 2))];
}
