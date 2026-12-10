import 'package:flutter/material.dart';

import 'i18n.dart';
import 'tokens.dart';

/// The PhilSenior mark: an open hand holding a family that forms a heart.
///
/// On dark backgrounds pass [onDark] so the green mark sits on a white tile
/// and keeps its contrast.
class PsbcLogoMark extends StatelessWidget {
  const PsbcLogoMark({super.key, this.size = 44, this.onDark = false});
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      'assets/brand/mark.png',
      package: 'psbc_ui',
      width: size,
      height: size,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    if (!onDark) return image;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * 0.22)),
      child: Image.asset('assets/brand/mark.png', package: 'psbc_ui', excludeFromSemantics: true),
    );
  }
}

/// "PHILSENIOR / BENEFITS CONNECT" wordmark with the mark. The lettering uses
/// the app's own typeface (Plus Jakarta Sans on the dashboard, Roboto in the senior app):
/// a heavy, letter-spaced name over a light, widely spaced tagline.
class PsbcWordmark extends StatelessWidget {
  const PsbcWordmark({super.key, this.logoSize = 44, this.light = false});
  final double logoSize;

  /// White lettering (and a tiled mark) for dark backgrounds.
  final bool light;

  @override
  Widget build(BuildContext context) {
    // Logo colours: deep emerald name over a lighter mint tagline.
    final name = light ? Colors.white : PsbcColors.brandEmerald;
    final tagline = light ? Colors.white.withValues(alpha: 0.78) : PsbcColors.brandMint;
    return Semantics(
      label: 'PhilSenior Benefits Connect',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            PsbcLogoMark(size: logoSize, onDark: light),
            SizedBox(width: logoSize * 0.26),
            // Shrinks rather than overflows if the space is ever too narrow.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'PHILSENIOR',
                      style: TextStyle(
                        fontSize: logoSize * 0.42,
                        fontWeight: FontWeight.w700,
                        letterSpacing: logoSize * 0.05,
                        color: name,
                        height: 1.05,
                      ),
                    ),
                    SizedBox(height: logoSize * 0.04),
                    Text(
                      'BENEFITS CONNECT',
                      style: TextStyle(
                        // Never below 9 px so the tagline stays readable in the sidebar.
                        fontSize: (logoSize * 0.2).clamp(9, 40),
                        fontWeight: FontWeight.w400,
                        letterSpacing: (logoSize * 0.2).clamp(9, 40) * 0.42,
                        color: tagline,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uppercase, letter-spaced section label ("RECORD LOOKUP", "SUMMARY METRICS").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.icon, this.color = PsbcColors.primary, this.trailing});
  final String text;
  final IconData? icon;
  final Color color;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) ...[Icon(icon, size: 16, color: color), const SizedBox(width: 6)],
      Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall!.copyWith(color: color, letterSpacing: 1.6),
      ),
      if (trailing != null) ...[const SizedBox(width: 8), trailing!],
    ],
  );
}

/// The OSCA footer shown on the login page and in the app.
class OscaFooter extends StatelessWidget {
  const OscaFooter({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.account_balance_outlined, color: PsbcColors.textMuted, size: 26),
        const SizedBox(height: 8),
        Text(
          context.tr('Office for Senior Citizens Affairs'),
          textAlign: TextAlign.center,
          style: t.titleSmall!.copyWith(color: PsbcColors.primaryInk),
        ),
        const SizedBox(height: 4),
        Text(
          'OROQUIETA CITY · MISAMIS OCCIDENTAL',
          textAlign: TextAlign.center,
          style: t.labelSmall!.copyWith(letterSpacing: 1.4),
        ),
        if (!compact) ...[
          const SizedBox(height: 14),
          Text(
            'PHILSENIOR BENEFITS CONNECT',
            textAlign: TextAlign.center,
            style: t.labelSmall!.copyWith(color: PsbcColors.textSubtle, letterSpacing: 2, fontSize: 10),
          ),
        ],
      ],
    );
  }
}

/// Outlined "🌐 ENG ⌄" language picker. Stateless: the app owns the value.
class LanguageSwitcher extends StatelessWidget {
  const LanguageSwitcher({super.key, required this.value, required this.onChanged, this.large = false});
  final AppLanguage value;
  final ValueChanged<AppLanguage> onChanged;
  final bool large;

  @override
  Widget build(BuildContext context) => PopupMenuButton<AppLanguage>(
    tooltip: context.tr('Change language'),
    initialValue: value,
    position: PopupMenuPosition.under,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.md)),
    onSelected: onChanged,
    itemBuilder: (context) => [
      for (final l in AppLanguage.values)
        PopupMenuItem(
          value: l,
          child: Row(
            children: [
              SizedBox(
                width: 40,
                child: Text(l.code, style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              Text(l.label),
            ],
          ),
        ),
    ],
    child: Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 18 : 12, vertical: large ? 14 : 8),
      decoration: BoxDecoration(
        color: PsbcColors.surface,
        borderRadius: BorderRadius.circular(large ? PsbcRadii.lg : PsbcRadii.md),
        border: Border.all(color: PsbcColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.language, size: large ? 24 : 18, color: PsbcColors.primary),
          SizedBox(width: large ? 10 : 6),
          Text(
            value.code,
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: large ? 16 : 13, color: PsbcColors.primaryInk),
          ),
          const SizedBox(width: 4),
          Icon(Icons.expand_more, size: large ? 22 : 18, color: PsbcColors.textMuted),
        ],
      ),
    ),
  );
}

/// Staff dashboard brand mark: a white shield-check on a rounded forest-green tile.
class PsbcShieldMark extends StatelessWidget {
  const PsbcShieldMark({super.key, this.size = 44});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: PsbcSoft.primary,
      borderRadius: BorderRadius.circular(size * 0.27),
      boxShadow: [
        BoxShadow(
          color: PsbcSoft.primary.withValues(alpha: 0.35),
          blurRadius: size * 0.3,
          offset: Offset(0, size * 0.1),
        ),
      ],
    ),
    child: Icon(Icons.verified_user_outlined, color: Colors.white, size: size * 0.52),
  );
}
