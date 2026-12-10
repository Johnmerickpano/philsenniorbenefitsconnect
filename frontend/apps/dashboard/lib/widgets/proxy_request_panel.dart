import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../web_files.dart';
import 'proxy_panel.dart' show proxyDocuments;

/// One online representative request in the list. Tapping opens the review.
class ProxyRequestCard extends StatelessWidget {
  const ProxyRequestCard({super.key, required this.request});
  final ProxyRequest request;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = request;
    Widget labeled(String label, List<Widget> lines) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr(label).toUpperCase(),
          style: t.labelSmall!.copyWith(fontWeight: FontWeight.w700, letterSpacing: 1.1, fontSize: 11),
        ),
        const SizedBox(height: 6),
        ...lines,
      ],
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showProxyRequestReview(context, r.id),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PsbcSoft.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    r.referenceNo,
                    style: t.titleSmall!.copyWith(fontFeatures: PsbcTextStyles.idFeatures),
                  ),
                  sourceChip(context, r.source),
                  requestStatusPill(context, r.status),
                  if (r.resubmitted && r.status == 'FOR_REVIEW')
                    Pill(context.tr('Resent'), background: PsbcColors.info, foreground: PsbcColors.infoInk),
                  if (r.homeVisit)
                    Pill(
                      context.tr('Home visit'),
                      background: PsbcColors.neutralBg,
                      foreground: PsbcColors.neutralInk,
                      icon: Icons.home_outlined,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, c) {
                  final senior = labeled('Senior citizen', [
                    Text(r.beneficiaryName, style: t.titleSmall, overflow: TextOverflow.ellipsis),
                    Text(
                      [r.oscaId, r.barangayName, conditionLabel(context, r.condition)]
                          .where((s) => s.isNotEmpty)
                          .join(' · '),
                      style: t.bodySmall,
                    ),
                  ]);
                  final rep = labeled('Representative', [
                    Text(r.repName, style: t.titleSmall, overflow: TextOverflow.ellipsis),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(relationshipLabel(context, r.relationship), style: t.bodySmall),
                        if (!isSecondDegree(r.relationship)) relationshipFlag(context),
                      ],
                    ),
                  ]);
                  final when = labeled(r.status == 'FOR_REVIEW' ? 'Last activity' : 'Updated', [
                    Text(Fmt.dateTime(r.updatedAt), style: t.bodySmall),
                  ]);
                  if (c.maxWidth < 560) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [senior, const SizedBox(height: 10), rep, const SizedBox(height: 10), when],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 4, child: senior),
                      const SizedBox(width: 16),
                      Expanded(flex: 4, child: rep),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: when),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the review panel of one request (also used by the bell link).
Future<void> showProxyRequestReview(BuildContext context, String id) =>
    showDialog(context: context, builder: (_) => ProxyRequestReview(id: id));

/// Review panel: the senior, the request, the automatic checks, the timeline and
/// the three decisions. Opening it is audit-logged on the server.
class ProxyRequestReview extends ConsumerStatefulWidget {
  const ProxyRequestReview({super.key, required this.id});
  final String id;

  @override
  ConsumerState<ProxyRequestReview> createState() => _ProxyRequestReviewState();
}

