import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import 'proxy_claim_stub.dart';

/// Document status of a registered representative. The labels differ from the
/// online request statuses on purpose: "Active" (every document verified),
/// "Documents being checked", "Awaiting documents". A representative from a
/// verified online request ([online]) waits for the paper originals:
/// "Awaiting hardcopy".
Widget verificationPill(BuildContext context, String status, {bool online = false}) => switch (status) {
  'VERIFIED' => Pill(
    context.tr('Active'),
    background: PsbcColors.successBg,
    foreground: PsbcColors.success,
    icon: Icons.verified_outlined,
  ),
  'PENDING' => Pill(
    context.tr('Documents being checked'),
    background: PsbcColors.warningBg,
    foreground: PsbcColors.warning,
  ),
  _ when online => Pill(
    context.tr('Awaiting hardcopy'),
    background: PsbcColors.warningBg,
    foreground: PsbcColors.warning,
    icon: Icons.inventory_2_outlined,
  ),
  _ => Pill(context.tr('Awaiting documents'), background: PsbcColors.dangerBg, foreground: PsbcColors.danger),
};

/// Quarterly validity badge: Expiring soon (14 days before valid until) or Expired.
Widget? validityPill(BuildContext context, String? validity) => switch (validity) {
  'EXPIRED' => Pill(
    context.tr('Expired'),
    background: PsbcColors.dangerBg,
    foreground: PsbcColors.danger,
    icon: Icons.event_busy_outlined,
  ),
  'EXPIRING_SOON' => Pill(
    context.tr('Expiring soon'),
    background: PsbcColors.warningBg,
    foreground: PsbcColors.warning,
    icon: Icons.schedule_outlined,
  ),
  _ => null,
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
                ('VERIFIED', 'Active'),
                ('PENDING', 'Documents being checked'),
                ('INCOMPLETE', 'Awaiting documents'),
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
              for (final e in page.items) _ProxyRow(entry: e),
              if (widget.compact)
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: PsbcSoft.canvas,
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
        onTap: () => showProxyDetails(context, e),
        // One rounded, bordered card per representative (design screenshots).
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PsbcSoft.line),
          ),
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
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
                        e.condition == 'BEDRIDDEN' || e.condition == 'SEVERELY_ILL'
                            ? Icons.bed_outlined
                            : Icons.accessible_rounded,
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
                  if (e.docOscaId != null) DocChip(label: 'OSCA ID', status: e.docOscaId!),
                  if (e.docRelationship != null) DocChip(label: 'REL', status: e.docRelationship!),
                  if (e.docLife != null) DocChip(label: 'LIFE', status: e.docLife!),
                  if (e.docPhoto != null) DocChip(label: 'PHOTO', status: e.docPhoto!),
                  if (e.docBodyPhoto != null) DocChip(label: 'BODY', status: e.docBodyPhoto!),
                  if (e.docBarangay != null) DocChip(label: 'BRGY', status: e.docBarangay!),
                ],
              );
              final tags = Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  sourceChip(context, e.source),
                  if (!isSecondDegree(e.relationship)) relationshipFlag(context),
                  if (e.overLimit)
                    Tooltip(
                      message: context.tr(
                        'Registered before the 1-representative rule. Revoke the extra representatives before adding a new one.',
                      ),
                      child: Pill(
                        context.tr('Over the limit'),
                        background: PsbcColors.dangerBg,
                        foreground: PsbcColors.danger,
                        icon: Icons.error_outline_rounded,
                      ),
                    ),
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
                  const SizedBox(height: 10),
                  tags,
                  const SizedBox(height: 14),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: docs),
                      verificationPill(context, e.verification, online: e.source == 'APP'),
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

/// Prints the claim stub page. Set by main.dart to the browser print
/// (web_files.dart), so this file has no browser-only imports and can be tested.
void Function(String html) printPage = (_) {};

/// Opens the restricted details of a registered representative.
Future<void> showProxyDetails(BuildContext context, ProxyEntry entry) => showDialog(
  context: context,
  builder: (_) => _ProxyDetails(entry: entry),
);

/// Restricted, audit-logged details with document checks, the quarterly
/// validity, the home-visit validation log, revocation and the claim stub.
class _ProxyDetails extends ConsumerStatefulWidget {
  const _ProxyDetails({required this.entry});
  final ProxyEntry entry;

