// Online representative (proxy) requests in the senior app: the card on the
// record screen, the intro, the 3-step form, the success screen, the status
// screen with its timeline, and the list of notices.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'providers.dart';
import 'proxy_documents.dart';
import 'proxy_watch.dart';

// ---------------------------------------------------------------- labels

const relationshipCodes = [
  'SPOUSE',
  'SON',
  'DAUGHTER',
  'GRANDCHILD',
  'SIBLING',
  'PARENT',
  'PARENT_IN_LAW',
  'CHILD_IN_LAW',
  'NIECE',
  'NEPHEW',
  'OTHER_RELATIVE',
  'CAREGIVER',
  'NEIGHBOR',
  'OTHER',
];

/// Relatives within the 2nd degree; anyone else needs a caretaker certificate.
const secondDegreeCodes = {
  'SPOUSE',
  'SON',
  'DAUGHTER',
  'GRANDCHILD',
  'SIBLING',
  'PARENT',
  'PARENT_IN_LAW',
  'CHILD_IN_LAW',
};

const conditionCodes = ['BEDRIDDEN', 'SEVERELY_ILL', 'MOBILITY_IMPAIRED', 'OTHER'];

/// The valid IDs the backend accepts (shown as is: they are ID names).
const idTypes = [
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

String relationshipText(BuildContext context, String code) => context.tr(switch (code) {
  'SPOUSE' => 'Husband or wife',
  'SON' => 'Son',
  'DAUGHTER' => 'Daughter',
  'GRANDCHILD' => 'Grandchild',
  'SIBLING' => 'Brother or sister',
  'PARENT' => 'Parent',
  'PARENT_IN_LAW' => 'Parent-in-law',
  'CHILD_IN_LAW' => 'Son-in-law or daughter-in-law',
  'NIECE' => 'Niece',
  'NEPHEW' => 'Nephew',
  'OTHER_RELATIVE' => 'Other relative',
  'CAREGIVER' => 'Caregiver',
  'NEIGHBOR' => 'Neighbor',
  'IN_LAW' => 'In-law',
  _ => 'Other',
});

String conditionText(BuildContext context, String code) => context.tr(switch (code) {
  'BEDRIDDEN' => 'Bedridden',
  'SEVERELY_ILL' => 'Seriously ill',
  'MOBILITY_IMPAIRED' => 'Cannot walk or travel',
  _ => 'Other reason',
});

/// Label and colors of a request status or representative stage.
(String, Color, Color, IconData) statusLook(String code) => switch (code) {
  'REQ:FOR_REVIEW' => ('Being reviewed', PsbcColors.blueInk, PsbcColors.blueBg, Icons.hourglass_top_rounded),
  'REQ:INCOMPLETE' => ('Needs a fix', PsbcColors.warning, PsbcColors.warningBg, Icons.edit_note_rounded),
  'REQ:DENIED' => ('Not approved', PsbcColors.danger, PsbcColors.dangerBg, Icons.block_rounded),
  'REQ:VERIFIED' => ('Approved', PsbcColors.success, PsbcColors.successBg, Icons.check_circle_rounded),
  'STAGE:AWAITING_DOCUMENTS' => (
    'Approved: bring the documents',
    PsbcColors.warning,
    PsbcColors.warningBg,
    Icons.folder_open_rounded,
  ),
  'STAGE:DOCUMENTS_CHECKING' => (
    'Documents being checked',
    PsbcColors.blueInk,
    PsbcColors.blueBg,
    Icons.fact_check_outlined,
  ),
  'STAGE:ACTIVE' => ('Active', PsbcColors.success, PsbcColors.successBg, Icons.verified_rounded),
  'STAGE:REVOKED' => ('No longer authorized', PsbcColors.neutralInk, PsbcColors.neutralBg, Icons.person_off_outlined),
  _ => ('No representative', PsbcColors.neutralInk, PsbcColors.neutralBg, Icons.person_outline_rounded),
};

String eventText(BuildContext context, String type) => context.tr(switch (type) {
  'SUBMITTED' => 'Request sent',
  'RESUBMITTED' => 'Fixed and sent again',
  'MARKED_INCOMPLETE' => 'OSCA asked for a fix',
  'VERIFIED' => 'Approved by OSCA',
  'DENIED' => 'Not approved',
  'WALK_IN_REGISTERED' => 'Registered at the OSCA office',
  _ => 'Updated',
});

/// A large, readable status pill.
class BigStatusPill extends StatelessWidget {
  const BigStatusPill(this.code, {super.key});
  final String code;

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg, icon) = statusLook(code);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(PsbcRadii.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22, color: fg),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              context.tr(label),
              style: Theme.of(context).textTheme.titleSmall!.copyWith(color: fg, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- card

/// The representative card on the record screen.
///
/// Starts from the lookup's [initial] state; after the senior comes back from
/// one of the proxy screens it asks the server again.
class RepresentativeCard extends ConsumerStatefulWidget {
  const RepresentativeCard({super.key, required this.login, required this.initial, this.notice});
  final SeniorLogin login;
  final SeniorProxy? initial;

  /// A change since this phone last showed the card (shown as a banner).
  final ProxyNotice? notice;

  @override
  ConsumerState<RepresentativeCard> createState() => _RepresentativeCardState();
}

class _RepresentativeCardState extends ConsumerState<RepresentativeCard> {
  late SeniorProxy? _proxy = widget.initial;
  late ProxyNotice? _notice = widget.notice;

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    if (!mounted) return;
    try {
      final status = await ref
          .read(lookupApiProvider)
          .proxyStatus(oscaId: widget.login.oscaId, birthDate: widget.login.birthDate);
      if (!mounted) return;
      ref.read(proxyWatchProvider).remember(widget.login.oscaId, ProxyWatch.codeOf(status.proxy));
      setState(() {
        _proxy = status.proxy;
        _notice = null;
      });
    } catch (_) {
      // Keep what is shown; the status screen reports errors.
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _proxy;
    final code = ProxyWatch.codeOf(p);
    final notices = ref.read(proxyWatchProvider).notices(widget.login.oscaId);
    final hasRequest = p != null && p.referenceNo.isNotEmpty;

    Widget body;
    final actions = <Widget>[];
    if (p == null || p.isEmpty) {
      body = Text(
        context.tr(
          'If you cannot go to the payout yourself, you can ask OSCA to register one person to claim for you.',
        ),
        style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
      );
      if (p == null || p.canSubmit) {
        actions.add(
          FilledButton.icon(
            onPressed: () => _open(ProxyIntroScreen(login: widget.login)),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 26),
            label: Text(context.tr('Request a representative')),
          ),
        );
      } else {
        body = Text(
          context.tr('Please visit the OSCA office to register a representative.'),
          style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
        );
      }
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BigStatusPill(code),
          const SizedBox(height: 14),
          if (p.repName.isNotEmpty) ...[
            Text(p.repName, style: t.titleLarge!.copyWith(color: PsbcColors.primaryInk)),
            if (p.relationship.isNotEmpty)
              Text(relationshipText(context, p.relationship), style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted)),
            const SizedBox(height: 10),
          ],
          Text(
            context.tr(p.source == 'APP' ? 'Requested in this app' : 'Registered at the OSCA office'),
            style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted),
          ),
          if (hasRequest)
            Text(
              '${context.tr('Reference no.')} ${p.referenceNo}',
              style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted, fontWeight: FontWeight.w700),
            ),
          const SizedBox(height: 10),
          Text(context.tr(ProxyNotice(code, DateTime.now()).message), style: t.bodyLarge),
          if (p.stage.isEmpty && p.staffNote.isNotEmpty) ...[
            const SizedBox(height: 12),
            _NoteBox(note: p.staffNote),
          ],
          if (p.requestStatus == 'DENIED' && p.stage.isEmpty && !p.canSubmit && p.canSubmitAfter != null) ...[
            const SizedBox(height: 12),
            Text(
              context.tr('You can send a new request after {date}.', {'date': Fmt.date(p.canSubmitAfter)}),
              style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
            ),
          ],
        ],
      );
      if (p.stage == 'AWAITING_DOCUMENTS') {
        actions.add(
          FilledButton.icon(
            onPressed: () => showRequirementsDialog(context, bring: true),
            icon: const Icon(Icons.inventory_2_outlined, size: 26),
            label: Text(context.tr('See what to bring')),
          ),
        );
      }
      if (p.requestStatus == 'INCOMPLETE' && p.stage.isEmpty) {
        actions.add(
          FilledButton.icon(
            onPressed: () => _open(ProxyStatusScreen(login: widget.login)),
            icon: const Icon(Icons.edit_rounded, size: 26),
            label: Text(context.tr('Fix and send again')),
          ),
        );
      } else if (hasRequest) {
        actions.add(
          OutlinedButton.icon(
            onPressed: () => _open(ProxyStatusScreen(login: widget.login)),
            icon: const Icon(Icons.timeline_rounded, size: 26),
            label: Text(context.tr('See request status')),
          ),
        );
      }
      if (p.canSubmit) {
        actions.add(
          FilledButton.icon(
            onPressed: () => _open(ProxyIntroScreen(login: widget.login)),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 26),
            label: Text(context.tr('Send a new request')),
          ),
        );
      }
    }
    if (notices.isNotEmpty) {
      actions.add(
        TextButton.icon(
          onPressed: () => _open(ProxyNoticesScreen(oscaId: widget.login.oscaId)),
          icon: const Icon(Icons.notifications_none_rounded, size: 26),
          label: Text(context.tr('Notices ({n})', {'n': notices.length})),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_notice != null) ...[ProxyNoticeBanner(notice: _notice!), const SizedBox(height: 16)],
        PsbcCard(
          radius: PsbcRadii.xl,
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(color: PsbcColors.mint, shape: BoxShape.circle),
                    child: const Icon(Icons.group_rounded, color: PsbcColors.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      context.tr('My representative'),
                      style: t.titleLarge!.copyWith(color: PsbcColors.primaryInk),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              body,
              for (final a in actions) ...[const SizedBox(height: 12), a],
            ],
          ),
        ),
      ],
    );
  }
}

