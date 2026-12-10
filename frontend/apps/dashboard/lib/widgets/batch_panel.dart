import 'dart:async';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../quarters.dart';
import '../web_files.dart';

/// Drag-and-drop masterlist import, exports and recent batch jobs.
class BatchPanel extends ConsumerStatefulWidget {
  const BatchPanel({super.key});

  @override
  ConsumerState<BatchPanel> createState() => _BatchPanelState();
}

class _BatchPanelState extends ConsumerState<BatchPanel> {
  bool _dragging = false;
  bool _uploading = false;
  String? _quarter; // null = current quarter

  Future<void> _import(String name, Uint8List bytes) async {
    if (!name.toLowerCase().endsWith('.xlsx')) {
      toast(context, context.tr('Only .xlsx files can be imported.'), error: true);
      return;
    }
    setState(() => _uploading = true);
    try {
      final (job, problems) = await ref.read(apiProvider).uploadMasterlist(name, bytes);
      if (!mounted) return;
      ref.refreshData();
      toast(context, '$name uploaded. Check the import preview.');
      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => ImportPreviewDialog(job: job, problems: problems),
      );
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _choose() async {
    final file = await pickXlsx();
    if (file != null) await _import(file.name, file.bytes);
  }

  Future<void> _export(String type, String quarter) async {
    try {
      final file = await ref.read(apiProvider).export(type, quarter: quarter);
      saveFile(file);
      ref.refreshData();
      if (mounted) toast(context, context.tr('Downloaded {file}', {'file': file.name}));
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dropZone = DropTarget(
      onDragEntered: (_) => setState(() => _dragging = true),
      onDragExited: (_) => setState(() => _dragging = false),
      onDragDone: (detail) async {
        setState(() => _dragging = false);
        if (detail.files.isEmpty) return;
        final file = detail.files.first;
        await _import(file.name, await file.readAsBytes());
      },
      // Sunken well with a soft inner shadow and a light dashed edge (design screenshot).
      child: CustomPaint(
        painter: _DropWell(
          fill: _dragging ? PsbcSoft.selected : PsbcSoft.well,
          dash: _dragging ? PsbcSoft.primary : const Color(0xFFD2D6CF),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 36, 28, 30),
          child: Column(
            children: [
              SizedBox(
                width: 36,
                height: 36,
                child: _uploading
                    ? const Padding(padding: EdgeInsets.all(5), child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Icon(Icons.upload_file_outlined, color: Color(0xFF3B443F), size: 36),
              ),
              const SizedBox(height: 20),
              Text(
                context.tr(_uploading ? 'Validating rows…' : 'Drop masterlist .xlsx to import'),
                style: t.titleMedium!.copyWith(fontSize: 17, fontWeight: FontWeight.w500),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Text(
                  context.tr('Rows are validated and possible duplicates are flagged before saving'),
                  style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted, fontSize: 15, height: 1.45),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 22),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  padding: const EdgeInsets.symmetric(horizontal: 30),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  textStyle: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
                  elevation: 6,
                ),
                onPressed: _uploading ? null : _choose,
                child: Text(context.tr('Choose file')),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: PsbcSoft.primary,
                  textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                onPressed: () async {
                  try {
                    saveFile(await ref.read(apiProvider).importTemplate());
                  } catch (e) {
                    if (context.mounted) toast(context, errorText(e), error: true);
                  }
                },
                icon: const Icon(Icons.download_rounded, size: 19),
                label: Text(context.tr('Download template')),
              ),
            ],
          ),
        ),
      ),
    );

    final current = ref.watch(metaProvider).value?.currentQuarter ?? '';
    final quarters = recentQuarters(current);
    final quarter = _quarter ?? current;
    final exports = [
      _ExportTile(
        icon: Icons.file_download_outlined,
        title: context.tr('Export masterlist'),
        subtitle: context.tr('All statuses · .xlsx'),
        onTap: () => _export('masterlist', quarter),
      ),
      _ExportTile(
        icon: Icons.event_note_outlined,
        title: context.tr('Quarterly report'),
        subtitle: '$quarter payroll · .xlsx',
        onTap: () => _export('quarterly', quarter),
      ),
      _ExportTile(
        icon: Icons.receipt_long_outlined,
        title: context.tr('Liquidation report'),
        subtitle: context.tr('Disbursed vs. unclaimed · .xlsx'),
        onTap: () => _export('liquidation', quarter),
      ),
      _ExportTile(
        icon: Icons.groups_outlined,
        title: context.tr('Proxy registry'),
        subtitle: context.tr('Representatives and document status · .xlsx'),
        restricted: true,
        onTap: () async {
          if (await confirm(
            context,
            title: context.tr('Restricted export'),
            message: context.tr(
              'This file contains representative details. The download is recorded in the audit log under your staff ID.',
            ),
            confirmLabel: context.tr('Download'),
          )) {
            await _export('proxy_registry', quarter);
          }
        },
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final side = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(context.tr('Report quarter'), style: t.bodySmall),
                const SizedBox(width: 10),
                DropdownButton<String>(
                  value: quarters.contains(quarter) ? quarter : quarters.first,
                  underline: const SizedBox(),
                  items: [for (final q in quarters) DropdownMenuItem(value: q, child: Text(q))],
                  onChanged: (v) => setState(() => _quarter = v ?? _quarter),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: PsbcSoft.line),
                borderRadius: BorderRadius.circular(PsbcRadii.control),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < exports.length; i++) ...[if (i > 0) const Divider(), exports[i]],
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(context.tr('Recent batch jobs'), style: t.titleSmall),
            const SizedBox(height: 8),
            AsyncValueView<List<BatchJob>>(
              value: ref.watch(batchJobsProvider(6)),
              onRetry: () => ref.invalidate(batchJobsProvider(6)),
              compact: true,
              loading: const LoadingRows(rows: 3),
              isEmpty: (jobs) => jobs.isEmpty,
              empty: EmptyState(
                compact: true,
                icon: Icons.inbox_outlined,
                title: context.tr('No batch jobs yet'),
                message: context.tr('Imports and exports will be listed here.'),
              ),
              builder: (context, jobs) => Column(children: [for (final j in jobs) _JobRow(job: j)]),
            ),
          ],
        );
        if (c.maxWidth < 760) return Column(children: [dropZone, const SizedBox(height: 18), side]);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 4, child: dropZone),
            const SizedBox(width: 20),
            Expanded(flex: 7, child: side),
          ],
        );
      },
    );
  }
}

