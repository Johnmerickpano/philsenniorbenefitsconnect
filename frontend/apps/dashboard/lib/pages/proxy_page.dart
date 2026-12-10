import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../widgets/proxy_panel.dart';
import 'proxy_requests_page.dart';

/// Proxy & Bedridden: online requests from the senior app and the registry of
/// authorized representatives, as two tabs of one page.
///
/// `/proxies?tab=requests` opens the requests tab; `&id=<request>` also opens
/// that request's review (links from the bell and the overview card).
class ProxyPage extends ConsumerWidget {
  const ProxyPage({super.key, this.tab, this.openId});
  final String? tab;
  final String? openId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = tab == 'requests' || (openId?.isNotEmpty ?? false);
    final waiting = ref.watch(proxyRequestCountsProvider).value?['FOR_REVIEW'] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: true,
                icon: const Icon(Icons.how_to_reg_outlined, size: 18),
                label: Text(
                  waiting > 0
                      ? '${context.tr('Online requests')} (${Fmt.count(waiting)})'
                      : context.tr('Online requests'),
                ),
              ),
              ButtonSegment(
                value: false,
                icon: const Icon(Icons.personal_injury_outlined, size: 18),
                label: Text(context.tr('Registered representatives')),
              ),
            ],
            selected: {requests},
            onSelectionChanged: (s) => context.go(s.first ? '/proxies?tab=requests' : '/proxies'),
          ),
        ),
        const SizedBox(height: 16),
        if (requests) ProxyRequestsPage(openId: openId) else const _Registry(),
      ],
    );
  }
}

class _Registry extends StatelessWidget {
  const _Registry();

  @override
  Widget build(BuildContext context) => SectionCard(
    header: SectionHeader(
      badge: const RestrictedBadge(),
      title: context.tr('Authorized representatives'),
      subtitle: context.tr('Tap a row to view full details (audit-logged) and verify supporting documents.'),
      actions: [
        FilledButton.icon(
          onPressed: () => showRegisterProxy(context),
          icon: const Icon(Icons.person_add_alt_outlined, size: 18),
          label: Text(context.tr('Register walk-in')),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ProxyList(),
        const SizedBox(height: 8),
        InfoNotice(
          icon: Icons.shield_outlined,
          title: context.tr('Sensitive details are protected'),
          message: context.tr(
            'Representative IDs are masked. Full details require Administrative Staff clearance and every view is audit-logged.',
          ),
        ),
      ],
    ),
  );
}