/// The note OSCA staff wrote for the senior.
class _NoteBox extends StatelessWidget {
  const _NoteBox({required this.note});
  final String note;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PsbcColors.warningBg,
        borderRadius: BorderRadius.circular(PsbcRadii.lg),
        border: Border.all(color: PsbcColors.warningBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr('Message from OSCA'), style: t.titleSmall!.copyWith(color: PsbcColors.warning)),
          const SizedBox(height: 4),
          Text(note, style: t.bodyLarge),
        ],
      ),
    );
  }
}

/// "Your representative request was updated" banner on the record screen.
class ProxyNoticeBanner extends StatelessWidget {
  const ProxyNoticeBanner({super.key, required this.notice});
  final ProxyNotice notice;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: PsbcColors.warningBg,
          borderRadius: BorderRadius.circular(PsbcRadii.lg),
          border: Border.all(color: PsbcColors.warningBorder, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.notifications_active_rounded, color: PsbcColors.warning, size: 32),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(notice.title),
                    style: t.titleLarge!.copyWith(color: PsbcColors.warning, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(context.tr(notice.message), style: t.bodyLarge!.copyWith(color: PsbcColors.text)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- page frame

/// Scroll page with a large back bar, used by every proxy screen.
class _ProxyPage extends StatelessWidget {
  const _ProxyPage({required this.title, required this.children, this.onBack});
  final String title;
  final List<Widget> children;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Material(
                    color: PsbcColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(PsbcRadii.xl),
                      side: const BorderSide(color: PsbcColors.border),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(PsbcRadii.xl),
                      onTap: onBack ?? () => Navigator.of(context).maybePop(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: const BoxDecoration(color: PsbcColors.mint, shape: BoxShape.circle),
                              child: const Icon(Icons.arrow_back_rounded, color: PsbcColors.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Text(context.tr('Back'), style: t.titleMedium)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(title, style: t.headlineSmall!.copyWith(color: PsbcColors.primaryInk, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 16),
                  ...children,
                  const SizedBox(height: 30),
                  const OscaFooter(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _checkLine(BuildContext context, String text, {IconData icon = Icons.check_circle}) {
  final t = Theme.of(context).textTheme;
  return Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(color: PsbcColors.cream, borderRadius: BorderRadius.circular(PsbcRadii.md)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: PsbcColors.primary, size: 26),
        const SizedBox(width: 12),
        Expanded(child: Text(context.tr(text), style: t.bodyLarge!.copyWith(color: PsbcColors.primaryInk))),
      ],
    ),
  );
}

// ---------------------------------------------------------------- intro

/// Who can be a representative and what they will need, before the form.
class ProxyIntroScreen extends StatelessWidget {
  const ProxyIntroScreen({super.key, required this.login});
  final SeniorLogin login;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _ProxyPage(
      title: context.tr('Request a representative'),
      children: [
        Text(
          context.tr(
            'A representative is one trusted person who may claim your pension for you when you are too ill or weak to go to the payout.',
          ),
          style: t.bodyLarge,
        ),
        const SizedBox(height: 18),
        Text(context.tr('Who can be your representative'), style: t.titleMedium),
        const SizedBox(height: 10),
        _checkLine(context, 'Your husband or wife, child, grandchild, brother or sister, parent, or in-law.'),
        _checkLine(
          context,
          'Another person may be allowed, but OSCA will ask for a barangay caretaker certificate.',
          icon: Icons.info_outline_rounded,
        ),
        _checkLine(context, 'You can have only one representative.', icon: Icons.person_rounded),
        const SizedBox(height: 14),
        Text(context.tr('Official requirements (Bedridden Representative)'), style: t.titleMedium),
        const SizedBox(height: 6),
        Text(
          context.tr('Prepare these first. In step 4 you send a photo of each one; the originals are brought to OSCA later.'),
          style: t.bodyLarge,
        ),
        const SizedBox(height: 10),
        for (final (i, r) in requirements.indexed)
          _checkLine(context, '${i + 1}. ${context.tr(r.title)}', icon: Icons.description_outlined),
        OutlinedButton.icon(
          onPressed: () => showRequirementsDialog(context),
          icon: const Icon(Icons.list_alt_rounded, size: 26),
          label: Text(context.tr('See the full requirements')),
        ),
        const SizedBox(height: 14),
        InfoNotice(
          large: true,
          icon: Icons.schedule_rounded,
          title: context.tr('4 short steps'),
          message: context.tr(
            'The senior, the representative, a check of the details, then the documents. OSCA staff will review your request.',
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => Navigator.of(
            context,
          ).pushReplacement(MaterialPageRoute(builder: (_) => ProxyFormScreen(login: login))),
          icon: const Icon(Icons.arrow_forward_rounded, size: 26),
          label: Text(context.tr('Start')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- form

/// The 3-step request form. With [fix] it corrects a request marked Incomplete.
class ProxyFormScreen extends ConsumerStatefulWidget {
  const ProxyFormScreen({super.key, required this.login, this.fix});
  final SeniorLogin login;
  final SeniorProxyRequest? fix;

  @override
  ConsumerState<ProxyFormScreen> createState() => _ProxyFormScreenState();
}

class _ProxyFormScreenState extends ConsumerState<ProxyFormScreen> {
  int _step = 0;
  String? _condition;
  bool _homeVisit = false;
  String? _relationship;
  String? _idType;
  bool _confirmed = false;
  bool _sending = false;
  Map<String, String> _errors = {};
  String? _error;

  /// Step 4: files chosen on the phone, by requirement.
  final Map<String, List<PickedDoc>> _picked = {};
  Set<String> _missing = {};
  bool _shownRequirements = false;

  /// Set once the request itself was saved (a retry then only sends files).
  String? _reference;
  String? _progress;
  final _details = TextEditingController();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _idNumber = TextEditingController();

  static const _stepOf = {
    'condition': 0,
    'condition_details': 0,
    'rep_name': 1,
    'relationship': 1,
    'rep_mobile': 1,
    'id_type': 1,
    'id_number': 1,
    'confirmed': 3,
  };

  @override
  void initState() {
    super.initState();
    final f = widget.fix;
    if (f != null) {
      _condition = conditionCodes.contains(f.condition) ? f.condition : null;
      _details.text = f.conditionDetails;
      _homeVisit = f.homeVisit;
      _name.text = f.repName;
      _relationship = relationshipCodes.contains(f.relationship) ? f.relationship : null;
      if (!f.repMobile.contains('*')) _mobile.text = f.repMobile;
      _idType = idTypes.contains(f.idType) ? f.idType : null;
    }
  }

  @override
  void dispose() {
    _details.dispose();
    _name.dispose();
    _mobile.dispose();
    _idNumber.dispose();
    super.dispose();
  }

  /// Same rules as the server, checked before moving on.
  Map<String, String> _check(int step) {
    final e = <String, String>{};
    if (step == 0) {
      if (_condition == null) e['condition'] = "Choose the senior's condition.";
      if (_condition == 'OTHER' && _details.text.trim().isEmpty) {
        e['condition_details'] = "Describe the senior's condition.";
      }
    } else if (step == 1) {
      if (_name.text.trim().isEmpty) e['rep_name'] = "Enter the representative's full name.";
      if (_relationship == null) e['relationship'] = 'Choose the relationship.';
      final digits = _mobile.text.replaceAll(RegExp(r'\D'), '');
      final okMobile =
          (digits.length == 11 && digits.startsWith('09')) || (digits.length == 12 && digits.startsWith('639'));
      if (!okMobile) e['rep_mobile'] = 'Enter a mobile number like 09171234567.';
      if (_idType == null) e['id_type'] = "Choose the representative's valid ID.";
      final id = _idNumber.text.replaceAll(RegExp(r'[\s-]'), '');
      if (id.length < 4 || id.length > 30) e['id_number'] = 'Enter the ID number exactly as printed.';
    } else if (step == 3 && !_confirmed) {
      e['confirmed'] = 'Please confirm that the information is true.';
    }
    return e;
  }

  void _next() {
    final e = _check(_step);
    setState(() {
      _errors = e;
      _error = null;
      if (e.isEmpty) _step++;
    });
    // The official list pops up once, when the documents step opens.
    if (e.isEmpty && _step == 3 && !_shownRequirements) {
      _shownRequirements = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showRequirementsDialog(context);
      });
    }
  }

  void _back() {
    if (_step == 0 || _sending) {
      Navigator.of(context).maybePop();
    } else {
      setState(() {
        _step--;
        _errors = {};
        _error = null;
      });
    }
  }

  Map<String, Object?> get _form => {
    'condition': _condition,
    'condition_details': _details.text.trim(),
    'home_visit': _homeVisit,
    'rep_name': _name.text.trim(),
    'relationship': _relationship,
    'rep_mobile': _mobile.text.trim(),
    'id_type': _idType,
    'id_number': _idNumber.text.trim(),
    'confirmed': _confirmed,
  };

  /// A new request is saved first and its files sent after. A fixed request
  /// sends its new files first, then goes back to OSCA, so staff never see it
  /// half done. If a file fails, Send again only sends what is left.
  Future<void> _send() async {
    final e = _check(3);
    final missing = missingRequirements(_picked, widget.fix?.files ?? const []);
    if (e.isNotEmpty || missing.isNotEmpty) {
      setState(() {
        _errors = e;
        _missing = missing;
        _error = missing.isEmpty ? null : 'Please add a photo or file for every required document.';
      });
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
      _errors = {};
      _missing = {};
    });
    final resubmit = widget.fix != null;
    final api = ref.read(lookupApiProvider);
    Future<void> submit() async {
      final res = await api.submitProxyRequest(
        oscaId: widget.login.oscaId,
        birthDate: widget.login.birthDate,
        resubmit: resubmit,
        form: _form,
      );
      _reference = res['reference_no'] as String? ?? '';
    }

    Future<void> upload() => uploadPicked(
      ref,
      widget.login,
      _picked,
      onProgress: (done, total) {
        if (mounted && done < total) {
          setState(() => _progress = context.tr('Sending {done} of {total}…', {'done': done + 1, 'total': total}));
        }
      },
    );

    try {
      if (resubmit) {
        await upload();
        if (_reference == null) await submit();
      } else {
        if (_reference == null) await submit();
        await upload();
      }
      if (!mounted) return;
      ref.read(proxyWatchProvider).remember(widget.login.oscaId, 'REQ:FOR_REVIEW');
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) =>
              ProxySuccessScreen(login: widget.login, referenceNo: _reference ?? widget.fix!.referenceNo, resubmit: resubmit),
        ),
      );
    } on ApiException catch (err) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _progress = null;
        if (err.fields.isNotEmpty) {
          _errors = err.fields;
          _step = err.fields.keys.map((k) => _stepOf[k] ?? 3).reduce((a, b) => a < b ? a : b);
        } else if (err.isNetwork) {
          _error = 'No internet connection. Please check your mobile data or Wi-Fi and try again.';
        } else if (err.isRateLimited) {
          _error = 'Too many requests today. Please try again tomorrow or visit the OSCA office.';
        } else {
          _error = err.message.isEmpty ? 'Something went wrong. Please try again.' : err.message;
        }
        if (_reference != null && !resubmit) {
          _error = '${context.tr(_error ?? '')} ${context.tr('Your request was saved. Tap Send again to send the remaining files.')}';
        }
      });
    }
  }

  String? _err(String key) => _errors[key] == null ? null : context.tr(_errors[key]!);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final titles = ["The senior's condition", 'The representative', 'Check the details', 'Send the documents'];
    return PopScope(
      canPop: _step == 0 && !_sending,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: _ProxyPage(
        title: context.tr(widget.fix != null ? 'Fix your request' : 'Request a representative'),
        onBack: _back,
        children: [
          Text(
            context.tr('Step {n} of 4', {'n': _step + 1}),
            style: t.titleMedium!.copyWith(color: PsbcColors.textMuted),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(PsbcRadii.pill),
            child: LinearProgressIndicator(
              value: (_step + 1) / 4,
              minHeight: 10,
              backgroundColor: PsbcColors.mint,
              color: PsbcColors.primary,
            ),
          ),
          const SizedBox(height: 14),
          Text(context.tr(titles[_step]), style: t.titleLarge!.copyWith(color: PsbcColors.primaryInk)),
          const SizedBox(height: 14),
          if (widget.fix != null && widget.fix!.staffNote.isNotEmpty && _step == 0) ...[
            _NoteBox(note: widget.fix!.staffNote),
            const SizedBox(height: 14),
          ],
          ...switch (_step) {
            0 => _conditionStep(context),
            1 => _representativeStep(context),
            2 => _reviewStep(context),
            _ => _documentsStep(context),
          },
          if (_error != null) ...[
            const SizedBox(height: 14),
            Semantics(
              liveRegion: true,
              child: InfoNotice(
                large: true,
                icon: Icons.error_outline,
                title: context.tr(_error!),
                background: PsbcColors.dangerBg,
                foreground: PsbcColors.danger,
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (_step < 3)
            FilledButton.icon(
              onPressed: _next,
              icon: const Icon(Icons.arrow_forward_rounded, size: 26),
              label: Text(context.tr('Next')),
            )
          else
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                    )
                  : const Icon(Icons.send_rounded, size: 26),
              label: Text(
                _progress ??
                    context.tr(
                      _sending
                          ? 'Sending…'
                          : _reference != null
                          ? 'Send again'
                          : 'Send request',
                    ),
              ),
            ),
          if (_step > 0) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _sending ? null : _back,
              icon: const Icon(Icons.arrow_back_rounded, size: 26),
              label: Text(context.tr('Back')),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _conditionStep(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return [
      Text(context.tr('Why can the senior not go to the payout?'), style: t.bodyLarge),
      const SizedBox(height: 10),
      for (final c in conditionCodes)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _ChoiceTile(
            label: conditionText(context, c),
            selected: _condition == c,
            onTap: () => setState(() {
              _condition = c;
              _errors.remove('condition');
            }),
          ),
        ),
      if (_err('condition') != null) _FieldError(_err('condition')!),
      const SizedBox(height: 6),
      TextField(
        controller: _details,
        maxLength: 200,
        maxLines: 3,
        minLines: 2,
        style: t.bodyLarge,
        decoration: InputDecoration(
          labelText: context.tr(_condition == 'OTHER' ? 'Describe the condition' : 'More details (optional)'),
          errorText: _err('condition_details'),
        ),
      ),
      const SizedBox(height: 6),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _homeVisit,
        onChanged: (v) => setState(() => _homeVisit = v),
        title: Text(context.tr('Ask OSCA staff to visit the senior at home'), style: t.bodyLarge),
      ),
    ];
  }

  List<Widget> _representativeStep(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final flagged = _relationship != null && !secondDegreeCodes.contains(_relationship);
    return [
      TextField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        style: t.bodyLarge,
        decoration: InputDecoration(
          labelText: context.tr('Full name of the representative'),
          errorText: _err('rep_name'),
        ),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        initialValue: _relationship,
        isExpanded: true,
        style: t.bodyLarge,
        decoration: InputDecoration(
          labelText: context.tr('Relationship to the senior'),
          errorText: _err('relationship'),
        ),
        items: [
          for (final r in relationshipCodes)
            DropdownMenuItem(value: r, child: Text(relationshipText(context, r))),
        ],
        onChanged: (v) => setState(() => _relationship = v),
      ),
      if (flagged) ...[
        const SizedBox(height: 12),
        InfoNotice(
          large: true,
          icon: Icons.info_outline_rounded,
          title: context.tr('OSCA will ask for a barangay caretaker certificate'),
          message: context.tr('This person is not a close relative. OSCA staff will decide.'),
          background: PsbcColors.warningBg,
          foreground: PsbcColors.warning,
        ),
      ],
      const SizedBox(height: 16),
      TextField(
        controller: _mobile,
        keyboardType: TextInputType.phone,
        style: t.bodyLarge,
        decoration: InputDecoration(
          labelText: context.tr("Representative's mobile number"),
          hintText: '09XX XXX XXXX',
          errorText: _err('rep_mobile'),
        ),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<String>(
        initialValue: _idType,
        isExpanded: true,
        style: t.bodyLarge,
        decoration: InputDecoration(
          labelText: context.tr("Representative's valid ID"),
          errorText: _err('id_type'),
        ),
        items: [for (final id in idTypes) DropdownMenuItem(value: id, child: Text(id))],
        onChanged: (v) => setState(() => _idType = v),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _idNumber,
        style: t.bodyLarge,
        decoration: InputDecoration(
          labelText: context.tr('ID number'),
          helperText: context.tr('Only the last 4 characters are kept.'),
          helperMaxLines: 2,
          errorText: _err('id_number'),
        ),
      ),
    ];
  }

  List<Widget> _reviewStep(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final id = _idNumber.text.replaceAll(RegExp(r'[\s-]'), '');
    final last4 = id.length >= 4 ? id.substring(id.length - 4) : id;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.tr(label), style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted)),
          Text(value, style: t.titleMedium!.copyWith(color: PsbcColors.primaryInk)),
        ],
      ),
    );
    return [
      PsbcCard(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row('Condition', [
              conditionText(context, _condition ?? ''),
              if (_details.text.trim().isNotEmpty) _details.text.trim(),
            ].join(': ')),
            row('Home visit', context.tr(_homeVisit ? 'Yes' : 'No')),
            row('Representative', _name.text.trim()),
            row('Relationship', relationshipText(context, _relationship ?? '')),
            row('Mobile number', _mobile.text.trim()),
            row('Valid ID', '${_idType ?? ''} ···· $last4'),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Text(context.tr('If something is wrong, tap Back to change it.'), style: t.bodyLarge),
    ];
  }

  List<Widget> _documentsStep(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return [
      Text(
        context.tr('Take a clear photo of each document, or choose a PDF or Word file.'),
        style: t.bodyLarge,
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => showRequirementsDialog(context),
        icon: const Icon(Icons.list_alt_rounded, size: 26),
        label: Text(context.tr('See the full requirements')),
      ),
      const SizedBox(height: 14),
      DocumentsEditor(
        picked: _picked,
        sent: widget.fix?.files ?? const [],
        missing: _missing,
        enabled: !_sending,
        onChanged: () => setState(() {
          _missing = missingRequirements(_picked, widget.fix?.files ?? const []).intersection(_missing);
        }),
      ),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _confirmed,
        onChanged: _sending
            ? null
            : (v) => setState(() {
                _confirmed = v ?? false;
                _errors.remove('confirmed');
              }),
        title: Text(
          context.tr('I confirm that this information is true and that I chose this person myself.'),
          style: t.bodyLarge,
        ),
      ),
      if (_err('confirmed') != null) _FieldError(_err('confirmed')!),
    ];
  }
}

