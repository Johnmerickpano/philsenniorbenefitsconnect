import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

String evidenceLabel(BuildContext context, String key) => context.tr(switch (key) {
  'PSA_DEATH_CERTIFICATE' => 'PSA death certificate',
  'BARANGAY_REPORT' => 'Barangay report',
  'TRANSFER_CERTIFICATE' => 'Transfer certificate',
  _ => key.replaceAll('_', ' ').toLowerCase(),
});

/// "Flagged records" list. [compact] is the dashboard card version.
class ReviewPanel extends ConsumerWidget {
  const ReviewPanel({super.key, this.compact = false, this.type});
  final bool compact;
  final String? type;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncValueView<(List<ReviewFlag>, int)>(
    value: ref.watch(flagsProvider((type: type, limit: compact ? 3 : null))),
    onRetry: () => ref.invalidate(flagsProvider),
    compact: compact,
    isEmpty: (r) => r.$1.isEmpty,
    empty: EmptyState(
      compact: compact,
      icon: Icons.task_alt_rounded,
      title: context.tr('No flagged records'),
      message: context.tr(
        'Possible duplicates, deceased reports and status changes that need approval will appear here.',
      ),
    ),
    builder: (context, result) {
      final flags = result.$1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < flags.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            compact && i >= 2 ? _CompactFlag(flag: flags[i]) : FlagCard(flag: flags[i]),
          ],
        ],
      );
    },
  );
}

class _CompactFlag extends StatelessWidget {
  const _CompactFlag({required this.flag});
  final ReviewFlag flag;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: PsbcSoft.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(flag.beneficiary?.displayName ?? '—', style: t.titleSmall),
                Text(flag.reason ?? flag.type, style: t.bodySmall),
              ],
            ),
          ),
          TextButton(onPressed: () => context.go('/review'), child: Text(context.tr('Review'))),
        ],
      ),
    );
  }
}

/// One flagged item with its actions.
class FlagCard extends StatelessWidget {
  const FlagCard({super.key, required this.flag});
  final ReviewFlag flag;

  @override
  Widget build(BuildContext context) => switch (flag.type) {
    'POSSIBLE_DUPLICATE' => _DuplicateCard(flag: flag),
    'DECEASED_VERIFICATION' => _VerificationCard(flag: flag, deceased: true),
    _ => _VerificationCard(flag: flag, deceased: false),
  };
}

/// Frame of a flagged item: one bordered box with a coloured left accent
/// (amber = needs review, red = deceased report, gray = status change).
class _FlagFrame extends StatelessWidget {
  const _FlagFrame({required this.accent, required this.heading, required this.children});
  final Color accent;
  final Widget heading;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: PsbcSoft.canvas,
      borderRadius: BorderRadius.circular(PsbcRadii.card),
      border: Border.all(color: Colors.white, width: 1.2),
      boxShadow: PsbcSoft.card,
    ),
    child: Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: accent, width: 3)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [heading, ...children]),
    ),
  );
}

Widget _flagHeading(BuildContext context, String text, Color color, {String? trailing}) => Row(
  children: [
    Expanded(
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium!.copyWith(fontWeight: FontWeight.w600, color: color),
      ),
    ),
    if (trailing != null) Text(trailing, style: Theme.of(context).textTheme.labelSmall),
  ],
);

class _DuplicateCard extends ConsumerWidget {
  const _DuplicateCard({required this.flag});
  final ReviewFlag flag;

