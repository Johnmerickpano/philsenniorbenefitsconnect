import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

/// Administrators: security concerns reported by staff, newest first.
class SecurityPage extends ConsumerWidget {
  const SecurityPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(securityReportsProvider);
    final open = value.value?.$2 ?? 0;
    return SectionCard(
      padBody: false,
      header: SectionHeader(
        title: context.tr('Security reports'),
        badge: open > 0
            ? Pill(
                '$open new',
                background: PsbcColors.dangerBg,
                foreground: PsbcColors.danger,
                icon: Icons.priority_high,
              )
            : null,
        subtitle: context.tr('Concerns reported by staff. Each report and review is kept in the audit log.'),
      ),
      child: AsyncValueView<(List<SecurityReport>, int)>(
        value: value,
        onRetry: () => ref.invalidate(securityReportsProvider),
        loading: const Padding(padding: EdgeInsets.all(20), child: LoadingRows(rows: 3)),
        isEmpty: (r) => r.$1.isEmpty,
        empty: const EmptyState(
          icon: Icons.verified_user_outlined,
          title: 'No security reports',
          message: 'When a staff member reports a concern, it appears here.',
        ),
        builder: (context, r) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final report in r.$1) _ReportTile(report: report)],
        ),
      ),
    );
  }
}

class _ReportTile extends ConsumerWidget {
  const _ReportTile({required this.report});
  final SecurityReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    // One rounded, bordered card per report (design screenshots).
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(24, 20, 20, 20),
      decoration: BoxDecoration(
        color: report.reviewed ? PsbcSoft.canvas : const Color(0xFFFFFCFA),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: report.reviewed ? PsbcSoft.line : PsbcColors.dangerBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(context.tr(report.categoryLabel), style: t.titleSmall),
                    report.reviewed
                        ? const Pill('Reviewed', background: PsbcColors.successBg, foreground: PsbcColors.success)
                        : const Pill('New', background: PsbcColors.dangerBg, foreground: PsbcColors.danger),
                  ],
                ),
                const SizedBox(height: 6),
                Text(report.description, style: t.bodyMedium),
                const SizedBox(height: 8),
                Text(
                  [
                    'Reported by ${report.reporterName}${report.reporterStaffId.isEmpty ? '' : ' (${report.reporterStaffId})'}',
                    Fmt.dateTime(report.reportedAt),
                    if (report.reviewed) 'Reviewed by ${report.reviewedBy ?? '—'} · ${Fmt.dateTime(report.reviewedAt)}',
                  ].join('  ·  '),
                  style: t.bodySmall,
                ),
              ],
            ),
          ),
          if (!report.reviewed) ...[
            const SizedBox(width: 12),
            BusyButton(
              outlined: true,
              label: context.tr('Mark as reviewed'),
              icon: Icons.check_rounded,
              onPressed: () async {
                try {
                  await ref.read(apiProvider).reviewSecurityReport(report.id);
                  ref.refreshData();
                  if (context.mounted) toast(context, context.tr('Report marked as reviewed.'));
                } catch (e) {
                  if (context.mounted) toast(context, errorText(e), error: true);
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}