  @override
  ConsumerState<_ProxyDetails> createState() => _ProxyDetailsState();
}

class _ProxyDetailsState extends ConsumerState<_ProxyDetails> {
  Map<String, String?>? _docs;
  bool? _homeVisit;
  bool? _letterIsSpa;
  final _lifeDate = TextEditingController();
  final _validUntil = TextEditingController();
  final _visitedOn = TextEditingController();
  final _visitNotes = TextEditingController();
  String? _visitStatus;
  ProxyEntry? _loaded;
  Map<String, String> _errors = {};

  (String, String) get _ids => (widget.entry.beneficiaryId, widget.entry.repId);

  @override
  void dispose() {
    _lifeDate.dispose();
    _validUntil.dispose();
    _visitedOn.dispose();
    _visitNotes.dispose();
    super.dispose();
  }

  /// Fills the form once from the loaded details.
  void _load(ProxyEntry d) {
    if (_loaded != null) return;
    _loaded = d;
    _docs = {
      'doc_letter': d.docLetter,
      'doc_id': d.docId,
      'doc_med': d.docMed,
      'doc_osca_id': d.docOscaId,
      'doc_relationship': d.docRelationship,
      'doc_life': d.docLife,
      'doc_photo': d.docPhoto,
      'doc_body_photo': d.docBodyPhoto,
      'doc_barangay': d.docBarangay,
    };
    _homeVisit = d.homeVisit;
    _letterIsSpa = d.letterIsSpa;
    _lifeDate.text = d.proofOfLifeDate ?? '';
    _validUntil.text = d.validUntil ?? '';
    _visitStatus = d.visitStatus;
    _visitedOn.text = d.visitedOn ?? '';
    _visitNotes.text = d.visitNotes;
  }

  bool _needsVisit(ProxyEntry d) => d.condition == 'BEDRIDDEN' || (_homeVisit ?? d.homeVisit);

