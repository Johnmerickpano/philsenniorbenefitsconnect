import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

Widget verificationPill(BuildContext context, String status) => switch (status) {
  'VERIFIED' => Pill(context.tr('Verified'), background: PsbcColors.successBg, foreground: PsbcColors.success),
  'PENDING' => Pill(context.tr('Pending'), background: PsbcColors.warningBg, foreground: PsbcColors.warning),
  _ => Pill(context.tr('Incomplete'), background: PsbcColors.dangerBg, foreground: PsbcColors.danger),
};

/// Registry list. [compact] = dashboard card (3 rows, no tabs).
class ProxyList extends ConsumerStatefulWidget {
  const ProxyList({super.key, this.compact = false});
  final bool compact;

  @override
  ConsumerState<ProxyList> createState() => _ProxyListState();
}

class _ProxyListState extends ConsumerState<ProxyList> {
  String _status = '';
  int _page = 1;
  Map<String, int> _counts = {};

  ProxiesQuery get _query => (status: _status, page: _page, pageSize: widget.compact ? 3 : 20);

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(proxiesProvider(_query));
    if (value.value != null) _counts = value.value!.counts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.compact) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (s, label) in [
                ('', 'All'),
                ('VERIFIED', 'Verified'),
                ('PENDING', 'Pending'),
                ('INCOMPLETE', 'Incomplete'),
              ])
                ChoiceChip(
                  label: Text(
                    '${context.tr(label)}${_counts.isEmpty ? '' : '  ${Fmt.count(_counts[s.isEmpty ? 'ALL' : s] ?? 0)}'}',
                  ),
                  selected: _status == s,
                  onSelected: (_) => setState(() {
                    _status = s;
                    _page = 1;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        AsyncValueView<Paged<ProxyEntry>>(
          value: value,
          onRetry: () => ref.invalidate(proxiesProvider(_query)),
          compact: widget.compact,
          isEmpty: (p) => p.items.isEmpty,
          empty: EmptyState(
            compact: widget.compact,
            icon: Icons.bed_outlined,
            title: context.tr(
              _status.isEmpty ? 'No authorized representatives yet' : 'No representatives in this view',
            ),
            message: context.tr('Register a proxy for a bedridden or mobility-impaired senior citizen.'),
          ),
          builder: (context, page) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(),
              for (final e in page.items) _ProxyRow(entry: e),
              if (widget.compact)
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: PsbcColors.cream,
                    borderRadius: BorderRadius.circular(PsbcRadii.control),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.lock_outline, size: 14, color: PsbcColors.textMuted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'IDs are masked. Opening a row shows full details and is recorded in the audit log.',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!widget.compact && page.totalPages > 1)
                Paginator(page: page.page, totalPages: page.totalPages, onPage: (p) => setState(() => _page = p)),
            ],
          ),
        ),
      ],
    );
  }
}

class _ProxyRow extends StatelessWidget {
  const _ProxyRow({required this.entry});
  final ProxyEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final e = entry;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        hoverColor: Colors.transparent,
        mouseCursor: MouseCursor.defer,
        onTap: () => showDialog(
          context: context,
          builder: (_) => _ProxyDetails(entry: e),
        ),
        child: Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: PsbcColors.border)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
          child: LayoutBuilder(
            builder: (context, c) {
              final beneficiary = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.beneficiaryName, style: t.titleSmall, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        e.condition == 'BEDRIDDEN' ? Icons.bed_outlined : Icons.accessible_rounded,
                        size: 14,
                        color: PsbcColors.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          [conditionLabel(context, e.condition), if (e.homeVisit) context.tr('Home visit')].join(' · '),
                          style: t.bodySmall!.copyWith(fontSize: 11.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              );
              final rep = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.repName, style: t.titleSmall, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Text(
                    '${relationshipLabel(context, e.relationship)} · ID ${e.idMasked}',
                    style: t.bodySmall!.copyWith(fontSize: 11.5, fontFeatures: PsbcTextStyles.idFeatures),
                  ),
                ],
              );
              final docs = Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  DocChip(label: 'LETTER', status: e.docLetter),
                  DocChip(label: 'ID', status: e.docId),
                  DocChip(label: 'MED', status: e.docMed),
                ],
              );
              // Design (ui.pdf): BENEFICIARY | PROXY with small labels, then the
              // document chips and the verification pill below a thin line.
              Widget labeled(String label, Widget child) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(label).toUpperCase(),
                    style: t.labelSmall!.copyWith(fontWeight: FontWeight.w700, letterSpacing: 1.1, fontSize: 11),
                  ),
                  const SizedBox(height: 6),
                  child,
                ],
              );
              final people = c.maxWidth < 420
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        labeled('Beneficiary', beneficiary),
                        const SizedBox(height: 12),
                        labeled('Proxy', rep),
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: labeled('Beneficiary', beneficiary)),
                        const SizedBox(width: 16),
                        Expanded(child: labeled('Proxy', rep)),
                      ],
                    );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  people,
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: docs),
                      verificationPill(context, e.verification),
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

