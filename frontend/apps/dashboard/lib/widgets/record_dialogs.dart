import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

/// Add (detail == null) or edit a beneficiary record.
Future<void> showRecordForm(BuildContext context, {RecordDetail? detail}) => showDialog(
  context: context,
  builder: (_) => _RecordForm(detail: detail),
);

class _RecordForm extends ConsumerStatefulWidget {
  const _RecordForm({this.detail});
  final RecordDetail? detail;

  @override
  ConsumerState<_RecordForm> createState() => _RecordFormState();
}

class _RecordFormState extends ConsumerState<_RecordForm> {
  late final r = widget.detail?.record;
  late final _osca = TextEditingController(text: r?.oscaId);
  late final _last = TextEditingController(text: r?.lastName);
  late final _first = TextEditingController(text: r?.firstName);
  late final _middle = TextEditingController(text: r?.middleName);
  late final _suffix = TextEditingController(text: r?.suffix);
  late final _birth = TextEditingController(text: r?.birthDate);
  late final _ncsc = TextEditingController(text: r?.ncscRegNo);
  late String? _sex = r?.sex;
  late String? _civil = r?.civilStatus;
  late String? _barangay = widget.detail?.barangayCode;
  String _status = 'ACTIVE';
  Map<String, String> _errors = {};
  String? _error;

  bool get _editing => widget.detail != null;

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(_birth.text) ?? DateTime(now.year - 65);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 130),
      lastDate: DateTime(now.year - 60, now.month, now.day),
      initialDatePickerMode: DatePickerMode.year,
      helpText: context.tr('Birth date'),
    );
    if (picked != null) {
      _birth.text = '${picked.year}-${'${picked.month}'.padLeft(2, '0')}-${'${picked.day}'.padLeft(2, '0')}';
    }
  }

  Future<void> _save() async {
    final form = <String, Object?>{
      'osca_id': _osca.text,
      'last_name': _last.text,
      'first_name': _first.text,
      'middle_name': _middle.text,
      'suffix': _suffix.text,
      'birth_date': _birth.text.trim(),
      'sex': _sex ?? '',
      'civil_status': _civil ?? '',
      'barangay_code': _barangay ?? '',
      'ncsc_reg_no': _ncsc.text,
      if (_editing) 'expected_version': widget.detail!.rowVersion,
      if (!_editing) 'status': _status,
    };
    final api = ref.read(apiProvider);
    try {
      final result = _editing ? await api.updateRecord(widget.detail!.record.id, form) : await api.createRecord(form);
      if (!mounted) return;
      final flagged = intOf(result['duplicates_flagged']);
      Navigator.pop(context);
      ref.refreshData();
      toast(
        context,
        flagged > 0
            ? context.tr('Saved. {n} possible duplicate(s) were sent to the review queue.', {'n': flagged})
            : context.tr(_editing ? 'Record updated.' : 'Record added.'),
      );
    } on ApiException catch (e) {
      setState(() {
        _errors = e.fields;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = ref.watch(metaProvider).value;
    Widget row(List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 12),
            Expanded(child: children[i]),
          ],
        ],
      ),
    );
    return FormDialog(
      icon: _editing ? Icons.edit_outlined : Icons.person_add_alt_1_outlined,
      title: context.tr(_editing ? 'Edit record' : 'Add beneficiary record'),
      subtitle: _editing
          ? context.tr('Status changes are made with Update status.')
          : context.tr('Likely duplicates are flagged for staff review after saving.'),
      width: 640,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
        BusyButton(label: context.tr(_editing ? 'Save changes' : 'Add record'), icon: Icons.check, onPressed: _save),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null && _errors.isEmpty) ...[
            InfoNotice(
              icon: Icons.error_outline,
              title: _error!,
              background: PsbcColors.dangerBg,
              foreground: PsbcColors.danger,
            ),
            const SizedBox(height: 14),
          ],
          row([
            FormText(
              // Use the card's Control No., so the senior app's card scanner finds this record.
              label: context.tr('OSCA ID (Control No. on the card)'),
              controller: _osca,
              error: _errors['osca_id'],
              hint: 'e.g. 20279',
              required: true,
            ),
            FormText(label: context.tr('NCSC registration no.'), controller: _ncsc, error: _errors['ncsc_reg_no']),
          ]),
          row([
            FormText(label: context.tr('Last name'), controller: _last, error: _errors['last_name'], required: true),
            FormText(label: context.tr('First name'), controller: _first, error: _errors['first_name'], required: true),
          ]),
          row([
            FormText(label: context.tr('Middle name'), controller: _middle, error: _errors['middle_name']),
            FormText(label: context.tr('Suffix'), controller: _suffix, error: _errors['suffix'], hint: 'Jr., Sr., III'),
          ]),
          row([
            FormText(
              label: context.tr('Birth date'),
              controller: _birth,
              error: _errors['birth_date'],
              hint: 'YYYY-MM-DD',
              required: true,
              suffix: IconButton(
                tooltip: context.tr('Pick a date'),
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                onPressed: _pickDate,
              ),
            ),
            FormSelect<String>(
              label: context.tr('Barangay'),
              value: _barangay,
              required: true,
              error: _errors['barangay_code'],
              items: [for (final b in meta?.barangays ?? <Barangay>[]) (b.code, b.name)],
              onChanged: (v) => setState(() => _barangay = v),
            ),
          ]),
          row([
            FormSelect<String>(
              label: context.tr('Sex'),
              value: _sex,
              error: _errors['sex'],
              items: [('MALE', context.tr('Male')), ('FEMALE', context.tr('Female'))],
              onChanged: (v) => setState(() => _sex = v),
            ),
            FormSelect<String>(
              label: context.tr('Civil status'),
              value: _civil,
              error: _errors['civil_status'],
              items: [
                ('SINGLE', context.tr('Single')),
                ('MARRIED', context.tr('Married')),
                ('WIDOWED', context.tr('Widowed')),
                ('SEPARATED', context.tr('Separated')),
              ],
              onChanged: (v) => setState(() => _civil = v),
            ),
          ]),
          if (!_editing)
            row([
              FormSelect<String>(
                label: context.tr('Status'),
                value: _status,
                items: [
                  for (final s in ['ACTIVE', 'BEDRIDDEN_PROXY', 'PENDING_VERIFICATION']) (s, statusLabel(context, s)),
                ],
                onChanged: (v) => setState(() => _status = v ?? 'ACTIVE'),
              ),
              const SizedBox(),
            ]),
        ],
      ),
    );
  }
}

