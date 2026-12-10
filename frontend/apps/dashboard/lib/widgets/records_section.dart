import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import 'record_dialogs.dart';

const _tabs = [
  ('', 'All'),
  ('ACTIVE', 'Active'),
  ('BEDRIDDEN_PROXY', 'Bedridden/Proxy'),
  ('DECEASED', 'Deceased'),
  ('TRANSFERRED', 'Transferred'),
];

/// "Beneficiary records" card: status tabs with counts, filter, barangay
/// dropdown, table with actions and server-side pagination.
/// The filter/tab/page are local UI state; the data comes from [recordsProvider].
class RecordsSection extends ConsumerStatefulWidget {
  const RecordsSection({super.key, this.pageSize = 25, this.initialBarangay});
  final int pageSize;
  final String? initialBarangay;

  @override
  ConsumerState<RecordsSection> createState() => _RecordsSectionState();
}

class _RecordsSectionState extends ConsumerState<RecordsSection> {
  String _status = '';
  late String? _barangay = widget.initialBarangay;
  int _page = 1;
  final _filter = TextEditingController();
  Timer? _debounce;
  String _search = '';

  /// Counts of the unfiltered view, kept while a page loads so the tabs don't flicker.
  Map<String, int> _counts = {};

  RecordsQuery get _query =>
      (status: _status, barangay: _barangay, page: _page, pageSize: widget.pageSize, search: _search);

