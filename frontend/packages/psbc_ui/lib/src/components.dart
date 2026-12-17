import 'package:flutter/material.dart';

import 'format.dart';
import 'i18n.dart';
import 'motion.dart';
import 'tokens.dart';

/// White panel with a hairline border. Used once per section; panels are not
/// nested inside each other.
class PsbcCard extends StatelessWidget {
  const PsbcCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    this.borderColor = PsbcColors.border,
    this.radius = PsbcRadii.card,
    this.shadow = true,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Defaults to white (senior app) or the soft canvas tone (staff dashboard).
  final Color? color;
  final Color? borderColor;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final soft = PsbcSurfaces.of(context).soft;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? (soft ? PsbcSoft.canvas : PsbcColors.surface),
        borderRadius: BorderRadius.circular(radius),
        // Staff dashboard: raised off the canvas by paired light/dark shadows, with a
        // white top edge. Senior app: white card with a hairline border.
        border: soft
            ? Border.all(color: const Color(0xB3FFFFFF), width: 1.2)
            : (borderColor == null ? null : Border.all(color: borderColor!)),
        boxShadow: !shadow ? null : (soft ? PsbcSoft.card : PsbcShadows.card),
      ),
      child: child,
    );
  }
}

/// Compact, fully rounded text badge.
class Pill extends StatelessWidget {
  const Pill(
    this.label, {
    super.key,
    this.background = PsbcColors.neutralBg,
    this.foreground = PsbcColors.neutralInk,
    this.icon,
    this.border,
    this.radius = PsbcRadii.pill,
  });
  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;
  final Color? border;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(radius),
      border: border == null ? null : Border.all(color: border!),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 13, color: foreground), const SizedBox(width: 4)],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: foreground, height: 1.3),
          ),
        ),
      ],
    ),
  );
}

/// Human label of a record status.
String statusLabel(BuildContext context, String status) => context.tr(switch (status) {
  'ACTIVE' => 'Active',
  'BEDRIDDEN_PROXY' => 'Bedridden/Proxy',
  'DECEASED' => 'Deceased',
  'TRANSFERRED' => 'Transferred',
  'PENDING_VERIFICATION' => 'Pending verification',
  'VERIFIED' => 'Verified',
  'INACTIVE' => 'Inactive',
  'FOR_REVIEW' => 'For review',
  'ARCHIVED' => 'Archived',
  _ => status,
});

/// Record status: coloured dot + label. Green = active/verified,
/// amber = pending/needs review, blue = informational (proxy), gray = closed.
/// A pending deceased report shows as "Deceased · pending verification".
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status, this.reviewFlag});
  final String status;
  final String? reviewFlag;

  @override
  Widget build(BuildContext context) {
    final pendingDeath = reviewFlag == 'DECEASED_VERIFICATION' && status != 'DECEASED';
    final label = pendingDeath
        ? '${context.tr('Deceased')} · ${context.tr('pending verification')}'
        : statusLabel(context, status);
    final soft = PsbcSurfaces.of(context).soft;
    final (Color bg, Color fg) = pendingDeath
        ? (PsbcColors.warningBg, PsbcColors.warning)
        : switch (status) {
            'ACTIVE' || 'VERIFIED' => (PsbcColors.successBg, PsbcColors.success),
            // Dashboard design: Bedridden/Proxy is a grey-green pill with forest-green text.
            'BEDRIDDEN_PROXY' when soft => (const Color(0xFFE6EAE7), PsbcSoft.primary),
            'BEDRIDDEN_PROXY' || 'TRANSFERRED' => (PsbcColors.blueBg, PsbcColors.blueInk),
            'PENDING_VERIFICATION' || 'FOR_REVIEW' => (PsbcColors.warningBg, PsbcColors.warning),
            'DECEASED' => (PsbcColors.dangerBg, PsbcColors.danger),
            _ => (PsbcColors.neutralBg, PsbcColors.neutralInk), // inactive, archived
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(PsbcRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}

/// One figure in the dashboard's summary strip: label, value, one line of
/// context. [attention] marks a figure that needs action (amber accent).
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.footnote,
    this.attention = false,
    this.progress,
    this.onTap,
    this.count,
  });
  final String label;
  final String value;
  final Widget? footnote;
  final bool attention;
  final double? progress;
  final VoidCallback? onTap;

  /// When set, the figure counts up to this number instead of showing [value].
  final int? count;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final figureStyle = t.displaySmall!.copyWith(
      fontSize: 26,
      color: attention ? PsbcColors.warning : PsbcColors.primaryInk,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final reduced = PsbcMotion.reduced(context);
    return InkWell(
      onTap: onTap,
      // No hover tint and no hand cursor on the figures.
      hoverColor: Colors.transparent,
      mouseCursor: MouseCursor.defer,
      child: Container(
        decoration: BoxDecoration(
          // Needs attention: soft yellow card with an amber edge.
          color: attention ? PsbcColors.attentionBg : null,
          border: Border(left: BorderSide(color: attention ? PsbcColors.warningBorder : Colors.transparent, width: 3)),
        ),
        padding: const EdgeInsets.fromLTRB(17, 16, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: t.bodySmall!.copyWith(fontWeight: FontWeight.w500)),
            const SizedBox(height: 6),
            count == null
                ? Text(value, style: figureStyle)
                : CountUpText(value: count!, format: Fmt.count, style: figureStyle),
            if (progress != null) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: progress!.clamp(0, 1).toDouble()),
                  duration: reduced ? Duration.zero : PsbcMotion.count,
                  curve: PsbcMotion.curve,
                  builder: (context, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 4,
                    backgroundColor: PsbcColors.neutralBg,
                    color: PsbcColors.primary,
                  ),
                ),
              ),
            ],
            if (footnote != null) ...[
              const SizedBox(height: 6),
              DefaultTextStyle(style: t.bodySmall!, child: footnote!),
            ],
          ],
        ),
      ),
    );
  }
}

