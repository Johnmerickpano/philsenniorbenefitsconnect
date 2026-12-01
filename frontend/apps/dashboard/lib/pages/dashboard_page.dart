import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../web_files.dart';
import '../widgets/batch_panel.dart';
import '../widgets/proxy_panel.dart';
import '../widgets/record_dialogs.dart';
import '../widgets/records_section.dart';
import '../widgets/review_panel.dart';

/// Overview for a Records Officer: what needs attention first (review queue,
/// proxy documents), then records, payouts and Excel operations.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final openFlags = ref.watch(openFlagsProvider).value ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PageHeader(),
        const SizedBox(height: 20),
        const _SummaryStrip(),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, c) {
            final review = SectionCard(
              header: SectionHeader(
                title: context.tr('Review queue'),
                subtitle: context.tr('Records held until a staff member decides.'),
                actions: [
                  TextButton(
                    onPressed: () => context.go('/review'),
                    child: Text(openFlags > 0 ? 'Open queue (${Fmt.count(openFlags)})' : 'Open queue'),
                  ),
                ],
              ),
              child: const ReviewPanel(compact: true),
            );
            final proxies = SectionCard(
              header: SectionHeader(
                title: context.tr('Authorized representatives'),
                badge: const RestrictedBadge(),
                subtitle: context.tr('Proxy claimants and supporting documents.'),
                actions: [
                  OutlinedButton.icon(
                    onPressed: () => showRegisterProxy(context),
                    icon: const Icon(Icons.person_add_alt_outlined, size: 18),
                    label: Text(context.tr('Register proxy')),
                  ),
                ],
              ),
              child: const ProxyList(compact: true),
            );
            if (c.maxWidth < 1000) return Column(children: [review, const SizedBox(height: 20), proxies]);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: review),
                const SizedBox(width: 20),
                Expanded(flex: 5, child: proxies),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        const RecordsSection(pageSize: 7),
        const SizedBox(height: 20),
        const _PayoutsThisQuarter(),
        const SizedBox(height: 20),
        SectionCard(
          header: SectionHeader(
            title: context.tr('Excel batch & reports'),
            subtitle: context.tr('Import masterlists and export quarterly, liquidation and registry reports.'),
          ),
          child: const BatchPanel(),
        ),
      ],
    );
  }
}

class _PageHeader extends ConsumerWidget {
  const _PageHeader();

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final file = await pickXlsx();
    if (file == null || !context.mounted) return;
    try {
      final (job, problems) = await ref.read(apiProvider).uploadMasterlist(file.name, file.bytes);
      ref.refreshData();
      if (context.mounted) {
        toast(context, '${file.name} uploaded. Check the import preview.');
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => ImportPreviewDialog(job: job, problems: problems),
        );
      }
    } catch (e) {
      if (context.mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final profile = ref.watch(profileProvider);
    final now = DateTime.now();
    final quarter = ref.watch(metaProvider).value?.currentQuarter;
    final details = [
      DateFormat('EEEE, MMMM d, y').format(Fmt.manila(now)),
      if (quarter != null && quarter.contains('-')) 'Reporting quarter ${quarter.split('-').reversed.join(' ')}',
    ].join('  ·  ');
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 12,
      spacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${Fmt.greeting(now)}, ${profile?.firstName ?? ''}', style: t.headlineMedium),
            const SizedBox(height: 4),
            Text(details, style: t.bodySmall),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _import(context, ref),
              icon: const Icon(Icons.upload_file_outlined, size: 18),
              label: Text(context.tr('Import Excel')),
            ),
            FilledButton.icon(
              onPressed: () => showRecordForm(context),
              icon: const Icon(Icons.add, size: 18),
              label: Text(context.tr('Add record')),
            ),
          ],
        ),
      ],
    );
  }
}