/// One report row: name, description and a Download action.
class _ExportTile extends StatelessWidget {
  const _ExportTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.restricted = false,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Future<void> Function() onTap;
  final bool restricted;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          Icon(icon, color: PsbcColors.textMuted, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(title, style: t.titleSmall)),
                    if (restricted) ...[const SizedBox(width: 8), const RestrictedBadge()],
                  ],
                ),
                Text(subtitle, style: t.bodySmall, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          BusyButton(label: context.tr('Download'), icon: Icons.download_rounded, outlined: true, onPressed: onTap),
        ],
      ),
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow({required this.job});
  final BatchJob job;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final flagged = (job.duplicateRows ?? 0) > 0 || (job.errorRows ?? 0) > 0;
    final (icon, bg, fg) = switch (job.status) {
      'COMPLETED' when job.type == 'EXPORT' => (
        Icons.download_done_rounded,
        PsbcColors.neutralBg,
        PsbcColors.neutralInk,
      ),
      'COMPLETED' => (Icons.check_rounded, PsbcColors.successBg, PsbcColors.success),
      'VALIDATED' => (Icons.warning_amber_rounded, PsbcColors.warningBg, PsbcColors.warning),
      'PROCESSING' => (Icons.sync_rounded, PsbcColors.blueBg, PsbcColors.blueInk),
      'FAILED' => (Icons.error_outline, PsbcColors.dangerBg, PsbcColors.danger),
      _ => (Icons.block_rounded, PsbcColors.neutralBg, PsbcColors.neutralInk),
    };
    final right = switch (job.status) {
      'VALIDATED' => context.tr('Awaiting confirmation'),
      'CANCELLED' => context.tr('Cancelled'),
      'COMPLETED' when job.type == 'EXPORT' => '${context.tr('Exported')} ${Fmt.date(job.createdAt)}',
      _ => job.summary ?? job.status,
    };
    return InkWell(
      onTap: job.type == 'IMPORT' && job.status == 'VALIDATED'
          ? () => showDialog(
              context: context,
              barrierDismissible: false,
              builder: (_) => ImportPreviewDialog(job: job, problems: null),
            )
          : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: PsbcSoft.line)),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, size: 16, color: fg),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(job.fileName, style: t.titleSmall, overflow: TextOverflow.ellipsis),
                  Text(Fmt.dateTime(job.createdAt), style: t.bodySmall!.copyWith(fontSize: 11)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                right,
                textAlign: TextAlign.right,
                style: t.bodySmall!.copyWith(
                  fontWeight: FontWeight.w600,
                  color: job.status == 'VALIDATED' || (flagged && job.status != 'COMPLETED')
                      ? PsbcColors.warning
                      : PsbcColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Validation preview of an uploaded masterlist; nothing is saved until confirmed.
class ImportPreviewDialog extends ConsumerStatefulWidget {
  const ImportPreviewDialog({super.key, required this.job, required this.problems});
  final BatchJob job;
  final List<ImportRow>? problems;

  @override
  ConsumerState<ImportPreviewDialog> createState() => _ImportPreviewDialogState();
}

class _ImportPreviewDialogState extends ConsumerState<ImportPreviewDialog> {
  late BatchJob _job = widget.job;
  List<ImportRow>? _rows;
  bool _includeDuplicates = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _rows = widget.problems;
    if (_rows == null) _loadProblems();
  }

  Future<void> _loadProblems() async {
    final errors = await ref.read(apiProvider).importBatch(_job.id, status: 'ERROR');
    final dups = await ref.read(apiProvider).importBatch(_job.id, status: 'DUPLICATE_WARNING');
    if (mounted) setState(() => _rows = [...errors.$2, ...dups.$2]..sort((a, b) => a.rowNumber.compareTo(b.rowNumber)));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _confirm() async {
    try {
      _job = await ref.read(apiProvider).confirmImport(_job.id, includeDuplicates: _includeDuplicates);
      setState(() {});
      _poll = Timer.periodic(const Duration(seconds: 1), (_) async {
        final (job, _, _) = await ref.read(apiProvider).importBatch(_job.id, status: 'NONE');
        if (!mounted) return;
        setState(() => _job = job);
        if (job.status != 'PROCESSING') {
          _poll?.cancel();
          ref.refreshData();
          notify(
            job.status == 'FAILED'
                ? 'The import of ${job.fileName} failed. See the batch details.'
                : ['Excel import finished.', if (job.summary != null) job.summary!].join(' '),
            error: job.status == 'FAILED',
          );
        }
      });
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _cancel() async {
    try {
      await ref.read(apiProvider).cancelImport(_job.id);
      ref.refreshData();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final valid = _job.validRows ?? 0, errors = _job.errorRows ?? 0, dups = _job.duplicateRows ?? 0;
    final toImport = valid + (_includeDuplicates ? dups : 0);
    final processing = _job.status == 'PROCESSING';
    final done = _job.status == 'COMPLETED' || _job.status == 'FAILED' || _job.status == 'CANCELLED';
    Widget stat(String label, int n, Color fg, Color bg) => Expanded(
      child: PsbcCard(
        color: bg,
        borderColor: null,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(Fmt.count(n), style: t.headlineSmall!.copyWith(color: fg)),
            Text(label, style: t.bodySmall!.copyWith(color: fg)),
          ],
        ),
      ),
    );
    return FormDialog(
      icon: Icons.table_view_rounded,
      title: context.tr('Import preview'),
      subtitle: '${_job.fileName} · ${Fmt.count(_job.totalRows)} ${context.tr('rows')}',
      width: 760,
      actions: done
          ? [FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Done')))]
          : processing
          ? [const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))]
          : [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Decide later'))),
              BusyButton(label: context.tr('Cancel import'), outlined: true, onPressed: _cancel),
              BusyButton(
                label: context.tr('Import {n} rows', {'n': Fmt.count(toImport)}),
                icon: Icons.check,
                onPressed: toImport == 0 ? null : _confirm,
              ),
            ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (processing || done) ...[
            InfoNotice(
              icon: done ? Icons.check_circle_outline : Icons.sync_rounded,
              title: context.tr(done ? 'Import finished' : 'Creating records…'),
              message: _job.summary,
              background: done ? PsbcColors.successBg : PsbcColors.info,
              foreground: done ? PsbcColors.success : PsbcColors.infoInk,
            ),
            if (processing) ...[const SizedBox(height: 12), const LinearProgressIndicator()],
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              stat(context.tr('Valid rows'), valid, PsbcColors.success, PsbcColors.successBg),
              const SizedBox(width: 10),
              stat(context.tr('Possible duplicates'), dups, PsbcColors.warning, PsbcColors.warningBg),
              const SizedBox(width: 10),
              stat(context.tr('Rows with errors (skipped)'), errors, PsbcColors.danger, PsbcColors.dangerBg),
            ],
          ),
          if (!processing && !done && dups > 0) ...[
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _includeDuplicates,
              onChanged: (v) => setState(() => _includeDuplicates = v ?? false),
              title: Text(context.tr('Also import the possible duplicates')),
              subtitle: Text(context.tr('They will be saved and flagged in the Review Queue for a staff decision.')),
            ),
          ],
          const SizedBox(height: 14),
          Text(context.tr('Rows that need attention'), style: t.titleSmall),
          const SizedBox(height: 8),
          if (_rows == null)
            const LoadingRows(rows: 3)
          else if (_rows!.isEmpty)
            Text(context.tr('Every row passed validation.'), style: t.bodySmall)
          else
            PsbcTable(
              columns: [
                PsbcColumn(context.tr('Row'), flex: 1),
                PsbcColumn(context.tr('Name'), flex: 4),
                PsbcColumn(context.tr('Issue'), flex: 8),
              ],
              rowColors: [
                for (final r in _rows!) r.status == 'ERROR' ? const Color(0xFFFFF7F7) : const Color(0xFFFFFBEB),
              ],
              rows: [
                for (final r in _rows!)
                  [
                    Text('${r.rowNumber}', style: t.bodySmall),
                    Text('${r.values['last_name'] ?? ''}, ${r.values['first_name'] ?? ''}', style: t.bodyMedium),
                    Text(
                      r.messages.join(' '),
                      style: t.bodySmall!.copyWith(color: r.status == 'ERROR' ? PsbcColors.danger : PsbcColors.warning),
                    ),
                  ],
              ],
            ),
        ],
      ),
    );
  }
}

/// Sunken drop zone: well fill, soft inner shadow along the edge, white lower
/// highlight and a light dashed border.
class _DropWell extends CustomPainter {
  _DropWell({required this.fill, required this.dash});
  final Color fill;
  final Color dash;

  static const _radius = Radius.circular(PsbcRadii.card + 2);

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, _radius);
    canvas.drawRRect(rrect, Paint()..color = fill);

    // Inner shadow: blurred strokes clipped to the well (dark top-left, light bottom-right).
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRRect(
      rrect.shift(const Offset(3, 4)).inflate(6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..color = const Color(0x267C887F)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    canvas.drawRRect(
      rrect.shift(const Offset(-3, -4)).inflate(6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..color = const Color(0x99FFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.restore();

    // Dashed edge, drawn just inside the well.
    final paint = Paint()
      ..color = dash
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final metric in (Path()..addRRect(rrect.deflate(1.5))).computeMetrics()) {
      for (double d = 0; d < metric.length; d += 11) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DropWell old) => old.fill != fill || old.dash != dash;
}