/// Empty state: plain icon, title, explanation and optional next action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 20 : 36, horizontal: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: PsbcColors.textSubtle, size: compact ? 24 : 28),
            const SizedBox(height: 10),
            Text(title, textAlign: TextAlign.center, style: t.titleSmall),
            if (message != null) ...[
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Text(message!, textAlign: TextAlign.center, style: t.bodySmall),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 14), action!],
          ],
        ),
      ),
    );
  }
}

/// Error state with a retry button.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry, this.compact = false});
  final String message;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: EmptyState(
      compact: compact,
      icon: Icons.error_outline,
      title: context.tr('Could not load this section'),
      message: message,
      action: onRetry == null
          ? null
          : OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(context.tr('Try again')),
            ),
    ),
  );
}

/// Grey placeholder block used while loading.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.height = 16, this.width, this.radius = 4});
  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(color: PsbcColors.neutralBg, borderRadius: BorderRadius.circular(radius)),
  );
}

/// A few skeleton rows.
class LoadingRows extends StatelessWidget {
  const LoadingRows({super.key, this.rows = 4, this.height = 16});
  final int rows;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.tr('Loading'),
    child: Column(
      children: [
        for (var i = 0; i < rows; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SkeletonBox(height: height, width: double.infinity),
          ),
      ],
    ),
  );
}

/// Column definition for [PsbcTable].
class PsbcColumn {
  const PsbcColumn(this.label, {this.flex = 1, this.align = TextAlign.left});
  final String label;
  final int flex;
  final TextAlign align;
}

/// Data table: tinted header row, 1px row dividers, hover on clickable rows.
class PsbcTable extends StatelessWidget {
  const PsbcTable({
    super.key,
    required this.columns,
    required this.rows,
    this.rowColors,
    this.onRowTap,
    this.minWidth = 760,
  });
  final List<PsbcColumn> columns;

  /// Below this width the table keeps its layout and scrolls horizontally
  /// instead of squeezing columns until words break mid-letter.
  final double minWidth;
  final List<List<Widget>> rows;
  final List<Color?>? rowColors;
  final void Function(int index)? onRowTap;

  static const _hPad = 20.0;

