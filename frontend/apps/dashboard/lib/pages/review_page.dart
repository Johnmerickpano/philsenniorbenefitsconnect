import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../widgets/review_panel.dart';

const _types = [
  (null, 'All'),
  ('POSSIBLE_DUPLICATE', 'Possible duplicates'),
  ('DECEASED_VERIFICATION', 'Deceased verification'),
  ('STATUS_CHANGE', 'Status changes'),
];

/// Review Queue: everything held until a staff member decides.
class ReviewPage extends ConsumerStatefulWidget {
  const ReviewPage({super.key});

  @override
  ConsumerState<ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<ReviewPage> {
  String? _type;

  @override
  Widget build(BuildContext context) {
    final query = (type: _type, limit: null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(
          title: context.tr('Review Queue'),
          subtitle: context.tr(
            'Possible duplicates, deceased reports and status changes are held here. Nothing changes a record until a staff member decides, and every decision is audit-logged.',
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (type, label) in _types)
              ChoiceChip(
                label: Text(context.tr(label)),
                selected: _type == type,
                selectedColor: PsbcColors.mint,
                side: const BorderSide(color: PsbcColors.border),
                onSelected: (_) => setState(() => _type = type),
              ),
          ],
        ),
        const SizedBox(height: 16),
        AsyncValueView<(List<ReviewFlag>, int)>(
          value: ref.watch(flagsProvider(query)),
          onRetry: () => ref.invalidate(flagsProvider(query)),
          isEmpty: (r) => r.$1.isEmpty,
          empty: PsbcCard(
            child: EmptyState(
              icon: Icons.task_alt_rounded,
              title: context.tr('No flagged records'),
              message: context.tr(
                'The review queue is empty. New possible duplicates and status changes will appear here.',
              ),
            ),
          ),
          builder: (context, r) =>
              ResponsiveGrid(minItemWidth: 420, max: 3, children: [for (final f in r.$1) FlagCard(flag: f)]),
        ),
      ],
    );
  }
}
