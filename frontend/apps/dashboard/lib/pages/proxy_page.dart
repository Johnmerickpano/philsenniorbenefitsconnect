import 'package:flutter/material.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../ui.dart';
import '../widgets/proxy_panel.dart';

class ProxyPage extends StatelessWidget {
  const ProxyPage({super.key});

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
          label: Text(context.tr('Register proxy')),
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