  Future<void> _save({bool revoke = false}) async {
    final d = _loaded;
    if (d == null) return;
    final isHead = ref.read(profileProvider)?.isAdmin ?? false;
    final visitChanged =
        _visitStatus != d.visitStatus ||
        _visitedOn.text.trim() != (d.visitedOn ?? '') ||
        _visitNotes.text.trim() != d.visitNotes;
    try {
      await ref.read(apiProvider).updateProxy(_ids.$1, _ids.$2, {
        // Only documents that have a value are sent: older registrations may
        // leave the later-added ones unrecorded.
        if (_docs != null)
          for (final MapEntry(:key, :value) in _docs!.entries) key: ?value,
        'proof_of_life_date': _lifeDate.text.trim(),
        if (_homeVisit != null) 'home_visit': _homeVisit,
        if (_letterIsSpa != null) 'letter_is_spa': _letterIsSpa,
        if (isHead && _validUntil.text.trim() != (d.validUntil ?? '')) 'valid_until': _validUntil.text.trim(),
        if (_needsVisit(d) && visitChanged) ...{
          'visit_status': _visitStatus ?? 'PENDING',
          'visited_on': _visitStatus == 'VISITED' ? _visitedOn.text.trim() : '',
          'visit_notes': _visitNotes.text.trim(),
        },
        if (revoke) 'revoke': true,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(context, context.tr(revoke ? 'Representative revoked.' : 'Representative updated.'));
    } on ApiException catch (e) {
      if (mounted) setState(() => _errors = e.fields);
      if (mounted) toast(context, errorText(e), error: true);
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  /// Records the print in the audit log, then opens the browser's print dialog.
  Future<void> _printStub() async {
    try {
      final stub = await ref.read(apiProvider).printProxyStub(_ids.$1, _ids.$2);
      if (!mounted) return;
      final d = stub.representative;
      printPage(
        claimStubHtml(
          stub,
          condition: conditionLabel(context, d.condition),
          relationship: relationshipLabel(context, d.relationship),
        ),
      );
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final isHead = ref.watch(profileProvider)?.isAdmin ?? false;
    final details = ref.watch(proxyDetailsProvider(_ids));
    final active = details.value?.stage == 'ACTIVE';
    return FormDialog(
      icon: Icons.lock_outline,
      title: context.tr('Authorized representative'),
      subtitle: widget.entry.beneficiaryName,
      width: 640,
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
        if (active)
          BusyButton(
            key: const Key('print-claim-stub'),
            label: context.tr('Print claim stub'),
            icon: Icons.print_outlined,
            outlined: true,
            onPressed: _printStub,
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CLOSE'))),
        BusyButton(label: context.tr('Save'), icon: Icons.check, onPressed: () => _save()),
      ],
      child: AsyncValueView<ProxyEntry>(
        value: details,
        compact: true,
        loading: const LoadingRows(rows: 6),
        builder: (context, d) {
          _load(d);
          final online = d.source == 'APP';
          final awaitingHardcopy = online && (d.stage == 'AWAITING_DOCUMENTS' || d.stage == 'DOCUMENTS_CHECKING');
          final validity = validityPill(context, d.validity);
          Widget fact(String label, String? value, {Widget? trailing}) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                SizedBox(width: 160, child: Text(context.tr(label), style: t.bodySmall)),
                Expanded(
                  child: Text(
                    value == null || value.isEmpty ? '—' : value,
                    style: t.bodyMedium!.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
                ?trailing,
              ],
            ),
          );
          // The old proof-of-life item is shown only while it still keeps the
          // representative from becoming Active (its value is kept either way).
          final legacyLifeOpen = d.docLife == 'MISSING' || d.docLife == 'SUBMITTED';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoNotice(
                icon: Icons.visibility_outlined,
                title: context.tr('This view was recorded in the audit log'),
                message: context.tr('Representative details are restricted to Administrative Staff and the OSCA Head.'),
                background: PsbcColors.dangerBg,
                foreground: PsbcColors.danger,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  verificationPill(context, d.verification, online: online),
                  ?validity,
                  sourceChip(context, d.source),
                  if (!isSecondDegree(d.relationship)) relationshipFlag(context),
                ],
              ),
              if (awaitingHardcopy) ...[
                const SizedBox(height: 12),
                InfoNotice(
                  icon: Icons.inventory_2_outlined,
                  title: context.tr('Verified online, awaiting the paper originals'),
                  message: context.tr(
                    'The digital copies were checked in the online request. Mark each document Verified when the original is seen at the OSCA office; the representative becomes Active when all are done.',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              fact('Reference ID', d.referenceNo),
              fact('Representative', d.repName),
              fact('Relationship', relationshipLabel(context, d.relationship)),
              fact('Mobile number', d.repMobile),
              fact('ID type', d.idType),
              fact('ID number', d.idMasked),
              fact('Beneficiary condition', conditionLabel(context, d.condition)),
              fact('Authorization', d.authStatus),
              fact('Valid from', Fmt.isoDate(d.validFrom)),
              if (isHead)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FormText(
                    label: context.tr('Valid until (OSCA Head may change)'),
                    controller: _validUntil,
                    hint: 'YYYY-MM-DD',
                    error: _errors['valid_until'],
                  ),
                )
              else
                fact('Valid until', d.validUntil == null ? null : Fmt.isoDate(d.validUntil), trailing: validity),
              Padding(
                padding: const EdgeInsets.only(left: 160, bottom: 8),
                child: Text(
                  context.tr(
                    d.validUntil == null
                        ? 'Set automatically to the verified date + 90 days (one quarter) when the representative becomes Active.'
                        : 'One quarter (90 days) from the verified date, per the quarterly proof of life. Leave it empty to reset.',
                  ),
                  style: t.bodySmall!.copyWith(fontSize: 11.5, color: PsbcColors.textSubtle),
                ),
              ),
              fact('Requested', Fmt.dateTime(d.requestedAt)),
              fact('Verified', d.verifiedAt == null ? null : Fmt.dateTime(d.verifiedAt)),
              fact('Remarks', d.remarks),
              const Divider(height: 28),
              Text(context.tr('Supporting documents'), style: t.titleSmall),
              const SizedBox(height: 8),
              Text(
                context.tr('When every document is Verified or Not required, the representative becomes Active.'),
                style: t.bodySmall,
              ),
              const SizedBox(height: 8),
              for (final doc in proxyDocuments) ...[
                DocPicker(
                  doc: doc,
                  value: _docs![doc.key],
                  onlineVerified: d.onlineAccepted.contains(doc.key),
                  onChanged: (v) => setState(() => _docs![doc.key] = v),
                ),
                if (doc.key == 'doc_letter')
                  _SpaSwitch(value: _letterIsSpa ?? false, onChanged: (v) => setState(() => _letterIsSpa = v)),
              ],
              if (legacyLifeOpen)
                DocPicker(
                  doc: legacyLifeDocument,
                  value: _docs!['doc_life'],
                  onChanged: (v) => setState(() => _docs!['doc_life'] = v),
                ),
              FormText(
                label: context.tr('Latest proof of life date'),
                controller: _lifeDate,
                hint: 'YYYY-MM-DD',
                error: _errors['proof_of_life_date'],
              ),
              const SizedBox(height: 4),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _homeVisit,
                onChanged: (v) => setState(() => _homeVisit = v),
                title: Text(context.tr('Home visit needed')),
              ),
              if (_needsVisit(d)) _homeVisitSection(context, d),
            ],
          );
        },
      ),
    );
  }

  /// Home-visit validation log (bedridden senior or home visit needed).
  Widget _homeVisitSection(BuildContext context, ProxyEntry d) {
    final t = Theme.of(context).textTheme;
    final visited = _visitStatus == 'VISITED';
    final me = ref.watch(profileProvider)?.fullName ?? '';
    // Who validated: kept from the record unless this save records the visit now.
    final validator = visited && d.visitStatus == 'VISITED' && _visitedOn.text.trim() == (d.visitedOn ?? '')
        ? (d.visitValidatedByName ?? me)
        : (visited ? me : null);
    return Container(
      key: const Key('home-visit-section'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PsbcColors.cream,
        border: Border.all(color: PsbcColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.home_work_outlined, size: 18, color: PsbcColors.brandEmerald),
              const SizedBox(width: 8),
              Text(context.tr('Home visit validation'), style: t.titleSmall),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 'PENDING', label: Text(context.tr('Pending visit'))),
              ButtonSegment(value: 'VISITED', label: Text(context.tr('Visited and confirmed'))),
            ],
            selected: {_visitStatus ?? 'PENDING'},
            onSelectionChanged: (s) => setState(() {
              _visitStatus = s.first;
              if (_visitStatus == 'VISITED' && _visitedOn.text.trim().isEmpty) {
                final now = DateTime.now();
                _visitedOn.text =
                    '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
              }
            }),
          ),
          if (_errors['visit_status'] != null)
            Text(_errors['visit_status']!, style: t.bodySmall!.copyWith(color: PsbcColors.danger)),
          if (visited) ...[
            const SizedBox(height: 10),
            FormText(
              label: context.tr('Date visited'),
              controller: _visitedOn,
              hint: 'YYYY-MM-DD',
              error: _errors['visited_on'],
              required: true,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                SizedBox(width: 160, child: Text(context.tr('Validated by'), style: t.bodySmall)),
                Expanded(child: Text(validator == null || validator.isEmpty ? '—' : validator, style: t.bodyMedium)),
              ],
            ),
          ],
          const SizedBox(height: 10),
          FormText(
            label: context.tr('Validation notes'),
            controller: _visitNotes,
            hint: context.tr('What was seen during the visit'),
            error: _errors['visit_notes'],
            maxLines: 3,
          ),
        ],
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
  String? _idType;
  final _idNumber = TextEditingController();
  final _lifeDate = TextEditingController();
  final _mobile = TextEditingController();
  bool _letterIsSpa = false;
  ProxyCapacity? _capacity;
  final _validUntil = TextEditingController();
  final _remarks = TextEditingController();
  Json? _beneficiary;
  List<Json> _hits = [];
  Timer? _debounce;
  String? _relationship;
  String? _condition = 'BEDRIDDEN';
  // Bedridden and severely ill beneficiaries need a home visit by default.
  bool _homeVisit = true;
  final Map<String, String?> _docs = {
    for (final d in proxyDocuments) d.key: d.key == 'doc_barangay' ? 'NOT_REQUIRED' : 'MISSING',
  };