  @override
  void didUpdateWidget(covariant RecordsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialBarangay != widget.initialBarangay) {
      _barangay = widget.initialBarangay;
      _page = 1;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final meta = ref.watch(metaProvider).value;
    final searching = _search.length >= 2;
    final value = ref.watch(recordsProvider(_query));
    if (!searching && value.value != null && value.value!.counts.isNotEmpty) _counts = value.value!.counts;

    return SectionCard(
      padBody: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: context.tr('Beneficiary records'),
            subtitle: context.tr('Status changes that need verification are sent to the review queue.'),
          ),
          const SizedBox(height: 14),
          // Toolbar: status tabs (left), search and barangay filter (right).
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            runSpacing: 10,
            children: [
              if (!searching)
                Wrap(
                  spacing: 4,
                  children: [
                    for (final (status, label) in _tabs)
                      _Tab(
                        label: context.tr(label),
                        count: _counts.isEmpty ? null : _counts[status.isEmpty ? 'ALL' : status] ?? 0,
                        selected: _status == status,
                        onTap: () => setState(() {
                          _status = status;
                          _page = 1;
                        }),
                      ),
                  ],
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(context.tr('Showing matches for "{q}"', {'q': _search}), style: t.bodySmall),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SizedBox(
                      width: 240,
                      child: TextField(
                        controller: _filter,
                        decoration: InputDecoration(
                          hintText: context.tr('Search name or OSCA ID'),
                          prefixIcon: const Icon(Icons.search, size: 18),
                          suffixIcon: _filter.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: context.tr('Clear search'),
                                  icon: const Icon(Icons.close, size: 16),
                                  onPressed: () => setState(() {
                                    _filter.clear();
                                    _search = '';
                                  }),
                                ),
                        ),
                        onChanged: (value) {
                          _debounce?.cancel();
                          _debounce = Timer(
                            const Duration(milliseconds: 350),
                            () => setState(() => _search = value.trim()),
                          );
                        },
                      ),
                    ),
                    SizedBox(
                      width: 200,
                      child: DropdownButtonFormField<String>(
                        initialValue: _barangay ?? '',
                        isExpanded: true,
                        borderRadius: BorderRadius.circular(PsbcRadii.control),
                        decoration: const InputDecoration(prefixIcon: Icon(Icons.location_on_outlined, size: 18)),
                        items: [
                          DropdownMenuItem(value: '', child: Text(context.tr('All barangays'))),
                          for (final b in meta?.barangays ?? <Barangay>[])
                            DropdownMenuItem(value: b.code, child: Text(b.name)),
                        ],
                        onChanged: (v) => setState(() {
                          _barangay = (v == null || v.isEmpty) ? null : v;
                          _page = 1;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      // A new tab, filter, search or page fades and rises in instead of snapping.
      child: AsyncValueView<Paged<RecordRow>>(
        value: value,
        onRetry: () => ref.invalidate(recordsProvider(_query)),
        loading: TableSkeleton(rows: widget.pageSize.clamp(3, 8)),
        isEmpty: (p) => p.items.isEmpty,
        empty: searching
            ? EmptyState(
                icon: Icons.search_off_rounded,
                title: context.tr('No matching records'),
                message: context.tr('Try the OSCA ID, a full name or another spelling.'),
              )
            : (_counts['ALL'] ?? 0) == 0 && _status.isEmpty && _barangay == null
            ? EmptyState(
                icon: Icons.groups_2_outlined,
                title: context.tr('No beneficiary records yet'),
                message: context.tr('Add a record or import the OSCA masterlist from Excel to get started.'),
                action: Wrap(
                  spacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: () => showRecordForm(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(context.tr('Add record')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => context.go('/batch'),
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: Text(context.tr('Import Excel')),
                    ),
                  ],
                ),
              )
            : EmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: context.tr('No records in this view'),
                message: context.tr('Try another status tab or barangay.'),
              ),
        builder: (context, page) {
          final rows = page.items;
          return Column(
            children: [
              PsbcTable(
                columns: [
                  PsbcColumn(context.tr('OSCA ID / Beneficiary'), flex: 5),
                  PsbcColumn(context.tr('Barangay'), flex: 3),
                  PsbcColumn(context.tr('Age'), flex: 1),
                  PsbcColumn(context.tr('Status'), flex: 5),
                  PsbcColumn(context.tr('Last claim'), flex: 3),
                  PsbcColumn(context.tr('Actions'), flex: 4, align: TextAlign.right),
                ],
                onRowTap: (i) => showRecordDetail(context, rows[i].id),
                rows: [
                  for (final r in rows)
                    [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(r.displayName, style: t.titleSmall, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 2),
                          Text(r.oscaId ?? '—', style: PsbcTextStyles.id(context, size: 12.5)),
                        ],
                      ),
                      Text(r.barangayName ?? '—', style: t.bodyMedium),
                      Text(r.age?.toString() ?? '—', style: t.bodyMedium),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          StatusPill(status: r.status, reviewFlag: r.reviewFlag),
                          if (r.payoutHold)
                            Pill(
                              context.tr('Payout on hold'),
                              background: PsbcColors.dangerBg,
                              foreground: PsbcColors.danger,
                              icon: Icons.pause_circle_outline,
                            ),
                        ],
                      ),
                      Text(r.lastClaimAt == null ? '—' : Fmt.date(r.lastClaimAt), style: t.bodyMedium),
                      _Actions(row: r),
                    ],
                ],
              ),
              if (!searching)
                Paginator(
                  page: page.page,
                  totalPages: page.totalPages,
                  summary: context.tr('Showing {n} of {total} records', {
                    'n': Fmt.count(rows.length),
                    'total': Fmt.count(page.total),
                  }),
                  onPage: (p) => setState(() => _page = p),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Underlined status tab with its record count.
class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.count, required this.selected, required this.onTap});
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      // Selected: soft green pill with a dark underline shadow (design screenshots).
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
        decoration: BoxDecoration(
          color: selected ? PsbcSoft.selected : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: selected ? const [BoxShadow(color: PsbcSoft.primary, offset: Offset(0, 2.5))] : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: selected ? PsbcSoft.primary : const Color(0xFF4A534E),
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                constraints: const BoxConstraints(minWidth: 24),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? PsbcSoft.canvas : PsbcSoft.tableHead,
                  borderRadius: BorderRadius.circular(PsbcRadii.pill),
                ),
                child: Text(
                  Fmt.count(count),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? PsbcColors.primaryInk : PsbcColors.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class _Actions extends ConsumerWidget {
  const _Actions({required this.row});
  final RecordRow row;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    try {
      final detail = await ref.read(apiProvider).record(row.id);
      if (context.mounted) showRecordForm(context, detail: detail);
    } catch (e) {
      if (context.mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final closed = row.status == 'ARCHIVED' || row.status == 'DECEASED';
    final editButton = IconButton(
      tooltip: context.tr('Edit record'),
      icon: const Icon(Icons.edit_rounded, size: 19, color: PsbcSoft.primary),
      onPressed: () => _edit(context, ref),
    );
    if (row.reviewFlag != null && !closed) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          editButton,
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFF8A5A0B),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            onPressed: () => context.go('/review'),
            icon: const Icon(Icons.hourglass_bottom_rounded, size: 18),
            label: Text(context.tr('In review')),
          ),
        ],
      );
    }
    if (closed) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: context.tr('View record'),
            icon: const Icon(Icons.visibility_outlined, size: 19, color: PsbcColors.textMuted),
            onPressed: () => showRecordDetail(context, row.id),
          ),
          Text(
            context.tr('View only'),
            style: Theme.of(context).textTheme.bodySmall!.copyWith(fontWeight: FontWeight.w500, color: const Color(0xFF4A534E)),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        editButton,
        const SizedBox(width: 8),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 16)),
          onPressed: () => showStatusDialog(context, row),
          child: Text(context.tr('Update status')),
        ),
      ],
    );
  }
}
