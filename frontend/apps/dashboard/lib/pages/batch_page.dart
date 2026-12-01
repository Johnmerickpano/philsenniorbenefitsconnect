import 'package:flutter/material.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../ui.dart';
import '../widgets/batch_panel.dart';

class BatchPage extends StatelessWidget {
  const BatchPage({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionCard(
        header: SectionHeader(
          title: context.tr('Masterlists and reports'),
          subtitle: context.tr('Import or export masterlists and prepare quarterly or liquidation reports.'),
        ),
        child: const BatchPanel(),
      ),
      const SizedBox(height: 20),
      InfoNotice(
        icon: Icons.info_outline,
        title: context.tr('How imports work'),
        message: context.tr(
          'Each row is checked (required fields, age 60+, barangay, unique OSCA ID) and compared with existing records for possible duplicates. You see the result before anything is saved. The same file cannot be imported twice.',
        ),
      ),
    ],
  );
}
