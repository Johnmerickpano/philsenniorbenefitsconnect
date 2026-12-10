import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../web_files.dart';
import '../widgets/backup_section.dart';
import '../widgets/batch_panel.dart';
import '../widgets/proxy_panel.dart';
import '../widgets/record_dialogs.dart';
import '../widgets/records_section.dart';
import '../widgets/review_panel.dart';

/// Overview for a Administrative Staff: what needs attention first (review queue,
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
        const _ProxyRequestsCard(),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, c) {
            final review = SectionCard(
              header: SectionHeader(
                title: context.tr('Review queue'),
                subtitle: context.tr('Records held until a staff member decides.'),
                actions: [
                  OutlinedButton.icon(
                    onPressed: () => context.go('/review'),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: Text(openFlags > 0 ? 'Open queue (${Fmt.count(openFlags)})' : 'Open queue'),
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
                    label: Text(context.tr('Register walk-in')),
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
      'City of Oroquieta',
      if (quarter != null && quarter.contains('-')) '${quarter.split('-').reversed.join(' ')} Social Pension',
      DateFormat('MMM d, y').format(Fmt.manila(now)),
      if (profile != null) '${Fmt.greeting(now)}, ${profile.firstName}',
    ].join(' · ');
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
            Text(context.tr('Dashboard Overview'), style: t.headlineMedium),
            const SizedBox(height: 4),
            Text(details, style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted)),
            const SizedBox(height: 4),
            LastBackupNote(onOpenSettings: () => context.go('/settings')),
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
              icon: const Icon(Icons.person_add_alt_outlined, size: 19),
              label: Text(context.tr('Register Beneficiary')),
            ),
          ],
        ),
      ],
    );
  }
}

/// Four key figures, each on its own soft card: uppercase label, icon tile,
/// large figure and one small status pill (design screenshots).
class _SummaryStrip extends ConsumerWidget {
  const _SummaryStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncValueView<DashboardSummary>(
    value: ref.watch(summaryProvider),
    onRetry: () => ref.invalidate(summaryProvider),
    compact: true,
    loading: const PsbcCard(child: LoadingRows(rows: 2)),
    builder: (context, s) {
      final quarter = s.quarter.contains('-') ? s.quarter.split('-').reversed.join(' ') : s.quarter;
      final activeShare = s.totalRecords == 0 ? 0 : (s.activePensioners * 100 / s.totalRecords).round();
      final tiles = [
        _StatTile(
          label: context.tr('Active seniors'),
          icon: Icons.elderly_rounded,
          count: s.activePensioners,
          pill: s.addedThisQuarter > 0 ? '+${Fmt.count(s.addedThisQuarter)} in $quarter' : '$activeShare% of records',
          onTap: () => context.go('/records'),
        ),
        _StatTile(
          label: context.tr('Review queue'),
          icon: Icons.content_copy_rounded,
          count: s.flaggedTotal,
          pill: s.flaggedTotal > 0 ? '${Fmt.count(s.flaggedTotal)} flags' : 'Clear',
          pillColors: s.flaggedTotal > 0
              ? (const Color(0xFFFBF1D8), const Color(0xFF8A5A0B))
              : (PsbcColors.successBg, PsbcColors.success),
          onTap: () => context.go('/review'),
        ),
        _StatTile(
          label: context.tr('Authorized reps'),
          icon: Icons.family_restroom_rounded,
          count: s.representativeTotal,
          pill: s.awaitingDocumentCheck > 0 ? '${Fmt.count(s.awaitingDocumentCheck)} to check' : 'All checked',
          pillColors: s.awaitingDocumentCheck > 0
              ? (const Color(0xFFFBF1D8), const Color(0xFF8A5A0B))
              : (PsbcColors.successBg, PsbcColors.success),
          onTap: () => context.go('/proxies'),
        ),
        _StatTile(
          label: context.tr('Beneficiary records'),
          icon: Icons.groups_2_outlined,
          count: s.totalRecords,
          pill: '${Fmt.count(s.flaggedDeceased)} deceased reports',
          pillColors: (const Color(0xFFE6EAE7), PsbcSoft.primary),
          onTap: () => context.go('/records'),
        ),
      ];
      return LayoutBuilder(
        builder: (context, c) {
          final perRow = c.maxWidth >= 1000 ? 4 : (c.maxWidth >= 520 ? 2 : 1);
          const gap = 24.0;
          final width = (c.maxWidth - gap * (perRow - 1)) / perRow;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final tile in tiles) SizedBox(width: width, child: tile)],
          );
        },
      );
    },
  );
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.icon,
    required this.count,
    required this.pill,
    this.pillColors = (PsbcColors.successBg, PsbcColors.success),
    this.onTap,
  });
  final String label;
  final IconData icon;
  final int count;
  final String pill;
  final (Color, Color) pillColors;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return GestureDetector(
      onTap: onTap,
      child: PsbcCard(
        padding: const EdgeInsets.fromLTRB(20, 20, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label.toUpperCase(),
                    style: t.labelSmall!.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.9, fontSize: 12.5),
                  ),
                ),
                // Icon in a small raised tile.
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: PsbcSoft.canvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white, width: 1.2),
                    boxShadow: PsbcSoft.raised,
                  ),
                  child: Icon(icon, size: 19, color: PsbcSoft.primary),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: CountUpText(
                      value: count,
                      format: Fmt.count,
                      style: t.displaySmall!.copyWith(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Pill(pill, background: pillColors.$1, foreground: pillColors.$2),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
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

/// Online representative requests from the senior app: how many wait for a
/// decision or for the senior's fix, with a shortcut to the review page.
class _ProxyRequestsCard extends ConsumerWidget {
  const _ProxyRequestsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final counts = ref.watch(proxyRequestCountsProvider).value ?? const <String, int>{};
    final forReview = counts['FOR_REVIEW'] ?? 0;
    final incomplete = counts['INCOMPLETE'] ?? 0;
    return PsbcCard(
      padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: forReview > 0 ? PsbcColors.warningBg : PsbcSoft.canvas,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.how_to_reg_outlined,
                  color: forReview > 0 ? PsbcColors.warning : PsbcColors.textMuted,
                ),
              ),
              const SizedBox(width: 14),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('Online representative requests'), style: t.titleSmall),
                  const SizedBox(height: 2),
                  Text(
                    context.tr('{review} for review · {fix} waiting for the senior\'s fix', {
                      'review': Fmt.count(forReview),
                      'fix': Fmt.count(incomplete),
                    }),
                    style: t.bodySmall,
                  ),
                ],
              ),
            ],
          ),
          FilledButton.icon(
            onPressed: () => context.go('/proxies?tab=requests'),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(context.tr(forReview > 0 ? 'Review requests' : 'Open Proxy Requests')),
          ),
        ],
      ),
    );
  }
}