  bool get _full => _capacity != null && _capacity!.active >= _capacity!.max;

  /// The senior's online request that is still open (review it instead).
  OpenProxyRequest? get _openRequest => _capacity?.openRequest;

  bool get _blocked => _full || _openRequest != null;

  void _setCondition(String? value) => setState(() {
    _condition = value;
    // Switch the home visit on for bedridden / severely ill; staff can still turn it off.
    if (value == 'BEDRIDDEN' || value == 'SEVERELY_ILL') _homeVisit = true;
  });

  Future<void> _pick(Json hit) async {
    setState(() {
      _beneficiary = hit;
      _capacity = null;
    });
    try {
      final capacity = await ref.read(apiProvider).proxyCapacity('${hit['beneficiary_id']}');
      if (mounted && _beneficiary == hit) setState(() => _capacity = capacity);
    } catch (_) {
      // The server still enforces the limit when saving.
    }
  }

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
    // Without the authorization letter and the representative's ID the proxy is
    // saved as Incomplete and cannot claim until the documents are verified.
    final missing = [
      if (_docs['doc_letter'] == 'MISSING') context.tr('authorization letter'),
      if (_docs['doc_id'] == 'MISSING') context.tr('valid government ID'),
    ];
    if (missing.isNotEmpty &&
        !await confirm(
          context,
          title: context.tr('Save as incomplete?'),
          message: context.tr(
            'The {docs} is still marked Missing. The representative will be saved as Incomplete and cannot claim at the payout counter until every document is verified.',
            {'docs': missing.join(' and ')},
          ),
          confirmLabel: context.tr('Save as incomplete'),
        )) {
      return;
    }
    try {
      final result = await ref.read(apiProvider).registerProxy({
        'beneficiary_id': _beneficiary?['beneficiary_id'] ?? '',
        'rep_name': _name.text,
        'relationship': _relationship ?? '',
        'id_type': _idType ?? '',
        'id_number': _idNumber.text,
        'beneficiary_condition': _condition ?? '',
        'home_visit': _homeVisit,
        ..._docs,
        'letter_is_spa': _letterIsSpa,
        'rep_mobile': _mobile.text.trim(),
        'proof_of_life_date': _lifeDate.text.trim(),
        'valid_until': _validUntil.text.trim(),
        'remarks': _remarks.text,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      final queued = (result['status_change'] as Map?)?['status_queued'] == true;
      final reference = result['reference_no'] as String? ?? '';
      toast(
        context,
        context.tr(
          queued
              ? 'Walk-in representative registered ({ref}). The Bedridden/Proxy status change is waiting in the review queue.'
              : 'Walk-in representative registered ({ref}).',
          {'ref': reference},
        ),
      );
    } on ApiException catch (e) {
      setState(() {
        _errors = e.fields;
        _error = e.message;
      });
      // The senior may have sent an online request meanwhile: show the link.
      final id = _beneficiary?['beneficiary_id'];
      if (e.status == 409 && id != null) unawaited(_pick(_beneficiary!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FormDialog(
      icon: Icons.person_add_alt_outlined,
      title: context.tr('Register walk-in proxy'),
      subtitle: context.tr(
        'For a representative who came to the OSCA office in person. Walk-ins skip the online review and go straight to the document check. One representative per senior; a representative may cover at most 2 seniors.',
      ),
      width: 640,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
        BusyButton(label: context.tr('Register walk-in'), icon: Icons.check, onPressed: _blocked ? null : _save),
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
                onTap: () => _pick(h),
              ),
          ] else
            PsbcCard(
              color: PsbcSoft.selected,
              borderColor: null,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.person, color: PsbcSoft.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${_beneficiary!['display_name']} · ${_beneficiary!['osca_id'] ?? ''}',
                      style: t.titleSmall,
                    ),
                  ),
                  if (_capacity != null) ...[
                    Pill(
                      context.tr('{n} of {max} representative registered', {
                        'n': '${_capacity!.active}',
                        'max': '${_capacity!.max}',
                      }),
                      background: _full ? PsbcColors.dangerBg : PsbcColors.successBg,
                      foreground: _full ? PsbcColors.danger : PsbcColors.success,
                      icon: Icons.groups_2_outlined,
                    ),
                    const SizedBox(width: 6),
                  ],
                  TextButton(
                    onPressed: () => setState(() {
                      _beneficiary = null;
                      _capacity = null;
                    }),
                    child: Text(context.tr('CHANGE')),
                  ),
                ],
              ),
            ),
          if (_full) ...[
            const SizedBox(height: 10),
            InfoNotice(
              icon: Icons.block_rounded,
              title: context.tr(
                _capacity!.overLimit
                    ? 'This senior has more representatives than allowed (registered before the 1-representative rule)'
                    : 'This senior already has an authorized representative',
              ),
              message: context.tr(
                'Only 1 representative per senior is allowed. Revoke the current one before registering another.',
              ),
              background: PsbcColors.dangerBg,
              foreground: PsbcColors.danger,
            ),
          ],
          if (_openRequest != null) ...[
            const SizedBox(height: 10),
            InfoNotice(
              icon: Icons.phone_android_rounded,
              title: context.tr('This senior has an online request ({ref}) waiting', {
                'ref': _openRequest!.referenceNo,
              }),
              message: context.tr(
                _openRequest!.status == 'INCOMPLETE'
                    ? 'It was marked incomplete and waits for the senior\'s fix. Review that request instead of registering a walk-in.'
                    : 'Review that request instead of registering a walk-in.',
              ),
              background: PsbcColors.warningBg,
              foreground: PsbcColors.warning,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () {
                  final id = _openRequest!.id;
                  Navigator.pop(context);
                  context.go('/proxies?tab=requests&id=$id');
                },
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(context.tr('Open the request')),
              ),
            ),
          ],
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
                    ('SEVERELY_ILL', context.tr('Severely ill')),
                    ('MOBILITY_IMPAIRED', context.tr('Mobility impaired')),
                    ('OTHER', context.tr('Other condition')),
                  ],
                  onChanged: _setCondition,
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
                  items: [for (final r in relationshipChoices) (r, relationshipLabel(context, r))],
                  onChanged: (v) => setState(() => _relationship = v),
                ),
              ),
            ],
          ),
          if (_relationship != null && !isSecondDegree(_relationship)) ...[
            const SizedBox(height: 10),
            InfoNotice(
              icon: Icons.warning_amber_rounded,
              title: context.tr('Not a relative within the 2nd degree'),
              message: context.tr(
                'Allowed, but staff must decide. Ask for a barangay caretaker certificate as proof of relationship.',
              ),
              background: PsbcColors.warningBg,
              foreground: PsbcColors.warning,
            ),
          ],
          const SizedBox(height: 14),
          FormText(
            label: context.tr('Representative mobile number (optional)'),
            controller: _mobile,
            hint: '09XX XXX XXXX',
            keyboard: TextInputType.phone,
            error: _errors['rep_mobile'],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: FormSelect<String>(
                  label: context.tr('Valid ID type'),
                  value: _idType,
                  required: true,
                  error: _errors['id_type'],
                  items: [for (final type in proxyIdTypes) (type, type)],
                  onChanged: (v) => setState(() => _idType = v),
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
          for (final doc in proxyDocuments) ...[
            DocPicker(doc: doc, value: _docs[doc.key], onChanged: (v) => setState(() => _docs[doc.key] = v)),
            if (doc.key == 'doc_letter')
              _SpaSwitch(value: _letterIsSpa, onChanged: (v) => setState(() => _letterIsSpa = v)),
          ],
          FormText(
            label: context.tr('Latest proof of life date (optional)'),
            controller: _lifeDate,
            hint: 'YYYY-MM-DD',
            error: _errors['proof_of_life_date'],
          ),
          const SizedBox(height: 14),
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
    _lifeDate.dispose();
    _mobile.dispose();
    _search.removeListener(_onSearch);
    super.dispose();
  }
}