/// Four key figures in one bordered strip (not four separate cards).
class _SummaryStrip extends ConsumerWidget {
  const _SummaryStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) => PsbcCard(
    padding: EdgeInsets.zero,
    child: AsyncValueView<DashboardSummary>(
      value: ref.watch(summaryProvider),
      onRetry: () => ref.invalidate(summaryProvider),
      compact: true,
      loading: const Padding(padding: EdgeInsets.all(16), child: LoadingRows(rows: 2)),
      builder: (context, s) {
        final quarter = s.quarter.contains('-') ? s.quarter.split('-').reversed.join(' ') : s.quarter;
        final activeShare = s.totalRecords == 0 ? 0.0 : s.activePensioners / s.totalRecords;
        final tiles = [
          StatCard(
            label: context.tr('Beneficiary records'),
            value: Fmt.count(s.totalRecords),
            count: s.totalRecords,
            footnote: Text(
              s.addedThisQuarter > 0
                  ? '+${Fmt.count(s.addedThisQuarter)} added in $quarter'
                  : 'No new records in $quarter',
            ),
            onTap: () => context.go('/records'),
          ),
          StatCard(
            label: context.tr('Active pensioners'),
            value: Fmt.count(s.activePensioners),
            count: s.activePensioners,
            progress: activeShare,
            footnote: Text('${(activeShare * 100).round()}% of all records'),
          ),
          StatCard(
            label: context.tr('Authorized representatives'),
            value: Fmt.count(s.representativeTotal),
            count: s.representativeTotal,
            footnote: Text(
              s.awaitingDocumentCheck > 0
                  ? '${Fmt.count(s.awaitingDocumentCheck)} awaiting document check'
                  : 'All documents checked',
              style: s.awaitingDocumentCheck > 0 ? const TextStyle(color: PsbcColors.warning) : null,
            ),
            onTap: () => context.go('/proxies'),
          ),
          StatCard(
            label: context.tr('Awaiting review'),
            value: Fmt.count(s.flaggedTotal),
            count: s.flaggedTotal,
            attention: s.flaggedTotal > 0,
            footnote: Text(
              s.flaggedTotal > 0
                  ? '${Fmt.count(s.flaggedDuplicates)} possible duplicates · ${Fmt.count(s.flaggedDeceased)} deceased reports'
                  : 'Nothing waiting',
            ),
            onTap: () => context.go('/review'),
          ),
        ];
        return LayoutBuilder(
          builder: (context, c) {
            final perRow = c.maxWidth >= 900 ? 4 : 2;
            final rows = <Widget>[];
            for (var i = 0; i < tiles.length; i += perRow) {
              if (i > 0) rows.add(const Divider());
              rows.add(
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var j = i; j < i + perRow && j < tiles.length; j++) ...[
                        if (j > i) const VerticalDivider(width: 1, thickness: 1, color: PsbcColors.border),
                        Expanded(child: tiles[j]),
                      ],
                    ],
                  ),
                ),
              );
            }
            return Column(children: rows);
          },
        );
      },
    ),
  );
}

/// This quarter's payout schedules (from the payout schedule API).
class _PayoutsThisQuarter extends ConsumerWidget {
  const _PayoutsThisQuarter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final quarter = ref.watch(metaProvider).value?.currentQuarter ?? '';
    return SectionCard(
      padBody: false,
      header: SectionHeader(
        title: context.tr('Payout schedules this quarter'),
        subtitle: context.tr('Published schedules are shown to senior citizens in the app.'),
        actions: [TextButton(onPressed: () => context.go('/payouts'), child: const Text('Manage schedules'))],
      ),
      child: quarter.isEmpty
          ? const Padding(padding: EdgeInsets.all(20), child: LoadingRows(rows: 2))
          : AsyncValueView<List<Schedule>>(
              value: ref.watch(schedulesProvider(quarter)),
              onRetry: () => ref.invalidate(schedulesProvider(quarter)),
              compact: true,
              loading: const Padding(padding: EdgeInsets.all(20), child: LoadingRows(rows: 2)),
              isEmpty: (list) => list.isEmpty,
              empty: EmptyState(
                compact: true,
                icon: Icons.event_busy_outlined,
                title: 'No payout schedules for this quarter',
                action: OutlinedButton(onPressed: () => context.go('/payouts'), child: const Text('Create a schedule')),
              ),
              builder: (context, list) => PsbcTable(
                columns: const [
                  PsbcColumn('Date and time', flex: 3),
                  PsbcColumn('Venue', flex: 4),
                  PsbcColumn('Barangays', flex: 2),
                  PsbcColumn('Amount', flex: 2, align: TextAlign.right),
                  PsbcColumn('Status', flex: 2, align: TextAlign.right),
                ],
                onRowTap: (_) => context.go('/payouts'),
                rows: [
                  for (final s in list)
                    [
                      Text('${Fmt.isoDate(s.date)}, ${Fmt.timeOfDay(s.time)}', style: t.bodyMedium),
                      Text(s.venue, style: t.bodyMedium, overflow: TextOverflow.ellipsis),
                      Text('${s.barangayCodes.length}', style: t.bodyMedium),
                      Text(
                        Fmt.money(s.amount),
                        style: t.bodyMedium!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                      scheduleStatusBadge(s.status),
                    ],
                ],
              ),
            ),
    );
  }
}

/// Draft (gray) / Published (green) / Cancelled (red).
Widget scheduleStatusBadge(String status) => switch (status) {
  'PUBLISHED' => const Pill('Published', background: PsbcColors.successBg, foreground: PsbcColors.success),
  'CANCELLED' => const Pill('Cancelled', background: PsbcColors.dangerBg, foreground: PsbcColors.danger),
  _ => const Pill('Draft'),
};
