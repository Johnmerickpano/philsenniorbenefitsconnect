import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

String actionLabel(String action) =>
    action.split('_').map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase()).join(' ');

/// Append-only audit log, one day at a time (newest first).
class AuditPage extends ConsumerStatefulWidget {
  const AuditPage({super.key});

  @override
  ConsumerState<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends ConsumerState<AuditPage> {
  DateTime _day = Fmt.manila(DateTime.now());
  String _filter = '';
  bool _loadingMore = false;

  String get _dayIso => '${_day.year}-${'${_day.month}'.padLeft(2, '0')}-${'${_day.day}'.padLeft(2, '0')}';

  void _shift(int days) {
    final next = _day.add(Duration(days: days));
    if (next.isAfter(Fmt.manila(DateTime.now()))) return;
    setState(() => _day = next);
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      await ref.read(auditProvider(_dayIso).notifier).loadMore();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return SectionCard(
      padBody: false,
      header: SectionHeader(
        title: context.tr('Audit Log'),
        subtitle: context.tr(
          'Sign-ins, record changes, reviews, proxy views, imports and exports. Entries cannot be edited or deleted.',
        ),
        actions: [
          SizedBox(
            width: 200,
            child: TextField(
              decoration: InputDecoration(
                hintText: context.tr('Filter this day'),
                prefixIcon: const Icon(Icons.search, size: 18),
              ),
              onChanged: (v) => setState(() => _filter = v),
            ),
          ),
          IconButton(
            tooltip: context.tr('Previous day'),
            onPressed: () => _shift(-1),
            icon: const Icon(Icons.chevron_left),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _day,
                firstDate: DateTime(2024),
                lastDate: Fmt.manila(DateTime.now()),
              );
              if (picked != null) setState(() => _day = picked);
            },
            icon: const Icon(Icons.calendar_today_outlined, size: 16),
            label: Text(Fmt.isoDateLong(_dayIso)),
          ),
          IconButton(
            tooltip: context.tr('Next day'),
            onPressed: () => _shift(1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
      child: AsyncValueView<AuditState>(
        value: ref.watch(auditProvider(_dayIso)),
        onRetry: () => ref.invalidate(auditProvider(_dayIso)),
        loading: const Padding(padding: EdgeInsets.all(24), child: LoadingRows(rows: 6)),
        isEmpty: (s) => s.entries.isEmpty,
        empty: EmptyState(icon: Icons.history_toggle_off_rounded, title: context.tr('No activity on this day')),
        builder: (context, state) {
          final visible = _filter.isEmpty
              ? state.entries
              : state.entries
                    .where(
                      (e) => '${e.action} ${e.actorName} ${e.actorStaffId} ${e.entityType}'.toLowerCase().contains(
                        _filter.toLowerCase(),
                      ),
                    )
                    .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PsbcTable(
                columns: [
                  PsbcColumn(context.tr('Time'), flex: 2),
                  PsbcColumn(context.tr('Staff'), flex: 4),
                  PsbcColumn(context.tr('Action'), flex: 4),
                  PsbcColumn(context.tr('Record'), flex: 3),
                  PsbcColumn(context.tr('Result'), flex: 2),
                ],
                onRowTap: (i) => _showDetails(context, visible[i]),
                rows: [
                  for (final e in visible)
                    [
                      Text(e.time == null ? '—' : Fmt.dateTime(e.time).split('· ').last, style: t.bodySmall),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(e.actorName, style: t.titleSmall, overflow: TextOverflow.ellipsis),
                          if (e.actorStaffId.isNotEmpty)
                            Text(e.actorStaffId, style: t.bodySmall!.copyWith(fontSize: 11)),
                        ],
                      ),
                      Text(actionLabel(e.action), style: t.bodyMedium),
                      Text(e.entityType.replaceAll('_', ' '), style: t.bodySmall),
                      switch (e.result) {
                        'SUCCESS' => Pill(
                          context.tr('Success'),
                          background: PsbcColors.successBg,
                          foreground: PsbcColors.success,
                        ),
                        'DENIED' => Pill(
                          context.tr('Denied'),
                          background: PsbcColors.warningBg,
                          foreground: PsbcColors.warning,
                        ),
                        _ => Pill(context.tr('Failed'), background: PsbcColors.dangerBg, foreground: PsbcColors.danger),
                      },
                    ],
                ],
              ),
              if (state.hasMore)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: OutlinedButton(
                      onPressed: _loadingMore ? null : _loadMore,
                      child: Text(context.tr('Load more')),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
          );
        },
      ),
    );
  }

  void _showDetails(BuildContext context, AuditEntry e) {
    String pretty(String? raw) {
      if (raw == null) return '—';
      try {
        return const JsonEncoder.withIndent('  ').convert(jsonDecode(raw));
      } catch (_) {
        return raw;
      }
    }

    showDialog(
      context: context,
      builder: (context) => FormDialog(
        title: actionLabel(e.action),
        subtitle: '${Fmt.dateTime(e.time)} · ${e.actorName}',
        width: 620,
        actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('Close')))],
        child: SelectionArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${e.entityType} · ${e.entityId}', style: Theme.of(context).textTheme.bodySmall),
              if (e.ip != null) Text('IP ${e.ip}', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              if (e.before != null) ...[
                Text(context.tr('Before'), style: Theme.of(context).textTheme.titleSmall),
                _code(pretty(e.before)),
              ],
              if (e.after != null) ...[
                Text(context.tr('After'), style: Theme.of(context).textTheme.titleSmall),
                _code(pretty(e.after)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _code(String text) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(top: 6, bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: PsbcColors.cream, borderRadius: BorderRadius.circular(8)),
    child: Text(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
  );
}