/// Accepted valid government IDs of a representative (same list as the server).
const proxyIdTypes = [
  'PhilSys National ID',
  'UMID',
  "Driver's License",
  'Passport',
  "Voter's ID",
  'Postal ID',
  'PRC ID',
  'SSS ID',
  'GSIS ID',
  'Senior Citizen ID',
];

/// One supporting document of an authorized representative.
typedef ProxyDocument = ({String key, String label, String? hint, bool optional});

/// OSCA's 8 requirements for a bedridden senior's representative, in OSCA's
/// order. The same keys are used for the files uploaded from the senior app.
const List<ProxyDocument> proxyDocuments = [
  (
    key: 'doc_med',
    label: 'Medical certificate or clinical abstract',
    hint: 'Original, from a licensed doctor (with PRC license number) or the City Health Office, stating that the senior is bedridden and cannot travel.',
    optional: true,
  ),
  (
    key: 'doc_letter',
    label: 'Authorization letter',
    hint: 'Signed by the senior, or with the right thumbmark witnessed and signed by the Punong Barangay or the Barangay Senior Citizen President.',
    optional: false,
  ),
  (
    key: 'doc_body_photo',
    label: 'Whole-body picture of the senior',
    hint: 'Recent photo showing the senior lying in bed, printed on bond paper.',
    optional: false,
  ),
  (
    key: 'doc_photo',
    label: 'Proof-of-life picture',
    hint: 'Recent photo of the senior and the representative together, holding the authorization letter and a current calendar or newspaper.',
    optional: false,
  ),
  (
    key: 'doc_osca_id',
    label: "Senior's OSCA ID",
    hint: 'Original and 2–3 photocopies, with 3 specimen signatures or thumbmarks of the senior beside the copy.',
    optional: false,
  ),
  (
    key: 'doc_id',
    label: "Representative's valid government ID",
    hint: 'Original and 2–3 photocopies, with 3 specimen signatures of the representative beside the copy.',
    optional: false,
  ),
  (
    key: 'doc_relationship',
    label: 'Proof of relationship',
    hint: 'Photocopy of the PSA birth certificate (child or grandchild) or marriage certificate (spouse).',
    optional: true,
  ),
  (
    key: 'doc_barangay',
    label: 'Barangay certification (if required)',
    hint: 'Certifies that the senior lives in the barangay and is truly bedridden there.',
    optional: true,
  ),
];

