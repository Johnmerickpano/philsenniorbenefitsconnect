import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../web_files.dart';
import '../widgets/backup_section.dart';

/// Admin only: review rules, (read-only) security policy, full backup and restore.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  double? _threshold;
  Set<String>? _verify;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AsyncValueView<Json>(
      value: ref.watch(settingsProvider),
      onRetry: () => ref.invalidate(settingsProvider),
      builder: (context, s) {
        _threshold ??= (s['duplicate_match_threshold'] as num? ?? 80).toDouble();
        _verify ??= {...(s['statuses_requiring_verification'] as List? ?? []).map((e) => '$e')};
        final security = (s['security'] as Map?)?.cast<String, dynamic>() ?? {};
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionCard(
              header: SectionHeader(
                title: context.tr('Settings'),
                subtitle: context.tr('Review rules used by the whole OSCA team. Changes are audit-logged.'),
                actions: [
                  BusyButton(
                    label: context.tr('Save settings'),
                    icon: Icons.check,
                    onPressed: () async {
                      try {
                        await ref.read(apiProvider).saveSettings({
                          'duplicate_match_threshold': _threshold!.round(),
                          'statuses_requiring_verification': _verify!.toList(),
                        });
                        ref.refreshData();
                        if (context.mounted) toast(context, context.tr('Settings saved.'));
                      } catch (e) {
                        if (context.mounted) toast(context, errorText(e), error: true);
                      }
                    },
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('Possible duplicate threshold'), style: t.titleMedium),
                  Text(
                    context.tr('Records that match an existing record at or above this score are flagged for review.'),
                    style: t.bodySmall,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Slider(
                          value: _threshold!,
                          min: 50,
                          max: 100,
                          divisions: 50,
                          label: '${_threshold!.round()}%',
                          onChanged: (v) => setState(() => _threshold = v),
                        ),
                      ),
                      SizedBox(width: 56, child: Text('${_threshold!.round()}%', style: t.titleMedium)),
                    ],
                  ),
                  const Divider(height: 32),
                  Text(context.tr('Status changes that need verification'), style: t.titleMedium),
                  Text(
                    context.tr(
                      'Changing a record to these statuses sends it to the Review Queue instead of applying immediately.',
                    ),
                    style: t.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final status in ref.watch(metaProvider).value?.statuses ?? <String>[])
                        FilterChip(
                          label: Text(statusLabel(context, status)),
                          selected: _verify!.contains(status),
                          onSelected: (on) => setState(() => on ? _verify!.add(status) : _verify!.remove(status)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SectionCard(
              header: SectionHeader(
                title: context.tr('Sign-in and lookup policy'),
                subtitle: context.tr('Set by the server administrator in the environment (.env).'),
              ),
              child: Column(
                children: [
                  for (final (label, value) in [
                    ('Failed sign-ins before lockout', '${security['max_failed_logins'] ?? '—'}'),
                    ('Lockout duration', '${security['lock_duration_minutes'] ?? '—'} min'),
                    ('Access token lifetime', '${security['access_token_minutes'] ?? '—'} min'),
                    ('Refresh token lifetime', '${security['refresh_token_hours'] ?? '—'} h'),
                    ('App lookups per OSCA ID per hour', '${security['public_lookup_max_per_hour'] ?? '—'}'),
                  ])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.tr(label)),
                      trailing: Text(value, style: t.titleSmall),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            BackupSection(
              pickFile: () async {
                final file = await pickXlsx();
                return file == null ? null : (name: file.name, bytes: file.bytes);
              },
              saveFile: saveFile,
            ),
          ],
        );
      },
    );
  }
}
