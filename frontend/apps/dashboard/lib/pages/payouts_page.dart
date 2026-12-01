import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../quarters.dart';

Widget scheduleStatusPill(BuildContext context, String status) => switch (status) {
  'PUBLISHED' => Pill(context.tr('Published'), background: PsbcColors.successBg, foreground: PsbcColors.success),
  'CANCELLED' => Pill(context.tr('Cancelled'), background: PsbcColors.dangerBg, foreground: PsbcColors.danger),
  _ => Pill(context.tr('Draft')),
};

class PayoutsPage extends ConsumerStatefulWidget {
  const PayoutsPage({super.key});

  @override
  ConsumerState<PayoutsPage> createState() => _PayoutsPageState();
}

class _PayoutsPageState extends ConsumerState<PayoutsPage> {
  String? _picked; // null = current quarter

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(metaProvider).value?.currentQuarter ?? '';
    final quarters = [nextQuarter(current), ...recentQuarters(current, count: 4)];
    final quarter = _picked ?? current;
    if (current.isEmpty) return const PsbcCard(child: LoadingRows());
    final meta = ref.watch(metaProvider).value;
    final t = Theme.of(context).textTheme;
    return SectionCard(
      padBody: false,
      header: SectionHeader(
        title: context.tr('Payout schedules'),
        subtitle: context.tr(
          'Create payout schedules per barangay. Only published schedules appear in the senior citizen app.',
        ),
        actions: [
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String>(
              initialValue: quarters.contains(quarter) ? quarter : current,
              borderRadius: BorderRadius.circular(PsbcRadii.control),
              items: [for (final q in quarters) DropdownMenuItem(value: q, child: Text(q))],
              onChanged: (v) => setState(() => _picked = v),
            ),
          ),
          FilledButton.icon(
            onPressed: () => showDialog(context: context, builder: (_) => const _ScheduleForm()),
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('New schedule')),
          ),
        ],
      ),
      child: AsyncValueView<List<Schedule>>(
        value: ref.watch(schedulesProvider(quarter)),
        onRetry: () => ref.invalidate(schedulesProvider(quarter)),
        isEmpty: (list) => list.isEmpty,
        empty: EmptyState(
          icon: Icons.event_busy_outlined,
          title: context.tr('No payout schedules for {q}', {'q': quarter}),
          message: context.tr('Create a schedule with the date, time, amount and venue for each barangay.'),
          action: FilledButton.icon(
            onPressed: () => showDialog(context: context, builder: (_) => const _ScheduleForm()),
            icon: const Icon(Icons.add, size: 18),
            label: Text(context.tr('New schedule')),
          ),
        ),
        builder: (context, list) => PsbcTable(
          columns: [
            PsbcColumn(context.tr('Date and time'), flex: 3),
            PsbcColumn(context.tr('Venue'), flex: 4),
            PsbcColumn(context.tr('Barangays'), flex: 4),
            PsbcColumn(context.tr('Amount'), flex: 2, align: TextAlign.right),
            PsbcColumn(context.tr('Status'), flex: 2, align: TextAlign.center),
            PsbcColumn(context.tr('Actions'), flex: 4, align: TextAlign.right),
          ],
          rows: [
            for (final s in list)
              [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(Fmt.isoDate(s.date), style: t.titleSmall),
                    Text(Fmt.timeOfDay(s.time), style: t.bodySmall),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.venue, style: t.bodyMedium, overflow: TextOverflow.ellipsis),
                    if (s.updatedAt != null)
                      Text('${context.tr('Updated')} ${Fmt.date(s.updatedAt)}', style: t.bodySmall),
                  ],
                ),
                Builder(
                  builder: (context) {
                    final names = s.barangayCodes.map((c) => meta?.barangayName(c) ?? c).toList();
                    return Tooltip(
                      message: names.join(', '),
                      child: Text(names.join(', '), maxLines: 2, overflow: TextOverflow.ellipsis, style: t.bodySmall),
                    );
                  },
                ),
                Text(
                  Fmt.money(s.amount),
                  style: t.bodyMedium!.copyWith(
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                scheduleStatusPill(context, s.status),
                _ScheduleActions(schedule: s),
              ],
          ],
        ),
      ),
    );
  }
}

/// Row actions: Edit, then Publish (draft) or Record claims (published), then Cancel.
class _ScheduleActions extends ConsumerWidget {
  const _ScheduleActions({required this.schedule});
  final Schedule schedule;