  Future<void> _notDuplicate(BuildContext context, WidgetRef ref) async {
    if (!await confirm(
      context,
      title: context.tr('Not a duplicate?'),
      message: context.tr('Both records stay active and this pair will not be flagged again.'),
      confirmLabel: context.tr('Not a duplicate'),
    )) {
      return;
    }
    try {
      await ref.read(apiProvider).decide(flag.id, 'NOT_DUPLICATE');
      ref.refreshData();
      if (context.mounted) toast(context, context.tr('Marked as not a duplicate.'));
    } catch (e) {
      if (context.mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    // Design (ui.pdf): amber strip, RECORD A | RECORD B side by side, actions in a footer.
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: PsbcSoft.canvas,
        borderRadius: BorderRadius.circular(PsbcRadii.card),
        border: Border.all(color: Colors.white, width: 1.2),
        boxShadow: PsbcSoft.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: const BoxDecoration(
              color: Color(0xFFFAF0D9),
              border: Border(bottom: BorderSide(color: PsbcSoft.line)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded, size: 19, color: Color(0xFF8A5A0B)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Possible duplicate · ${flag.matchScore ?? '?'}% match',
                    style: t.labelLarge!.copyWith(color: const Color(0xFF8A5A0B), fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  Fmt.date(flag.raisedAt),
                  style: t.labelLarge!.copyWith(color: const Color(0xFF8A5A0B), fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _pairRecord(context, 'Record A', flag.beneficiary)),
                const VerticalDivider(width: 1, thickness: 1, color: PsbcSoft.line),
                Expanded(child: _pairRecord(context, 'Record B', flag.related)),
              ],
            ),
          ),
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: PsbcSoft.line)),
            ),
            padding: const EdgeInsets.all(20),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => _CompareDialog(flag: flag),
                  ),
                  child: Text(context.tr('Compare & merge')),
                ),
                OutlinedButton(
                  onPressed: () => _notDuplicate(context, ref),
                  child: Text(context.tr('Not a duplicate')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One side of a duplicate pair: label, name, OSCA ID, and the matching details in a mint box.
Widget _pairRecord(BuildContext context, String label, RecordSummary? r) {
  final t = Theme.of(context).textTheme;
  return Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr(label).toUpperCase(),
          style: t.labelSmall!.copyWith(fontWeight: FontWeight.w600, letterSpacing: 1.0, fontSize: 12),
        ),
        const SizedBox(height: 14),
        Text(
          r?.displayName ?? context.tr('Record unavailable'),
          style: t.titleMedium!.copyWith(fontWeight: FontWeight.w500, fontSize: 16.5),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(r?.oscaId ?? '—', style: PsbcTextStyles.id(context, color: const Color(0xFF8A5A0B))),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          decoration: BoxDecoration(color: const Color(0xFFE6ECE9), borderRadius: BorderRadius.circular(PsbcRadii.control)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                ['Born ${Fmt.isoDate(r?.birthDate)}', if (r?.barangayName != null) r!.barangayName!].join(' · '),
                style: t.bodyMedium,
              ),
              const SizedBox(height: 2),
              const Icon(Icons.check_rounded, size: 18, color: PsbcSoft.primary),
            ],
          ),
        ),
      ],
    ),
  );
}

class _VerificationCard extends ConsumerWidget {
  const _VerificationCard({required this.flag, required this.deceased});
  final ReviewFlag flag;
  final bool deceased;

  Future<void> _hold(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(apiProvider).holdPayout(flag.id, !flag.holdPayout);
      ref.refreshData();
      if (context.mounted) {
        toast(
          context,
          context.tr(flag.holdPayout ? 'Payout hold released.' : 'Payout is on hold until this is resolved.'),
        );
      }
    } catch (e) {
      if (context.mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final b = flag.beneficiary;
    final title = deceased
        ? context.tr('Deceased verification')
        : '${context.tr('Status change')} · ${statusLabel(context, flag.pendingStatus ?? '')}';
    return _FlagFrame(
      accent: deceased ? PsbcColors.danger : PsbcSoft.selectedBorder,
      heading: _flagHeading(
        context,
        title,
        deceased ? PsbcColors.danger : PsbcColors.textMuted,
        trailing: Fmt.date(flag.raisedAt),
      ),
      children: [
        const SizedBox(height: 8),
        Text(b?.displayName ?? '—', style: t.titleSmall),
        if (flag.reportedBy != null) Text('${context.tr('Reported by')} ${flag.reportedBy}', style: t.bodySmall),
        if (flag.reason != null && flag.reason!.isNotEmpty) Text(flag.reason!, style: t.bodySmall),
        if (flag.evidence.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final e in flag.evidence.entries)
                _EvidenceChip(label: evidenceLabel(context, e.key), status: e.value),
            ],
          ),
        ],
        if (flag.holdPayout) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Pill(
              context.tr('Payout on hold'),
              background: PsbcColors.dangerBg,
              foreground: PsbcColors.danger,
              icon: Icons.pause_circle_outline,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: () => showDialog(
                context: context,
                builder: (_) => _DocumentsDialog(flag: flag),
              ),
              child: Text(context.tr(deceased ? 'Review documents' : 'Review')),
            ),
            OutlinedButton(
              onPressed: () => _hold(context, ref),
              child: Text(context.tr(flag.holdPayout ? 'Release hold' : 'Hold payout')),
            ),
          ],
        ),
      ],
    );
  }
}