class _ProxyRequestReviewState extends ConsumerState<ProxyRequestReview> {
  Future<void> _decide(ProxyRequestDetail d, String decision) async {
    String note = '';
    if (decision == 'VERIFIED') {
      if (!await confirm(
        context,
        title: context.tr('Verify this request?'),
        message: context.tr(
          'The representative is registered, and the senior app tells them to bring the original documents to the OSCA office (or staff check them on the home visit).',
        ),
        confirmLabel: context.tr('Verify'),
      )) {
        return;
      }
    } else {
      final entered = await _askNote(context, decision);
      if (entered == null) return;
      note = entered;
    }
    if (!mounted) return;
    try {
      await ref.read(apiProvider).decideProxyRequest(d.request.id, decision, note: note);
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(
        context,
        context.tr(switch (decision) {
          'VERIFIED' => 'Request verified. The representative now waits for the document check.',
          'INCOMPLETE' => 'Request marked incomplete. The senior sees your note in the app.',
          _ => 'Request denied.',
        }),
      );
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
      ref.invalidate(proxyRequestDetailProvider(widget.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(proxyRequestDetailProvider(widget.id));
    final d = value.value;
    return FormDialog(
      icon: Icons.how_to_reg_outlined,
      title: context.tr('Representative request'),
      subtitle: d == null ? null : '${d.request.referenceNo} · ${d.request.beneficiaryName}',
      width: 780,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CLOSE'))),
        if (d != null && d.canDecide) ...[
          BusyButton(label: context.tr('Deny'), outlined: true, onPressed: () => _decide(d, 'DENIED')),
          BusyButton(label: context.tr('Incomplete'), outlined: true, onPressed: () => _decide(d, 'INCOMPLETE')),
          BusyButton(
            label: context.tr('Verify'),
            icon: Icons.check,
            onPressed: d.canVerify ? () => _decide(d, 'VERIFIED') : null,
          ),
        ],
      ],
      child: AsyncValueView<ProxyRequestDetail>(
        value: value,
        compact: true,
        onRetry: () => ref.invalidate(proxyRequestDetailProvider(widget.id)),
        loading: const LoadingRows(rows: 8),
        builder: (context, d) => _ReviewBody(detail: d),
      ),
    );
  }
}

/// Asks for the note of an Incomplete or Denied decision (required).
Future<String?> _askNote(BuildContext context, String decision) {
  final controller = TextEditingController();
  final incomplete = decision == 'INCOMPLETE';
  String? error;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => FormDialog(
        title: context.tr(incomplete ? 'Mark as incomplete' : 'Deny the request'),
        subtitle: context.tr(
          incomplete
              ? 'The senior sees this note in the app and can fix and resend the request.'
              : 'The senior sees this reason in the app. A denied request cannot be resent.',
        ),
        width: 520,
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
          FilledButton(
            onPressed: () {
              final note = controller.text.trim();
              if (note.isEmpty) {
                setState(() => error = context.tr(incomplete ? 'Write what is missing or wrong.' : 'Write the reason.'));
                return;
              }
              Navigator.pop(context, note);
            },
            child: Text(context.tr(incomplete ? 'Mark incomplete' : 'Deny')),
          ),
        ],
        child: FormText(
          label: context.tr(incomplete ? 'What needs to be fixed' : 'Reason for denial'),
          controller: controller,
          maxLines: 4,
          required: true,
          autofocus: true,
          error: error,
        ),
      ),
    ),
  );
}