  Future<void> _publish(BuildContext context, WidgetRef ref) async {
    if (!await confirm(
      context,
      title: context.tr('Publish this schedule?'),
      message: context.tr(
        'Senior citizens of the selected barangays will see this date, time, amount and venue in the app.',
      ),
      confirmLabel: context.tr('Publish'),
    )) {
      return;
    }
    try {
      await ref.read(apiProvider).publishSchedule(schedule.id);
      ref.refreshData();
      if (context.mounted) toast(context, context.tr('Schedule published.'));
    } catch (e) {
      if (context.mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    if (!await confirm(
      context,
      title: context.tr('Cancel this schedule?'),
      message: context.tr('It will be removed from the senior citizen app. This cannot be undone.'),
      confirmLabel: context.tr('Cancel schedule'),
      danger: true,
    )) {
      return;
    }
    try {
      await ref.read(apiProvider).cancelSchedule(schedule.id);
      ref.refreshData();
      if (context.mounted) toast(context, context.tr('Schedule cancelled.'));
    } catch (e) {
      if (context.mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = schedule;
    if (s.status == 'CANCELLED') return const SizedBox.shrink();
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      alignment: WrapAlignment.end,
      children: [
        if (s.status == 'DRAFT')
          FilledButton(onPressed: () => _publish(context, ref), child: Text(context.tr('Publish'))),
        if (s.status == 'PUBLISHED')
          FilledButton(
            onPressed: () => showDialog(
              context: context,
              builder: (_) => _ClaimsDialog(schedule: s),
            ),
            child: Text(context.tr('Record claims')),
          ),
        PopupMenuButton<String>(
          // Over the whole window, so clicking the sidebar or top bar closes it.
          useRootNavigator: true,
          tooltip: context.tr('More actions'),
          icon: const Icon(Icons.more_vert, size: 20),
          onSelected: (action) => action == 'edit'
              ? showDialog(
                  context: context,
                  builder: (_) => _ScheduleForm(existing: s),
                )
              : _cancel(context, ref),
          itemBuilder: (context) => [
            PopupMenuItem(value: 'edit', child: Text(context.tr('Edit schedule'))),
            PopupMenuItem(
              value: 'cancel',
              child: Text(context.tr('Cancel schedule'), style: const TextStyle(color: PsbcColors.danger)),
            ),
          ],
        ),
      ],
    );
  }
}

class _ScheduleForm extends ConsumerStatefulWidget {
  const _ScheduleForm({this.existing});
  final Schedule? existing;

  @override
  ConsumerState<_ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends ConsumerState<_ScheduleForm> {
  late final s = widget.existing;
  late final _title = TextEditingController(text: s?.title ?? 'Quarterly Social Pension Payout');
  late final _date = TextEditingController(text: s?.date);
  late final _time = TextEditingController(text: s?.time ?? '09:00');
  late final _venue = TextEditingController(text: s?.venue);
  late final _address = TextEditingController(text: s?.venueAddress);
  late final _amount = TextEditingController(text: s?.amount);
  late final _instructions = TextEditingController(text: s?.instructions);
  late final Set<String> _barangays = {...?s?.barangayCodes};
  Map<String, String> _errors = {};

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_date.text) ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) {
      _date.text = '${picked.year}-${'${picked.month}'.padLeft(2, '0')}-${'${picked.day}'.padLeft(2, '0')}';
    }
  }

  Future<void> _save() async {
    final form = {
      'title': _title.text,
      'payout_date': _date.text.trim(),
      'payout_time': _time.text.trim(),
      'venue_name': _venue.text,
      'venue_address': _address.text,
      'barangay_codes': _barangays.toList(),
      'amount': _amount.text,
      'instructions': _instructions.text,
      if (s != null) 'expected_version': s!.rowVersion,
    };
    try {
      if (s == null) {
        await ref.read(apiProvider).createSchedule(form);
      } else {
        await ref.read(apiProvider).updateSchedule(s!.id, form);
      }
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(context, context.tr(s == null ? 'Draft schedule created. Publish it when ready.' : 'Schedule saved.'));
    } on ApiException catch (e) {
      setState(() => _errors = e.fields.isEmpty ? {'_': e.message} : e.fields);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final barangays = ref.watch(metaProvider).value?.barangays ?? <Barangay>[];
    return FormDialog(
      icon: Icons.calendar_month_outlined,
      title: context.tr(s == null ? 'New payout schedule' : 'Edit payout schedule'),
      subtitle: s?.status == 'PUBLISHED'
          ? context.tr('This schedule is published: changes appear in the app right away.')
          : null,
      width: 680,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
        BusyButton(label: context.tr(s == null ? 'Save as draft' : 'Save'), icon: Icons.check, onPressed: _save),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormText(label: context.tr('Title'), controller: _title, error: _errors['title']),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FormText(
                  label: context.tr('Payout date'),
                  controller: _date,
                  required: true,
                  hint: 'YYYY-MM-DD',
                  error: _errors['payout_date'] ?? _errors['year_quarter'],
                  suffix: IconButton(icon: const Icon(Icons.calendar_today_outlined, size: 18), onPressed: _pickDate),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FormText(
                  label: context.tr('Start time (24-hour)'),
                  controller: _time,
                  required: true,
                  hint: '09:00',
                  error: _errors['payout_time'],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FormText(
                  label: context.tr('Amount per beneficiary (₱)'),
                  controller: _amount,
                  required: true,
                  hint: '3000.00',
                  keyboard: const TextInputType.numberWithOptions(decimal: true),
                  formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  error: _errors['amount'],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FormText(
                  label: context.tr('Venue'),
                  controller: _venue,
                  required: true,
                  hint: context.tr('e.g. Barangay Poblacion I Covered Gym'),
                  error: _errors['venue_name'],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FormText(label: context.tr('Venue address (optional)'), controller: _address),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text.rich(
                TextSpan(
                  text: context.tr('Barangays'),
                  children: const [
                    TextSpan(
                      text: ' *',
                      style: TextStyle(color: PsbcColors.danger),
                    ),
                  ],
                ),
                style: t.labelMedium!.copyWith(color: PsbcColors.textMuted),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => setState(
                  () => _barangays.length == barangays.length
                      ? _barangays.clear()
                      : _barangays.addAll(barangays.map((b) => b.code)),
                ),
                child: Text(context.tr(_barangays.length == barangays.length ? 'Clear' : 'Select all')),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final b in barangays)
                FilterChip(
                  label: Text(b.name),
                  selected: _barangays.contains(b.code),
                  selectedColor: PsbcColors.mint,
                  side: const BorderSide(color: PsbcColors.border),
                  onSelected: (on) => setState(() => on ? _barangays.add(b.code) : _barangays.remove(b.code)),
                ),
            ],
          ),
          if (_errors['barangay_codes'] != null) ...[
            const SizedBox(height: 6),
            Text(_errors['barangay_codes']!, style: const TextStyle(color: PsbcColors.danger, fontSize: 12.5)),
          ],
          const SizedBox(height: 14),
          FormText(
            label: context.tr('Instructions for senior citizens (optional)'),
            controller: _instructions,
            maxLines: 3,
          ),
          if (_errors['_'] != null) ...[
            const SizedBox(height: 10),
            Text(
              _errors['_']!,
              style: const TextStyle(color: PsbcColors.danger, fontWeight: FontWeight.w600),
            ),
          ],
        ],
      ),
    );
  }
}

class _ClaimsDialog extends ConsumerStatefulWidget {
  const _ClaimsDialog({required this.schedule});
  final Schedule schedule;

  @override
  ConsumerState<_ClaimsDialog> createState() => _ClaimsDialogState();
}

class _ClaimsDialogState extends ConsumerState<_ClaimsDialog> {
  final _osca = TextEditingController();
  String _method = 'SELF';
  Map<String, int>? _recorded; // counts returned by the last recorded claim
  final List<(String, bool, String)> _log = [];

  Future<void> _record() async {
    final id = _osca.text.trim();
    if (id.isEmpty) return;
    try {
      final counts = await ref.read(apiProvider).recordClaim(widget.schedule.id, id, _method);
      setState(() {
        _recorded = counts;
        _log.insert(0, (id, true, context.tr(_method == 'SELF' ? 'Claimed in person' : 'Claimed by proxy')));
        _osca.clear();
      });
      ref.refreshData();
    } catch (e) {
      setState(() => _log.insert(0, (id, false, errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final counts = _recorded ?? ref.watch(scheduleClaimsProvider(widget.schedule.id)).value;
    return FormDialog(
      icon: Icons.how_to_reg_outlined,
      title: context.tr('Record claims'),
      subtitle: '${Fmt.isoDate(widget.schedule.date)} · ${widget.schedule.venue}',
      width: 560,
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Done')))],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final (key, label) in [
                ('ALL', 'Total claimed'),
                ('SELF', 'In person'),
                ('REPRESENTATIVE', 'By proxy'),
              ])
                Expanded(
                  child: Column(
                    children: [
                      Text(counts == null ? '…' : Fmt.count(counts[key] ?? 0), style: t.headlineSmall),
                      Text(context.tr(label), style: t.bodySmall),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                value: 'SELF',
                label: Text(context.tr('In person')),
                icon: const Icon(Icons.person_outline),
              ),
              ButtonSegment(
                value: 'REPRESENTATIVE',
                label: Text(context.tr('Authorized proxy')),
                icon: const Icon(Icons.family_restroom),
              ),
            ],
            selected: {_method},
            onSelectionChanged: (s) => setState(() => _method = s.first),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FormText(
                  label: context.tr('OSCA ID'),
                  controller: _osca,
                  autofocus: true,
                  onSubmitted: (_) => _record(),
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: BusyButton(label: context.tr('Record'), onPressed: _record),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final (id, ok, message) in _log.take(8))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                ok ? Icons.check_circle : Icons.error_outline,
                color: ok ? PsbcColors.success : PsbcColors.danger,
              ),
              title: Text(id),
              subtitle: Text(message),
            ),
        ],
      ),
    );
  }
}