  Alignment _align(TextAlign a) => switch (a) {
    TextAlign.right || TextAlign.end => Alignment.centerRight,
    TextAlign.center => Alignment.center,
    _ => Alignment.centerLeft,
  };

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final table = _table(context);
      if (!c.hasBoundedWidth || c.maxWidth >= minWidth) return table;
      return Scrollbar(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: minWidth, child: table),
        ),
      );
    },
  );

  Widget _table(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final soft = PsbcSurfaces.of(context).soft;
    final line = soft ? PsbcSoft.line : PsbcColors.border;
    // Rounded, bordered table box with a tinted header row (design screenshots).
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: soft ? PsbcSoft.canvas : PsbcColors.surface,
        borderRadius: BorderRadius.circular(soft ? 16 : 12),
        border: Border.all(color: line, width: soft ? 1.2 : 1),
      ),
      child: Column(
        children: [
          Container(
            padding: EdgeInsets.symmetric(horizontal: _hPad + (soft ? 2 : 0), vertical: soft ? 13 : 14),
            decoration: BoxDecoration(
              color: soft ? PsbcSoft.tableHead : PsbcColors.surfaceMuted,
              border: Border(bottom: BorderSide(color: line)),
            ),
            child: Row(
              children: [
                for (final c in columns)
                  Expanded(
                    flex: c.flex,
                    // Uppercase, letter-spaced column headers (design: ui.pdf).
                    child: Text(
                      c.label.toUpperCase(),
                      textAlign: c.align,
                      style: t.labelSmall!.copyWith(
                        fontWeight: FontWeight.w600,
                        color: PsbcColors.textMuted,
                        letterSpacing: soft ? 1.0 : 0.8,
                        fontSize: soft ? 12 : 11,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (var i = 0; i < rows.length; i++)
            Material(
              color: rowColors?[i] ?? Colors.transparent,
              child: InkWell(
                onTap: onRowTap == null ? null : () => onRowTap!(i),
                // No hover tint and no hand cursor: rows stay still under the mouse.
                hoverColor: Colors.transparent,
                mouseCursor: MouseCursor.defer,
                child: Container(
                  constraints: BoxConstraints(minHeight: soft ? 64 : 60),
                  padding: EdgeInsets.symmetric(horizontal: _hPad + (soft ? 2 : 0), vertical: soft ? 14 : 10),
                  decoration: BoxDecoration(
                    // The box draws the outer edge, so the last row has no line of its own.
                    border: i == rows.length - 1 ? null : Border(bottom: BorderSide(color: line)),
                  ),
                  child: Row(
                    children: [
                      for (var c = 0; c < columns.length; c++)
                        Expanded(
                          flex: columns[c].flex,
                          child: Align(alignment: _align(columns[c].align), child: rows[i][c]),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Placeholder shaped like a [PsbcTable] while its rows load.
class TableSkeleton extends StatelessWidget {
  const TableSkeleton({super.key, this.rows = 5, this.flexes = const [5, 3, 1, 4, 3]});
  final int rows;
  final List<int> flexes;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.tr('Loading'),
    child: Column(
      children: [
        Container(
          height: 37,
          decoration: const BoxDecoration(
            color: PsbcColors.surfaceMuted,
            border: Border.symmetric(horizontal: BorderSide(color: PsbcColors.border)),
          ),
        ),
        for (var r = 0; r < rows; r++)
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: PsbcColors.border)),
            ),
            child: Row(
              children: [
                for (var c = 0; c < flexes.length; c++)
                  Expanded(
                    flex: flexes[c],
                    child: Padding(
                      padding: const EdgeInsets.only(right: 24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Vary widths so it reads as text, not a grid of bars.
                          FractionallySizedBox(
                            widthFactor: c == 0 ? 0.8 : (0.5 + ((r + c) % 3) * 0.15),
                            child: const SkeletonBox(height: 11),
                          ),
                          if (c == 0) ...[
                            const SizedBox(height: 6),
                            const FractionallySizedBox(widthFactor: 0.45, child: SkeletonBox(height: 9)),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// "‹ 1 2 3 ›" pagination with a "Showing X of Y" summary.
class Paginator extends StatelessWidget {
  const Paginator({super.key, required this.page, required this.totalPages, required this.onPage, this.summary});
  final int page;
  final int totalPages;
  final ValueChanged<int> onPage;
  final String? summary;

  @override
  Widget build(BuildContext context) {
    final pages = <int>{1, page - 1, page, page + 1, totalPages}.where((p) => p >= 1 && p <= totalPages).toList()
      ..sort();
    Widget box(Widget child, {bool active = false, VoidCallback? onTap, String? tooltip, String? semantics}) => Tooltip(
      message: tooltip ?? '',
      child: Semantics(
        button: true,
        selected: active,
        label: semantics,
        child: Material(
          color: active ? PsbcColors.primary : PsbcColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PsbcRadii.control),
            side: BorderSide(color: active ? PsbcColors.primary : PsbcColors.border),
          ),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(PsbcRadii.control),
            child: SizedBox(width: 32, height: 32, child: Center(child: child)),
          ),
        ),
      ),
    );
    final items = <Widget>[];
    int? previous;
    for (final p in pages) {
      if (previous != null && p - previous > 1) {
        items.add(const Padding(padding: EdgeInsets.symmetric(horizontal: 4), child: Text('…')));
      }
      items.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: box(
            Text(
              '$p',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: p == page ? Colors.white : PsbcColors.text,
              ),
            ),
            active: p == page,
            semantics: 'Page $p',
            onTap: p == page ? null : () => onPage(p),
          ),
        ),
      );
      previous = p;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        children: [
          if (summary != null) Expanded(child: Text(summary!, style: Theme.of(context).textTheme.bodySmall)),
          if (summary == null) const Spacer(),
          if (totalPages > 1) ...[
            box(
              const Icon(Icons.chevron_left, size: 18),
              onTap: page > 1 ? () => onPage(page - 1) : null,
              tooltip: context.tr('Previous page'),
            ),
            const SizedBox(width: 2),
            ...items,
            const SizedBox(width: 2),
            box(
              const Icon(Icons.chevron_right, size: 18),
              onTap: page < totalPages ? () => onPage(page + 1) : null,
              tooltip: context.tr('Next page'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Supporting-document check: ✓ Letter (verified), ● ID (submitted), ✕ Med (missing).
class DocChip extends StatelessWidget {
  const DocChip({super.key, required this.label, required this.status});
  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon, tip) = switch (status) {
      'VERIFIED' => (PsbcColors.successBg, PsbcColors.success, Icons.check_rounded, 'Verified'),
      'NOT_REQUIRED' => (PsbcColors.neutralBg, PsbcColors.neutralInk, Icons.remove_rounded, 'Not required'),
      'SUBMITTED' => (PsbcColors.warningBg, PsbcColors.warning, Icons.circle, 'Submitted, awaiting check'),
      _ => (PsbcColors.dangerBg, PsbcColors.danger, Icons.close_rounded, 'Missing'),
    };
    return Tooltip(
      message: '$label: ${context.tr(tip)}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: status == 'SUBMITTED' ? 7 : 12, color: fg),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg, letterSpacing: 0.3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Notice box. Staff dashboard: compact, left-accented. Senior app ([large]):
/// the larger rounded box from the app design.
class InfoNotice extends StatelessWidget {
  const InfoNotice({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.shield_outlined,
    this.background = PsbcColors.info,
    this.foreground = PsbcColors.infoInk,
    this.large = false,
  });
  final String title;
  final String? message;
  final IconData icon;
  final Color background;
  final Color foreground;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (!large) {
      // Dashboard info boxes are soft rounded panels with a hairline edge; coloured
      // notices (errors, warnings) keep their tint.
      final soft = PsbcSurfaces.of(context).soft;
      final plainInfo = soft && background == PsbcColors.info;
      return Container(
        padding: soft ? const EdgeInsets.fromLTRB(18, 16, 18, 16) : const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: plainInfo ? const Color(0xFFE9EEEA) : background,
          borderRadius: BorderRadius.circular(soft ? 14 : PsbcRadii.control),
          border: soft
              ? Border.all(color: plainInfo ? const Color(0xFFD5DDD8) : foreground.withValues(alpha: 0.25))
              : Border(left: BorderSide(color: foreground, width: 3)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, color: foreground, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: t.titleSmall!.copyWith(fontSize: 13.5, color: PsbcColors.text)),
                  if (message != null) ...[const SizedBox(height: 2), Text(message!, style: t.bodySmall)],
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(PsbcRadii.xl)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: foreground, size: 30),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleMedium!.copyWith(color: PsbcColors.primaryInk)),
                if (message != null) ...[
                  const SizedBox(height: 4),
                  Text(message!, style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Label above a form control. Staff dashboard: plain sentence-case label.
/// Senior app ([large]): the uppercase green label with icon from the app design.
class FieldLabel extends StatelessWidget {
  const FieldLabel({super.key, required this.label, this.icon, required this.child, this.large = false});
  final String label;
  final IconData? icon;
  final Widget child;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (!large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: t.labelMedium!.copyWith(fontWeight: FontWeight.w600, color: PsbcColors.text),
          ),
          const SizedBox(height: 6),
          child,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 22, color: PsbcColors.primary), const SizedBox(width: 8)],
            Flexible(
              child: Text(
                label.toUpperCase(),
                style: t.labelMedium!.copyWith(color: PsbcColors.primary, letterSpacing: 1.2, fontSize: 14),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}

/// Count formatted with thousands separators, or a skeleton while null.
class CountText extends StatelessWidget {
  const CountText(this.value, {super.key, this.style});
  final num? value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) =>
      value == null ? const SkeletonBox(width: 60, height: 28) : Text(Fmt.count(value), style: style);
}

/// Sunken text-field well of the staff dashboard: soft inner shadow along the
/// top edge, light lower edge and a hairline border (design screenshots).
/// Wrap a [TextField] whose decoration has no fill or enabled border.
class SoftInset extends StatelessWidget {
  const SoftInset({super.key, required this.child, this.radius = 14});
  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _InsetPainter(radius),
    child: child,
  );
}

class _InsetPainter extends CustomPainter {
  _InsetPainter(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.drawRRect(rrect, Paint()..color = PsbcSoft.well);
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRRect(
      rrect.shift(const Offset(1.5, 3)).inflate(5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..color = const Color(0x2E7C887F)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawRRect(
      rrect.shift(const Offset(-1.5, -3)).inflate(5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = const Color(0xB3FFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.restore();
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = PsbcSoft.wellBorder,
    );
  }

  @override
  bool shouldRepaint(covariant _InsetPainter old) => old.radius != radius;
}
