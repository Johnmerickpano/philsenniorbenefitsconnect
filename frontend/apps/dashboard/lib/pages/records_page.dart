import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../widgets/record_dialogs.dart';
import '../widgets/records_section.dart';

/// Full-page beneficiary records (25 per page). ?barangay= preselects a barangay.
class RecordsPage extends StatelessWidget {
  const RecordsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final barangay = GoRouterState.of(context).uri.queryParameters['barangay'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(context.tr('Beneficiary Records'), style: Theme.of(context).textTheme.headlineMedium)),
            FilledButton.icon(
              onPressed: () => showRecordForm(context),
              icon: const Icon(Icons.add, size: 18),
              label: Text(context.tr('Add record')),
            ),
          ],
        ),
        const SizedBox(height: 18),
        RecordsSection(pageSize: 25, initialBarangay: barangay),
      ],
    );
  }
}