/// Restricted, audit-logged details with document checks and revocation.
class _ProxyDetails extends ConsumerStatefulWidget {
  const _ProxyDetails({required this.entry});
  final ProxyEntry entry;

  @override
  ConsumerState<_ProxyDetails> createState() => _ProxyDetailsState();
}

class _ProxyDetailsState extends ConsumerState<_ProxyDetails> {
  Map<String, String>? _docs;
  bool? _homeVisit;

  Future<void> _save({bool revoke = false}) async {
    try {
      await ref.read(apiProvider).updateProxy(widget.entry.beneficiaryId, widget.entry.repId, {
        if (_docs != null) 'doc_letter': _docs!['LETTER'],
        if (_docs != null) 'doc_id': _docs!['ID'],
        if (_docs != null) 'doc_med': _docs!['MED'],
        if (_homeVisit != null) 'home_visit': _homeVisit,
        if (revoke) 'revoke': true,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(context, context.tr(revoke ? 'Representative revoked.' : 'Representative updated.'));
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FormDialog(
      icon: Icons.lock_outline,
      title: context.tr('Authorized representative'),
      subtitle: widget.entry.beneficiaryName,
      width: 620,
      actions: [
        BusyButton(
          label: context.tr('Revoke'),
          outlined: true,
          onPressed: () async {
            if (await confirm(
              context,
              title: context.tr('Revoke this representative?'),
              message: context.tr('They will no longer be allowed to claim for this senior citizen.'),
              confirmLabel: context.tr('Revoke'),
              danger: true,
            )) {
              await _save(revoke: true);
            }
          },
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CLOSE'))),
        BusyButton(label: context.tr('Save'), icon: Icons.check, onPressed: () => _save()),
      ],
      child: AsyncValueView<ProxyEntry>(
        value: ref.watch(proxyDetailsProvider((widget.entry.beneficiaryId, widget.entry.repId))),
        compact: true,
        loading: const LoadingRows(rows: 6),
        builder: (context, d) {
          _docs ??= {'LETTER': d.docLetter, 'ID': d.docId, 'MED': d.docMed};
          _homeVisit ??= d.homeVisit;
          Widget fact(String label, String? value) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(width: 160, child: Text(context.tr(label), style: t.bodySmall)),
                Expanded(child: Text(value == null || value.isEmpty ? '—' : value, style: t.bodyMedium)),
              ],
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoNotice(
                icon: Icons.visibility_outlined,
                title: context.tr('This view was recorded in the audit log'),
                message: context.tr('Representative details are restricted to Records Officers and Administrators.'),
                background: PsbcColors.dangerBg,
                foreground: PsbcColors.danger,
              ),
              const SizedBox(height: 16),
              fact('Representative', d.repName),
              fact('Relationship', relationshipLabel(context, d.relationship)),
              fact('ID type', d.idType),
              fact('ID number', d.idMasked),
              fact('Beneficiary condition', conditionLabel(context, d.condition)),
              fact('Authorization', d.authStatus),
              fact('Valid from', Fmt.isoDate(d.validFrom)),
              fact('Valid until', d.validUntil == null ? context.tr('No end date') : Fmt.isoDate(d.validUntil)),
              fact('Requested', Fmt.dateTime(d.requestedAt)),
              fact('Verified', d.verifiedAt == null ? null : Fmt.dateTime(d.verifiedAt)),
              fact('Remarks', d.remarks),
              const Divider(height: 28),
              Text(context.tr('Supporting documents'), style: t.titleSmall),
              const SizedBox(height: 8),
              for (final (key, label) in [
                ('LETTER', 'Authorization letter / barangay certificate'),
                ('ID', 'Valid government ID of representative'),
                ('MED', 'Medical certificate'),
              ]) ...[
                Text(context.tr(label), style: t.bodySmall),
                const SizedBox(height: 4),
                SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: 'MISSING', label: Text(context.tr('Missing'))),
                    ButtonSegment(value: 'SUBMITTED', label: Text(context.tr('Submitted'))),
                    ButtonSegment(value: 'VERIFIED', label: Text(context.tr('Verified'))),
                    if (key == 'MED') ButtonSegment(value: 'NOT_REQUIRED', label: Text(context.tr('Not required'))),
                  ],
                  selected: {_docs![key]!},
                  onSelectionChanged: (s) => setState(() => _docs![key] = s.first),
                ),
                const SizedBox(height: 10),
              ],
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _homeVisit,
                onChanged: (v) => setState(() => _homeVisit = v),
                title: Text(context.tr('Home visit needed')),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Register Proxy form.
Future<void> showRegisterProxy(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _RegisterProxy());

class _RegisterProxy extends ConsumerStatefulWidget {
  const _RegisterProxy();

  @override
  ConsumerState<_RegisterProxy> createState() => _RegisterProxyState();
}

class _RegisterProxyState extends ConsumerState<_RegisterProxy> {
  final _search = TextEditingController();
  final _name = TextEditingController();
  final _idType = TextEditingController();
  final _idNumber = TextEditingController();
  final _validUntil = TextEditingController();
  final _remarks = TextEditingController();
  Json? _beneficiary;
  List<Json> _hits = [];
  Timer? _debounce;
  String? _relationship;
  String? _condition = 'BEDRIDDEN';
  bool _homeVisit = false;
  final Map<String, String> _docs = {'doc_letter': 'MISSING', 'doc_id': 'MISSING', 'doc_med': 'MISSING'};
  Map<String, String> _errors = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _search.addListener(_onSearch);
  }

  void _find(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      if (q.trim().length < 2) return setState(() => _hits = []);
      try {
        final hits = (await ref.read(apiProvider).search(q.trim())).where((h) => h['kind'] == 'RECORD').toList();
        if (mounted) setState(() => _hits = hits);
      } catch (_) {}
    });
  }

  Future<void> _save() async {
    try {
      final result = await ref.read(apiProvider).registerProxy({
        'beneficiary_id': _beneficiary?['beneficiary_id'] ?? '',
        'rep_name': _name.text,
        'relationship': _relationship ?? '',
        'id_type': _idType.text,
        'id_number': _idNumber.text,
        'beneficiary_condition': _condition ?? '',
        'home_visit': _homeVisit,
        ..._docs,
        'valid_until': _validUntil.text.trim(),
        'remarks': _remarks.text,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      final queued = (result['status_change'] as Map?)?['status_queued'] == true;
      toast(
        context,
        context.tr(
          queued
              ? 'Representative registered. The Bedridden/Proxy status change is waiting in the review queue.'
              : 'Representative registered.',
        ),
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
    final t = Theme.of(context).textTheme;
    return FormDialog(
      icon: Icons.person_add_alt_outlined,
      title: context.tr('Register proxy'),
      subtitle: context.tr('Authorized representative for a senior citizen who cannot claim in person.'),
      width: 640,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
        BusyButton(label: context.tr('Register proxy'), icon: Icons.check, onPressed: _save),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_beneficiary == null) ...[
            FormText(
              label: context.tr('Beneficiary'),
              controller: _search,
              required: true,
              hint: context.tr('Search OSCA ID or full name'),
              error: _errors['beneficiary_id'],
              autofocus: true,
            ),
            for (final h in _hits.take(6))
              ListTile(
                dense: true,
                leading: const Icon(Icons.person_outline),
                title: Text('${h['display_name']}'),
                subtitle: Text([h['osca_id'], h['barangay_name']].whereType<Object>().join(' · ')),
                onTap: () => setState(() => _beneficiary = h),
              ),
          ] else
            PsbcCard(
              color: PsbcColors.mint,
              borderColor: null,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.person, color: PsbcColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${_beneficiary!['display_name']} · ${_beneficiary!['osca_id'] ?? ''}',
                      style: t.titleSmall,
                    ),
                  ),
                  TextButton(onPressed: () => setState(() => _beneficiary = null), child: Text(context.tr('CHANGE'))),
                ],
              ),
            ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FormSelect<String>(
                  label: context.tr('Beneficiary condition'),
                  value: _condition,
                  required: true,
                  error: _errors['beneficiary_condition'],
                  items: [
                    ('BEDRIDDEN', context.tr('Bedridden')),
                    ('MOBILITY_IMPAIRED', context.tr('Mobility impaired')),
                    ('OTHER', context.tr('Other condition')),
                  ],
                  onChanged: (v) => setState(() => _condition = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: CheckboxListTile(
                    value: _homeVisit,
                    onChanged: (v) => setState(() => _homeVisit = v ?? false),
                    title: Text(context.tr('Home visit needed')),
                    contentPadding: EdgeInsets.zero,
                  ),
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
                  label: context.tr('Representative full name'),
                  controller: _name,
                  required: true,
                  error: _errors['rep_name'],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FormSelect<String>(
                  label: context.tr('Relationship'),
                  value: _relationship,
                  required: true,
                  error: _errors['relationship'],
                  items: [
                    for (final r in [
                      'SPOUSE',
                      'SON',
                      'DAUGHTER',
                      'GRANDCHILD',
                      'SIBLING',
                      'NIECE',
                      'NEPHEW',
                      'IN_LAW',
                      'OTHER_RELATIVE',
                      'CAREGIVER',
                      'OTHER',
                    ])
                      (r, relationshipLabel(context, r)),
                  ],
                  onChanged: (v) => setState(() => _relationship = v),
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
                  label: context.tr('Valid ID type'),
                  controller: _idType,
                  required: true,
                  hint: 'PhilSys, UMID, Driver\'s License',
                  error: _errors['id_type'],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FormText(
                  label: context.tr('ID number'),
                  controller: _idNumber,
                  required: true,
                  error: _errors['id_number'],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(context.tr('Only the last 4 characters of the ID number are stored.'), style: t.bodySmall),
          const SizedBox(height: 14),
          Text(context.tr('Supporting documents received'), style: t.titleSmall),
          const SizedBox(height: 8),
          for (final (key, label) in [
            ('doc_letter', 'Authorization letter / barangay certificate'),
            ('doc_id', 'Valid government ID of representative'),
            ('doc_med', 'Medical certificate'),
          ]) ...[
            Text(context.tr(label), style: t.bodySmall),
            const SizedBox(height: 4),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'MISSING', label: Text(context.tr('Missing'))),
                ButtonSegment(value: 'SUBMITTED', label: Text(context.tr('Submitted'))),
                ButtonSegment(value: 'VERIFIED', label: Text(context.tr('Verified'))),
                if (key == 'doc_med') ButtonSegment(value: 'NOT_REQUIRED', label: Text(context.tr('Not required'))),
              ],
              selected: {_docs[key]!},
              onSelectionChanged: (s) => setState(() => _docs[key] = s.first),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FormText(
                  label: context.tr('Valid until (optional)'),
                  controller: _validUntil,
                  hint: 'YYYY-MM-DD',
                  error: _errors['valid_until'],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FormText(label: context.tr('Remarks'), controller: _remarks),
              ),
            ],
          ),
          if (_error != null && _errors.isEmpty) ...[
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

  void _onSearch() => _find(_search.text);

  @override
  void dispose() {
    _debounce?.cancel();
    _search.removeListener(_onSearch);
    super.dispose();
  }
}
