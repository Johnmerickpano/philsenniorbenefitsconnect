import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../widgets/proxy_request_panel.dart';

const _tabs = [
  ('FOR_REVIEW', 'For review'),
  ('INCOMPLETE', 'Incomplete'),
  ('VERIFIED', 'Verified'),
  ('DENIED', 'Denied'),
  ('ALL', 'All'),
];

/// Proxy Requests: authorized-representative requests sent from the senior app
/// (and walk-in records), reviewed by staff. [openId] opens one request's
/// review on arrival (the bell links here with ?id=).
class ProxyRequestsPage extends ConsumerStatefulWidget {
  const ProxyRequestsPage({super.key, this.openId});
  final String? openId;

  @override
  ConsumerState<ProxyRequestsPage> createState() => _ProxyRequestsPageState();
}

class _ProxyRequestsPageState extends ConsumerState<ProxyRequestsPage> {
  String _status = 'FOR_REVIEW';
  String? _barangay;
  String? _condition;
  String? _source;
  bool? _homeVisit;
  final _from = TextEditingController();
  final _to = TextEditingController();
  final _search = TextEditingController();
  String _q = '';
  int _page = 1;
  String? _opened;

  ProxyRequestsQuery get _query => (
    status: _status,
    barangay: _barangay,
    condition: _condition,
    source: _source,
    homeVisit: _homeVisit,
    from: _validDate(_from.text),
    to: _validDate(_to.text),
    q: _q,
    page: _page,
  );

  static String? _validDate(String raw) {
    final v = raw.trim();
    return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v) ? v : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _openFromLink();
  }

  @override
  void didUpdateWidget(ProxyRequestsPage old) {
    super.didUpdateWidget(old);
    _openFromLink();
  }

  void _openFromLink() {
    final id = widget.openId;
    if (id == null || id.isEmpty || id == _opened) return;
    _opened = id;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await showProxyRequestReview(context, id);
      if (mounted) context.go('/proxies?tab=requests');
    });
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _search.dispose();
    super.dispose();
  }

  void _set(VoidCallback change) => setState(() {
    change();
    _page = 1;
  });

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(proxyRequestsProvider(_query));
    final counts = ref.watch(proxyRequestCountsProvider).value ?? value.value?.counts ?? const {};
    final barangays = ref.watch(metaProvider).value?.barangays ?? const <Barangay>[];
    Widget box(double width, Widget child) => SizedBox(width: width, child: child);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          badge: const RestrictedBadge(),
          title: context.tr('Online requests'),
          subtitle: context.tr(
            'Authorized-representative requests sent from the senior app. Staff verify, ask for a fix, or deny; walk-ins registered at the office are listed as Verified.',
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (s, label) in _tabs)
              ChoiceChip(
                label: Text('${context.tr(label)}${counts.isEmpty ? '' : '  ${Fmt.count(counts[s] ?? 0)}'}'),
                selected: _status == s,
                onSelected: (_) => _set(() => _status = s),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            box(
              260,
              FormText(
                label: context.tr('Search'),
                controller: _search,
                hint: context.tr('Reference, name or OSCA ID'),
                onSubmitted: (v) => _set(() => _q = v.trim()),
                suffix: IconButton(
                  tooltip: context.tr('Search'),
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => _set(() => _q = _search.text.trim()),
                ),
              ),
            ),
            box(
              200,
              FormSelect<String?>(
                label: context.tr('Barangay'),
                value: _barangay,
                items: [(null, context.tr('All barangays')), for (final b in barangays) (b.code, b.name)],
                onChanged: (v) => _set(() => _barangay = v),
              ),
            ),
            box(
              180,
              FormSelect<String?>(
                label: context.tr('Condition'),
                value: _condition,
                items: [
                  (null, context.tr('Any condition')),
                  for (final c in ['BEDRIDDEN', 'SEVERELY_ILL', 'MOBILITY_IMPAIRED', 'OTHER'])
                    (c, conditionLabel(context, c)),
                ],
                onChanged: (v) => _set(() => _condition = v),
              ),
            ),
            box(
              150,
              FormSelect<bool?>(
                label: context.tr('Home visit'),
                value: _homeVisit,
                items: [(null, context.tr('Any')), (true, context.tr('Needed')), (false, context.tr('Not needed'))],
                onChanged: (v) => _set(() => _homeVisit = v),
              ),
            ),
            box(
              140,
              FormSelect<String?>(
                label: context.tr('Source'),
                value: _source,
                items: [(null, context.tr('Any')), ('APP', context.tr('App')), ('WALK_IN', context.tr('Walk-in'))],
                onChanged: (v) => _set(() => _source = v),
              ),
            ),
            box(
              140,
              FormText(
                label: context.tr('From'),
                controller: _from,
                hint: 'YYYY-MM-DD',
                onSubmitted: (_) => _set(() {}),
              ),
            ),
            box(
              140,
              FormText(label: context.tr('To'), controller: _to, hint: 'YYYY-MM-DD', onSubmitted: (_) => _set(() {})),
            ),
            TextButton(
              onPressed: () => _set(() {
                _barangay = _condition = _source = null;
                _homeVisit = null;
                _from.clear();
                _to.clear();
                _search.clear();
                _q = '';
              }),
              child: Text(context.tr('Clear filters')),
            ),
          ],
        ),
        const SizedBox(height: 16),
        PsbcCard(
          child: AsyncValueView<Paged<ProxyRequest>>(
            value: value,
            onRetry: () => ref.invalidate(proxyRequestsProvider(_query)),
            isEmpty: (p) => p.items.isEmpty,
            empty: EmptyState(
              icon: Icons.how_to_reg_outlined,
              title: context.tr(_status == 'FOR_REVIEW' ? 'No requests waiting for review' : 'No requests in this view'),
              message: context.tr('Requests sent from the senior app appear here.'),
            ),
            builder: (context, page) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final r in page.items) ProxyRequestCard(request: r),
                if (page.totalPages > 1)
                  Paginator(page: page.page, totalPages: page.totalPages, onPage: (p) => setState(() => _page = p)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