/// Update status. Statuses that need verification go to the review queue.
Future<void> showStatusDialog(BuildContext context, RecordRow row) => showDialog(
  context: context,
  builder: (_) => _StatusDialog(row: row),
);

class _StatusDialog extends ConsumerStatefulWidget {
  const _StatusDialog({required this.row});
  final RecordRow row;

  @override
  ConsumerState<_StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends ConsumerState<_StatusDialog> {
  late String _status = widget.row.status;
  final _remarks = TextEditingController();
  final _reportedBy = TextEditingController();
  String? _error;

  static const _choices = ['ACTIVE', 'BEDRIDDEN_PROXY', 'DECEASED', 'TRANSFERRED', 'INACTIVE', 'ARCHIVED'];

  Future<void> _save() async {
    try {
      final result = await ref
          .read(apiProvider)
          .changeStatus(widget.row.id, _status, remarks: _remarks.text.trim(), reportedBy: _reportedBy.text.trim());
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(
        context,
        result['queued'] == true
            ? context.tr('Sent to the review queue for verification.')
            : context.tr('Status updated.'),
      );
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final needsReview = ref.watch(metaProvider).value?.verificationRequired.contains(_status) ?? false;
    return FormDialog(
      icon: Icons.published_with_changes_outlined,
      title: context.tr('Update status'),
      subtitle: '${widget.row.displayName} · ${widget.row.oscaId ?? ''}',
      width: 520,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
        BusyButton(
          label: context.tr(needsReview ? 'Send for review' : 'Update status'),
          icon: needsReview ? Icons.flag_outlined : Icons.check,
          onPressed: _status == widget.row.status ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in _choices)
                ChoiceChip(
                  label: Text(statusLabel(context, s)),
                  selected: _status == s,
                  onSelected: (_) => setState(() => _status = s),
                  selectedColor: PsbcColors.mint,
                  side: const BorderSide(color: PsbcColors.border),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (needsReview) ...[
            InfoNotice(
              icon: Icons.flag_outlined,
              title: context.tr('This change needs verification'),
              message: context.tr(
                'It will be held in the Review Queue and applied only after a staff member approves it.',
              ),
              background: PsbcColors.warningBg,
              foreground: PsbcColors.warning,
            ),
            const SizedBox(height: 14),
          ],
          if (_status == 'DECEASED') ...[
            FormText(
              label: context.tr('Reported by'),
              controller: _reportedBy,
              hint: context.tr('e.g. Brgy. Mobod, family member'),
            ),
            const SizedBox(height: 14),
          ],
          FormText(
            label: context.tr('Remarks'),
            controller: _remarks,
            maxLines: 3,
            hint: context.tr('Reason for the change'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: PsbcColors.danger, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}

/// Record details with status history and open flags.
Future<void> showRecordDetail(BuildContext context, String id) => showDialog(
  context: context,
  builder: (_) => _RecordDetail(id: id),
);

class _RecordDetail extends ConsumerWidget {
  const _RecordDetail({required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: AsyncValueView<RecordDetail>(
            value: ref.watch(recordDetailProvider(id)),
            onRetry: () => ref.invalidate(recordDetailProvider(id)),
            builder: (context, d) {
              final r = d.record;
              Widget fact(String label, String? value) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 150, child: Text(context.tr(label), style: t.bodySmall)),
                    Expanded(child: Text(value == null || value.isEmpty ? '—' : value, style: t.bodyMedium)),
                  ],
                ),
              );
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SectionLabel(context.tr('Beneficiary information')),
                            const SizedBox(height: 6),
                            Text(r.displayName, style: t.headlineSmall),
                          ],
                        ),
                      ),
                      StatusPill(status: r.status, reviewFlag: d.openFlags.isEmpty ? null : d.openFlags.first.type),
                      IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          fact('OSCA ID', r.oscaId),
                          fact('Barangay', r.barangayName),
                          fact('Birth date', r.birthDate == null ? null : '${Fmt.isoDate(r.birthDate)} (${r.age})'),
                          fact('Sex', r.sex == null ? null : context.tr(r.sex == 'MALE' ? 'Male' : 'Female')),
                          fact('Civil status', r.civilStatus),
                          fact('NCSC registration no.', r.ncscRegNo),
                          fact('Payout hold', r.payoutHold ? context.tr('Yes, on hold') : context.tr('No')),
                          fact('Last claim', r.lastClaimAt == null ? null : Fmt.date(r.lastClaimAt)),
                          fact('Registered', Fmt.date(r.createdAt)),
                          if (d.openFlags.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            InfoNotice(
                              icon: Icons.flag_outlined,
                              title: context.tr('{n} open review item(s)', {'n': d.openFlags.length}),
                              message: d.openFlags.map((f) => f.reason ?? f.type).join(' · '),
                              background: PsbcColors.warningBg,
                              foreground: PsbcColors.warning,
                            ),
                          ],
                          const SizedBox(height: 18),
                          SectionLabel(context.tr('Status history')),
                          const SizedBox(height: 8),
                          if (d.history.isEmpty) Text(context.tr('No status changes yet.'), style: t.bodySmall),
                          for (final h in d.history)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.history, size: 18),
                              title: Text(
                                '${statusLabel(context, '${h['old_status'] ?? ''}')} → ${statusLabel(context, '${h['new_status']}')}',
                              ),
                              subtitle: Text(
                                [
                                  Fmt.dateTime(DateTime.tryParse('${h['changed_at']}')),
                                  h['remarks'],
                                ].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    children: [
                      if (d.openFlags.isNotEmpty)
                        OutlinedButton(
                          onPressed: () {
                            final outer = Navigator.of(context).context;
                            Navigator.pop(context);
                            outer.go('/review');
                          },
                          child: Text(context.tr('Open review queue')),
                        ),
                      if (r.status != 'ARCHIVED')
                        FilledButton.icon(
                          onPressed: () {
                            final outer = Navigator.of(context).context;
                            Navigator.pop(context);
                            showRecordForm(outer, detail: d);
                          },
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: Text(context.tr('Edit record')),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