class _ReviewBody extends StatelessWidget {
  const _ReviewBody({required this.detail});
  final ProxyRequestDetail detail;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final r = detail.request;
    final s = detail.senior;
    Widget fact(String label, Widget value) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 150, child: Text(context.tr(label), style: t.bodySmall)),
          Expanded(child: value),
        ],
      ),
    );
    Widget text(String? v) => Text(v == null || v.isEmpty ? '—' : v, style: t.bodyMedium);
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Text(context.tr(label), style: t.titleSmall),
    );

    final seniorFacts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('Senior citizen'),
        fact('Name', text(s.displayName)),
        fact('OSCA ID', text(s.oscaId)),
        fact('Barangay', text(s.barangayName)),
        fact('Birth date · age', text([Fmt.isoDate(s.birthDate), if (s.age != null) '${s.age}'].join(' · '))),
        fact(
          'Record status',
          Align(alignment: Alignment.centerLeft, child: StatusPill(status: detail.recordStatus)),
        ),
      ],
    );
    final requestFacts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('Request'),
        fact(
          'Status',
          Wrap(spacing: 6, runSpacing: 6, children: [requestStatusPill(context, r.status), sourceChip(context, r.source)]),
        ),
        fact('Submitted', text(Fmt.dateTime(r.submittedAt))),
        fact(
          'Condition',
          text(
            [
              conditionLabel(context, r.condition),
              if (r.conditionDetails.isNotEmpty) r.conditionDetails,
            ].join(': '),
          ),
        ),
        fact('Home visit', text(context.tr(r.homeVisit ? 'Needed' : 'Not needed'))),
        fact('Representative', text(r.repName)),
        fact(
          'Relationship',
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(relationshipLabel(context, r.relationship), style: t.bodyMedium),
              if (!isSecondDegree(r.relationship)) relationshipFlag(context),
            ],
          ),
        ),
        fact('Mobile number', text(r.repMobile)),
        fact('Valid ID', text('${r.idType} · ${r.idMasked}')),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoNotice(
          icon: Icons.visibility_outlined,
          title: context.tr('This view was recorded in the audit log'),
          message: context.tr('Only the last 4 characters of the representative\'s ID number are stored.'),
          background: PsbcColors.dangerBg,
          foreground: PsbcColors.danger,
        ),
        LayoutBuilder(
          builder: (context, c) => c.maxWidth < 620
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [seniorFacts, requestFacts])
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: seniorFacts),
                    const SizedBox(width: 24),
                    Expanded(child: requestFacts),
                  ],
                ),
        ),
        if (r.staffNote.isNotEmpty && r.status != 'FOR_REVIEW') ...[
          const SizedBox(height: 8),
          InfoNotice(
            icon: Icons.sticky_note_2_outlined,
            title: context.tr(r.status == 'DENIED' ? 'Reason for denial' : 'Staff note'),
            message: '${r.staffNote}${r.decidedByName.isEmpty ? '' : ' · ${r.decidedByName}'}',
            background: PsbcColors.warningBg,
            foreground: PsbcColors.warning,
          ),
        ],
        if (r.source == 'APP') ...[
          heading('Uploaded documents'),
          _FilesSection(detail: detail),
        ],
        if (detail.canDecide) ...[
          heading('Automatic checks'),
          for (final check in detail.checks) _CheckRow(check: check),
          if (!detail.canVerify)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                context.tr('Verify is not available until the red checks are resolved.'),
                style: t.bodySmall!.copyWith(color: PsbcColors.danger, fontWeight: FontWeight.w600),
              ),
            ),
        ],
        if (detail.representativeStage != null) ...[
          const SizedBox(height: 12),
          InfoNotice(
            icon: Icons.fact_check_outlined,
            title: context.tr(switch (detail.representativeStage) {
              'ACTIVE' => 'Representative is active: every document is verified.',
              'DOCUMENTS_CHECKING' => 'Documents are being checked at the office.',
              'REVOKED' => 'This representative was revoked.',
              _ => 'Waiting for the documents at the OSCA office.',
            }),
            message: context.tr('The document check is done in Proxy & Bedridden.'),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                context.go('/proxies');
              },
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text(context.tr('Open Proxy & Bedridden')),
            ),
          ),
        ],
        heading('History'),
        _Timeline(events: detail.timeline),
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.check});
  final ProxyCheck check;

  @override
  Widget build(BuildContext context) {
    final (icon, color, bg) = switch (check.level) {
      'OK' => (Icons.check_circle_rounded, PsbcColors.success, PsbcColors.successBg),
      'WARN' => (Icons.warning_amber_rounded, PsbcColors.warning, PsbcColors.warningBg),
      _ => (Icons.block_rounded, PsbcColors.danger, PsbcColors.dangerBg),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(check.message, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: PsbcColors.text))),
        ],
      ),
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.events});
  final List<ProxyEvent> events;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (events.isEmpty) return Text(context.tr('No history yet.'), style: t.bodySmall);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in events.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(top: 4),
                        decoration: BoxDecoration(color: _color(e.type), shape: BoxShape.circle),
                      ),
                      if (i < events.length - 1) Expanded(child: Container(width: 2, color: PsbcSoft.line)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.tr(eventLabel(e.type)), style: t.titleSmall!.copyWith(fontSize: 13.5)),
                        Text(
                          [Fmt.dateTime(e.at), if (e.actorName.isNotEmpty) e.actorName].join(' · '),
                          style: t.bodySmall,
                        ),
                        if (e.note.isNotEmpty) ...[const SizedBox(height: 2), Text(e.note, style: t.bodyMedium)],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  static Color _color(String type) => switch (type) {
    'VERIFIED' || 'WALK_IN_REGISTERED' => PsbcColors.success,
    'MARKED_INCOMPLETE' => PsbcColors.warning,
    'DENIED' => PsbcColors.danger,
    _ => PsbcSoft.primary,
  };
}

/// Timeline label of a request event.
String eventLabel(String type) => switch (type) {
  'SUBMITTED' => 'Submitted from the app',
  'RESUBMITTED' => 'Fixed and resent',
  'MARKED_INCOMPLETE' => 'Marked incomplete',
  'VERIFIED' => 'Verified',
  'DENIED' => 'Denied',
  'WALK_IN_REGISTERED' => 'Registered at the OSCA office (walk-in)',
  _ => type,
};

/// The documents uploaded from the senior app, grouped by OSCA's 8
/// requirements, with View and Accept / Reject for each file.
class _FilesSection extends ConsumerStatefulWidget {
  const _FilesSection({required this.detail});
  final ProxyRequestDetail detail;

  @override
  ConsumerState<_FilesSection> createState() => _FilesSectionState();
}

class _FilesSectionState extends ConsumerState<_FilesSection> {
  String? _busy;

  String get _requestId => widget.detail.request.id;