/// The proof-of-life check of older registrations (now part of the
/// proof-of-life picture). Hidden unless it is still Missing or Submitted,
/// which keeps that older representative from becoming Active.
const ProxyDocument legacyLifeDocument = (
  key: 'doc_life',
  label: 'Proof of life (old checklist)',
  hint:
      'Still open from before the 8-item checklist. Set it to Not required once the proof-of-life picture is checked.',
  optional: true,
);

/// "SPA instead" switch shown under the authorization letter.
class _SpaSwitch extends StatelessWidget {
  const _SpaSwitch({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: onChanged,
      title: Text(context.tr('SPA instead of an authorization letter')),
    ),
  );
}

/// Missing / Submitted / Verified (/ Not required) picker for one document.
/// A null [value] means an older registration never recorded this document.
/// [onlineVerified]: OSCA accepted its digital copy in the online request, so
/// only the paper original is still to be checked.
class DocPicker extends StatelessWidget {
  const DocPicker({
    super.key,
    required this.doc,
    required this.value,
    required this.onChanged,
    this.onlineVerified = false,
  });
  final ProxyDocument doc;
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool onlineVerified;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final originalSeen = value == 'VERIFIED' || value == 'NOT_REQUIRED';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.tr(doc.label) + (value == null ? ' · ${context.tr('not recorded')}' : ''), style: t.bodySmall),
          if (doc.hint != null)
            Text(context.tr(doc.hint!), style: t.bodySmall!.copyWith(fontSize: 11.5, color: PsbcColors.textSubtle)),
          if (onlineVerified)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Pill(
                  context.tr(
                    originalSeen
                        ? 'Digital copy verified online'
                        : 'Digital copy verified online — awaiting physical original at OSCA office',
                  ),
                  background: PsbcColors.successBg,
                  foreground: PsbcColors.brandEmerald,
                  border: PsbcColors.brandMint,
                  icon: Icons.cloud_done_outlined,
                ),
              ),
            ),
          const SizedBox(height: 4),
          SegmentedButton<String>(
            showSelectedIcon: false,
            emptySelectionAllowed: value == null,
            segments: [
              ButtonSegment(value: 'MISSING', label: Text(context.tr('Missing'))),
              ButtonSegment(value: 'SUBMITTED', label: Text(context.tr('Submitted'))),
              ButtonSegment(value: 'VERIFIED', label: Text(context.tr('Verified'))),
              if (doc.optional) ButtonSegment(value: 'NOT_REQUIRED', label: Text(context.tr('Not required'))),
            ],
            selected: {?value},
            onSelectionChanged: (s) => onChanged(s.isEmpty ? value : s.first),
          ),
        ],
      ),
    );
  }
}