/// A large selectable option (at least 64 px tall).
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? PsbcColors.mint : PsbcColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(PsbcRadii.md),
        side: BorderSide(color: selected ? PsbcColors.primary : PsbcColors.border, width: selected ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(PsbcRadii.md),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  color: PsbcColors.primary,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(label, style: Theme.of(context).textTheme.titleMedium)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: PsbcColors.danger)),
  );
}

// ---------------------------------------------------------------- success

class ProxySuccessScreen extends StatelessWidget {
  const ProxySuccessScreen({super.key, required this.login, required this.referenceNo, this.resubmit = false});
  final SeniorLogin login;
  final String referenceNo;
  final bool resubmit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _ProxyPage(
      title: context.tr(resubmit ? 'Your fixed request was sent' : 'Your request was sent'),
      children: [
        const Center(child: Icon(Icons.check_circle_rounded, color: PsbcColors.success, size: 88)),
        const SizedBox(height: 14),
        Center(child: Text(context.tr('Reference no.'), style: t.titleMedium!.copyWith(color: PsbcColors.textMuted))),
        Center(
          child: SelectableText(
            referenceNo,
            style: t.headlineMedium!.copyWith(color: PsbcColors.primary, fontWeight: FontWeight.w900),
          ),
        ),
        const SizedBox(height: 20),
        Text(context.tr('What happens next'), style: t.titleMedium),
        const SizedBox(height: 10),
        _checkLine(context, 'OSCA staff will review your request.', icon: Icons.fact_check_outlined),
        _checkLine(context, 'Open this app again to see the result.', icon: Icons.phone_android_rounded),
        _checkLine(
          context,
          'When it is approved, your representative brings the documents to the OSCA office.',
          icon: Icons.description_outlined,
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () => Navigator.of(
            context,
          ).pushReplacement(MaterialPageRoute(builder: (_) => ProxyStatusScreen(login: login))),
          icon: const Icon(Icons.timeline_rounded, size: 26),
          label: Text(context.tr('See request status')),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.home_rounded, size: 26),
          label: Text(context.tr('Back to my record')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- status

/// The latest request, OSCA's note, the fix button and the timeline.
class ProxyStatusScreen extends ConsumerWidget {
  const ProxyStatusScreen({super.key, required this.login});
  final SeniorLogin login;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final status = ref.watch(proxyStatusProvider(login));
    return _ProxyPage(
      title: context.tr('Representative request'),
      children: [
        ...status.when(
          loading: () => [
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          ],
          error: (e, _) => [
            InfoNotice(
              large: true,
              icon: Icons.error_outline,
              title: context.tr(
                e is ApiException && e.isNetwork
                    ? 'No internet connection. Please check your mobile data or Wi-Fi and try again.'
                    : 'Something went wrong. Please try again.',
              ),
              background: PsbcColors.dangerBg,
              foreground: PsbcColors.danger,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => ref.invalidate(proxyStatusProvider(login)),
              icon: const Icon(Icons.refresh_rounded, size: 26),
              label: Text(context.tr('Try again')),
            ),
          ],
          data: (s) {
            final r = s.request;
            if (r == null) {
              return [
                Text(context.tr('You have not sent a representative request yet.'), style: t.bodyLarge),
              ];
            }
            final code = s.proxy != null && s.proxy!.stage.isNotEmpty
                ? 'STAGE:${s.proxy!.stage}'
                : 'REQ:${r.status}';
            return [
              BigStatusPill(code),
              const SizedBox(height: 12),
              Text(
                '${context.tr('Reference no.')} ${r.referenceNo}',
                style: t.titleMedium!.copyWith(color: PsbcColors.primaryInk),
              ),
              if (r.submittedAt != null)
                Text(
                  '${context.tr('Sent on')} ${Fmt.dateTime(r.submittedAt)}',
                  style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
                ),
              const SizedBox(height: 12),
              Text(context.tr(ProxyNotice(code, DateTime.now()).message), style: t.bodyLarge),
              if ((r.status == 'INCOMPLETE' || r.status == 'DENIED') && r.staffNote.isNotEmpty) ...[
                const SizedBox(height: 14),
                _NoteBox(note: r.staffNote),
              ],
              if (r.status == 'INCOMPLETE') ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => ProxyFormScreen(login: login, fix: r)),
                  ),
                  icon: const Icon(Icons.edit_rounded, size: 26),
                  label: Text(context.tr('Fix and send again')),
                ),
              ],
              const SizedBox(height: 18),
              PsbcCard(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(context.tr('Representative'), style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted)),
                    Text(r.repName, style: t.titleLarge!.copyWith(color: PsbcColors.primaryInk)),
                    Text(relationshipText(context, r.relationship), style: t.bodyLarge),
                    if (r.repMobile.isNotEmpty) Text(r.repMobile, style: t.bodyLarge),
                    if (r.idType.isNotEmpty) Text('${r.idType} ···· ${r.idLast4}', style: t.bodyLarge),
                  ],
                ),
              ),
              if (code == 'STAGE:AWAITING_DOCUMENTS') ...[
                const SizedBox(height: 18),
                Text(context.tr('Bring these to the OSCA office'), style: t.titleMedium),
                const SizedBox(height: 10),
                const RequirementsList(bring: true),
              ],
              if (r.source == 'APP' && r.status != 'VERIFIED') ...[
                const SizedBox(height: 18),
                Text(context.tr('Documents you sent'), style: t.titleMedium),
                const SizedBox(height: 10),
                SentDocumentsSummary(files: r.files),
                if (r.status == 'FOR_REVIEW')
                  OutlinedButton.icon(
                    onPressed: () async {
                      final sent = await Navigator.of(context).push<bool>(
                        MaterialPageRoute(builder: (_) => ProxyAddDocumentsScreen(login: login, sent: r.files)),
                      );
                      if (sent == true) ref.invalidate(proxyStatusProvider(login));
                    },
                    icon: const Icon(Icons.cloud_upload_outlined, size: 26),
                    label: Text(context.tr('Send documents')),
                  ),
              ],
              const SizedBox(height: 18),
              Text(context.tr('Timeline'), style: t.titleMedium),
              const SizedBox(height: 10),
              for (final (i, e) in r.timeline.reversed.indexed)
                _TimelineRow(event: e, first: i == 0, last: i == r.timeline.length - 1),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => ref.invalidate(proxyStatusProvider(login)),
                icon: const Icon(Icons.refresh_rounded, size: 26),
                label: Text(context.tr('Check again')),
              ),
            ];
          },
        ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.event, required this.first, required this.last});
  final ProxyEvent event;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  margin: const EdgeInsets.only(top: 4),
                  decoration: BoxDecoration(
                    color: first ? PsbcColors.primary : PsbcColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: PsbcColors.primary, width: 2),
                  ),
                ),
                if (!last) Expanded(child: Container(width: 2, color: PsbcColors.borderStrong)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(eventText(context, event.type), style: t.titleMedium),
                  Text(Fmt.dateTime(event.at), style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted)),
                  if (event.note.isNotEmpty) Text(event.note, style: t.bodyLarge),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- notices

/// Changes of the representative request this phone noticed (newest first).
class ProxyNoticesScreen extends ConsumerWidget {
  const ProxyNoticesScreen({super.key, required this.oscaId});
  final String oscaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final notices = ref.read(proxyWatchProvider).notices(oscaId);
    return _ProxyPage(
      title: context.tr('Notices'),
      children: [
        if (notices.isEmpty) Text(context.tr('No notices yet.'), style: t.bodyLarge),
        for (final n in notices)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: PsbcCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr(n.title), style: t.titleMedium!.copyWith(color: PsbcColors.primaryInk)),
                  const SizedBox(height: 4),
                  Text(context.tr(n.message), style: t.bodyLarge),
                  const SizedBox(height: 6),
                  Text(Fmt.dateTime(n.at), style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