  Future<void> _open(ProxyFile f) async {
    setState(() => _busy = f.id);
    try {
      final file = await ref.read(apiProvider).proxyRequestFile(_requestId, f.id);
      if (!mounted) return;
      if (f.isImage) {
        await showDialog<void>(
          context: context,
          builder: (context) => Dialog(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(f.fileName),
                  trailing: IconButton(
                    tooltip: context.tr('Close'),
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                Flexible(child: InteractiveViewer(child: Image.memory(file.bytes, fit: BoxFit.contain))),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      } else {
        saveFile(DownloadedFile(f.fileName, file.bytes), type: f.contentType);
      }
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _review(ProxyFile f, String review) async {
    var note = '';
    if (review == 'REJECTED') {
      final entered = await _askFileNote(context, f.fileName);
      if (entered == null) return;
      note = entered;
    }
    setState(() => _busy = f.id);
    try {
      await ref.read(apiProvider).reviewProxyRequestFile(_requestId, f.id, review, note: note);
      ref.invalidate(proxyRequestDetailProvider(_requestId));
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final files = widget.detail.files;
    final canReview = widget.detail.canDecide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.tr(
            'Check each file against OSCA\'s 8 requirements. The originals are still brought to the office after Verify.',
          ),
          style: t.bodySmall,
        ),
        const SizedBox(height: 8),
        for (final (i, doc) in proxyDocuments.indexed) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              '${i + 1}. ${context.tr(doc.label)}',
              style: t.labelLarge,
            ),
          ),
          if (files.every((f) => f.docKey != doc.key))
            Text(
              context.tr(doc.optional && doc.key == 'doc_barangay' ? 'Not uploaded (only if required).' : 'Not uploaded yet.'),
              style: t.bodySmall!.copyWith(
                color: doc.key == 'doc_barangay' ? PsbcColors.textSubtle : PsbcColors.danger,
              ),
            ),
          for (final f in files.where((f) => f.docKey == doc.key))
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: switch (f.review) {
                  'ACCEPTED' => PsbcColors.successBg,
                  'REJECTED' => PsbcColors.dangerBg,
                  _ => PsbcColors.attentionBg,
                },
                borderRadius: BorderRadius.circular(PsbcRadii.md),
              ),
              child: Row(
                children: [
                  Icon(f.isImage ? Icons.image_outlined : Icons.description_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(f.fileName, style: t.bodyMedium, overflow: TextOverflow.ellipsis),
                        Text(
                          [
                            '${(f.size / 1024).ceil()} KB',
                            Fmt.dateTime(f.uploadedAt),
                            context.tr(switch (f.review) {
                              'ACCEPTED' => 'Accepted',
                              'REJECTED' => 'Rejected',
                              _ => 'Waiting for review',
                            }),
                            if (f.reviewedByName.isNotEmpty) f.reviewedByName,
                          ].join(' · '),
                          style: t.bodySmall,
                        ),
                        if (f.reviewNote.isNotEmpty) Text(f.reviewNote, style: t.bodySmall),
                      ],
                    ),
                  ),
                  if (_busy == f.id)
                    const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  else ...[
                    TextButton(
                      onPressed: () => _open(f),
                      child: Text(context.tr(f.isImage ? 'View' : 'Download')),
                    ),
                    if (canReview && f.review != 'ACCEPTED')
                      TextButton(onPressed: () => _review(f, 'ACCEPTED'), child: Text(context.tr('Accept'))),
                    if (canReview && f.review != 'REJECTED')
                      TextButton(
                        onPressed: () => _review(f, 'REJECTED'),
                        style: TextButton.styleFrom(foregroundColor: PsbcColors.danger),
                        child: Text(context.tr('Reject')),
                      ),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// Asks why a file is rejected (the senior reads it in the app).
Future<String?> _askFileNote(BuildContext context, String fileName) {
  final controller = TextEditingController();
  String? error;
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => FormDialog(
        title: context.tr('Reject this file'),
        subtitle: fileName,
        width: 480,
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
          FilledButton(
            onPressed: () {
              final note = controller.text.trim();
              if (note.isEmpty) {
                setState(() => error = context.tr('Write what is wrong with the file.'));
                return;
              }
              Navigator.pop(context, note);
            },
            child: Text(context.tr('Reject')),
          ),
        ],
        child: FormText(
          label: context.tr('What is wrong (the senior sees this)'),
          controller: controller,
          maxLines: 3,
          required: true,
          autofocus: true,
          error: error,
        ),
      ),
    ),
  );
}