class _EvidenceChip extends StatelessWidget {
  const _EvidenceChip({required this.label, required this.status});
  final String label;
  final String status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (status) {
      'VERIFIED' => (PsbcSoft.canvas, PsbcColors.success, Icons.check_rounded),
      'SUBMITTED' => (PsbcSoft.canvas, PsbcColors.warning, Icons.schedule_rounded),
      _ => (PsbcColors.dangerBg, PsbcColors.danger, Icons.close_rounded),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PsbcSoft.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: fg),
          ),
        ],
      ),
    );
  }
}

/// Side-by-side comparison; keep one record, archive the other.
class _CompareDialog extends ConsumerStatefulWidget {
  const _CompareDialog({required this.flag});
  final ReviewFlag flag;

  @override
  ConsumerState<_CompareDialog> createState() => _CompareDialogState();
}

class _CompareDialogState extends ConsumerState<_CompareDialog> {
  late String? _keep = widget.flag.beneficiary?.id;
  final _remarks = TextEditingController();

  Future<void> _decide(String action) async {
    try {
      await ref
          .read(apiProvider)
          .decide(widget.flag.id, action, keepId: action == 'MERGE' ? _keep : null, remarks: _remarks.text);
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(
        context,
        context.tr(action == 'MERGE' ? 'Records merged. The duplicate was archived.' : 'Marked as not a duplicate.'),
      );
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.flag.beneficiary;
    final b = widget.flag.related;
    final t = Theme.of(context).textTheme;
    final fields = <(String, String? Function(RecordSummary))>[
      ('OSCA ID', (r) => r.oscaId),
      ('Last name', (r) => r.lastName),
      ('First name', (r) => r.firstName),
      ('Middle name', (r) => r.middleName),
      ('Suffix', (r) => r.suffix),
      ('Birth date', (r) => Fmt.isoDate(r.birthDate)),
      ('Sex', (r) => r.sex),
      ('Civil status', (r) => r.civilStatus),
      ('Barangay', (r) => r.barangayName),
      ('NCSC registration no.', (r) => r.ncscRegNo),
      ('Status', (r) => statusLabel(context, r.status)),
      ('Last claim', (r) => r.lastClaimAt == null ? null : Fmt.date(r.lastClaimAt)),
      ('Registered', (r) => Fmt.date(r.createdAt)),
    ];
    Widget header(RecordSummary? r) => r == null
        ? Text(context.tr('Record unavailable'))
        : RadioListTile<String>(
            contentPadding: EdgeInsets.zero,
            value: r.id,
            title: Text(context.tr('Keep this record'), style: t.titleSmall),
            subtitle: Text(r.displayName),
          );
    return FormDialog(
      icon: Icons.compare_arrows_rounded,
      title: context.tr('Compare & merge'),
      subtitle: context.tr('{score}% match. Keep the correct record; the other is archived as merged.', {
        'score': widget.flag.matchScore ?? '?',
      }),
      width: 760,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
        BusyButton(label: context.tr('Not a duplicate'), outlined: true, onPressed: () => _decide('NOT_DUPLICATE')),
        BusyButton(
          label: context.tr('Merge records'),
          icon: Icons.merge_type_rounded,
          onPressed: a == null || b == null || _keep == null ? null : () => _decide('MERGE'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RadioGroup<String>(
            groupValue: _keep,
            onChanged: (v) => setState(() => _keep = v),
            child: Row(
              children: [
                const SizedBox(width: 170),
                Expanded(child: header(a)),
                const SizedBox(width: 12),
                Expanded(child: header(b)),
              ],
            ),
          ),
          const Divider(),
          for (final (label, value) in fields)
            Builder(
              builder: (context) {
                final va = a == null ? null : value(a);
                final vb = b == null ? null : value(b);
                final differs = (va ?? '') != (vb ?? '');
                return Container(
                  color: differs ? PsbcColors.warningBg.withValues(alpha: 0.6) : null,
                  padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
                  child: Row(
                    children: [
                      SizedBox(width: 164, child: Text(context.tr(label), style: t.bodySmall)),
                      Expanded(
                        child: Text(
                          va ?? '—',
                          style: t.bodyMedium!.copyWith(fontWeight: differs ? FontWeight.w700 : null),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          vb ?? '—',
                          style: t.bodyMedium!.copyWith(fontWeight: differs ? FontWeight.w700 : null),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 14),
          FormText(label: context.tr('Remarks'), controller: _remarks, hint: context.tr('How was this confirmed?')),
        ],
      ),
    );
  }
}

/// Evidence checklist with approve / reject for status changes.
class _DocumentsDialog extends ConsumerStatefulWidget {
  const _DocumentsDialog({required this.flag});
  final ReviewFlag flag;

  @override
  ConsumerState<_DocumentsDialog> createState() => _DocumentsDialogState();
}

class _DocumentsDialogState extends ConsumerState<_DocumentsDialog> {
  late final Map<String, String> _evidence = {...widget.flag.evidence};
  final _remarks = TextEditingController();

  Future<void> _decide(String action) async {
    try {
      if (_evidence.isNotEmpty && _evidence.toString() != widget.flag.evidence.toString()) {
        await ref.read(apiProvider).setEvidence(widget.flag.id, _evidence);
      }
      await ref.read(apiProvider).decide(widget.flag.id, action, remarks: _remarks.text);
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(
        context,
        context.tr(
          action == 'APPROVE' ? 'Approved. The status change was applied.' : 'Rejected. The record was not changed.',
        ),
      );
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _saveDocs() async {
    try {
      await ref.read(apiProvider).setEvidence(widget.flag.id, _evidence);
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(context, context.tr('Document checklist saved.'));
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = widget.flag;
    final allVerified = _evidence.values.every((v) => v == 'VERIFIED');
    return FormDialog(
      icon: Icons.fact_check_outlined,
      title: context.tr('Review documents'),
      subtitle: '${f.beneficiary?.displayName ?? ''} → ${statusLabel(context, f.pendingStatus ?? '')}',
      width: 600,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
        if (_evidence.isNotEmpty) BusyButton(label: context.tr('Save checklist'), outlined: true, onPressed: _saveDocs),
        BusyButton(label: context.tr('Reject'), outlined: true, onPressed: () => _decide('REJECT')),
        BusyButton(label: context.tr('Approve change'), icon: Icons.check, onPressed: () => _decide('APPROVE')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (f.reason != null) ...[Text(f.reason!, style: t.bodyMedium), const SizedBox(height: 12)],
          for (final key in _evidence.keys) ...[
            Text(evidenceLabel(context, key), style: t.titleSmall),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'MISSING',
                  label: Text(context.tr('Missing')),
                  icon: const Icon(Icons.close, size: 16),
                ),
                ButtonSegment(
                  value: 'SUBMITTED',
                  label: Text(context.tr('Submitted')),
                  icon: const Icon(Icons.schedule, size: 16),
                ),
                ButtonSegment(
                  value: 'VERIFIED',
                  label: Text(context.tr('Verified')),
                  icon: const Icon(Icons.check, size: 16),
                ),
              ],
              selected: {_evidence[key]!},
              onSelectionChanged: (s) => setState(() => _evidence[key] = s.first),
            ),
            const SizedBox(height: 14),
          ],
          if (_evidence.isNotEmpty && !allVerified)
            InfoNotice(
              icon: Icons.info_outline,
              title: context.tr('Not all documents are verified'),
              message: context.tr('You can still decide, but OSCA policy normally requires verified documents.'),
              background: PsbcColors.warningBg,
              foreground: PsbcColors.warning,
            ),
          const SizedBox(height: 12),
          FormText(label: context.tr('Remarks'), controller: _remarks, maxLines: 2),
        ],
      ),
    );
  }
}
