import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

/// A file chosen for restore.
typedef PickedBackup = ({String name, Uint8List bytes});

/// Settings card (OSCA Head only): "Export full backup" and "Restore from backup".
///
/// The browser file functions are passed in, so this widget has no web-only
/// imports and can be tested.
class BackupSection extends ConsumerStatefulWidget {
  const BackupSection({super.key, required this.pickFile, required this.saveFile});

  final Future<PickedBackup?> Function() pickFile;
  final void Function(DownloadedFile file) saveFile;

  @override
  ConsumerState<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends ConsumerState<BackupSection> {
  /// True only while the file is being restored (not while choosing or confirming).
  bool _restoring = false;

  Future<void> _export() async {
    try {
      final file = await ref.read(apiProvider).exportBackup();
      widget.saveFile(file);
      ref.invalidate(backupStatusProvider);
      ref.invalidate(summaryProvider);
      if (mounted) toast(context, 'Backup downloaded: ${file.name}. Keep it somewhere safe.');
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    }
  }

  Future<void> _restore() async {
    final file = await widget.pickFile();
    if (file == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmRestoreDialog(fileName: file.name),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _restoring = true);
    RestoreResult? result;
    try {
      result = await ref.read(apiProvider).restoreBackup(file.name, file.bytes);
      ref.refreshData();
    } catch (e) {
      if (mounted) toast(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
    if (result != null && mounted) {
      await showDialog<void>(context: context, builder: (_) => _RestoreResultDialog(result: result!));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final status = ref.watch(backupStatusProvider);
    final last = status.value?.lastBackup;
    final restored = status.value?.lastRestore;
    return SectionCard(
      header: SectionHeader(
        title: 'Full backup',
        subtitle: 'All records in one Excel file. Passwords and sign-in tokens are never included. '
            'Both actions are recorded in the audit log.',
        actions: [
          OutlinedButton.icon(
            onPressed: _restoring ? null : _restore,
            icon: _restoring
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.settings_backup_restore_rounded, size: 18),
            label: Text(_restoring ? 'Restoring…' : 'Restore from backup'),
          ),
          BusyButton(label: 'Export full backup', icon: Icons.download_rounded, onPressed: _restoring ? null : _export),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.history_rounded),
            title: const Text('Last backup'),
            subtitle: Text(
              status.hasError && status.value == null
                  ? 'Unavailable right now'
                  : last == null
                  ? 'No backup has been made yet'
                  : '${Fmt.dateTime(last.at)} by ${last.byName} · ${Fmt.count(last.rows)} rows',
            ),
          ),
          if (restored != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.restore_rounded),
              title: const Text('Last restore'),
              subtitle: Text(
                '${Fmt.dateTime(restored.at)} by ${restored.byName} · ${Fmt.count(restored.rows)} rows added',
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'Restore only adds what is missing. Records already in the system are never changed or duplicated. '
            'Restored staff accounts have no password: reset it in Staff Accounts.',
            style: t.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Asks the OSCA Head to type RESTORE before anything is sent.
class _ConfirmRestoreDialog extends StatefulWidget {
  const _ConfirmRestoreDialog({required this.fileName});
  final String fileName;

  @override
  State<_ConfirmRestoreDialog> createState() => _ConfirmRestoreDialogState();
}

class _ConfirmRestoreDialogState extends State<_ConfirmRestoreDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ready = _text.text.trim() == 'RESTORE';
    return FormDialog(
      title: 'Restore from backup?',
      icon: Icons.settings_backup_restore_rounded,
      width: 480,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCEL')),
        FilledButton(
          onPressed: ready ? () => Navigator.pop(context, true) : null,
          child: const Text('Restore'),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('File: ${widget.fileName}', style: t.titleSmall),
          const SizedBox(height: 10),
          Text(
            'Records in this backup that are missing from the system will be added. '
            'Records that already exist are kept exactly as they are, and nothing is duplicated. '
            'This can take a few minutes.',
            style: t.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _text,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Type RESTORE to confirm'),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
    );
  }
}

class _RestoreResultDialog extends StatelessWidget {
  const _RestoreResultDialog({required this.result});
  final RestoreResult result;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FormDialog(
      title: 'Restore finished',
      icon: Icons.check_circle_outline_rounded,
      width: 480,
      actions: [FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (result.backupCreatedAt != null)
            Text('Backup made ${Fmt.dateTime(result.backupCreatedAt)}', style: t.bodySmall),
          for (final (label, value) in [
            ('Rows added', result.inserted),
            ('Already in the system (kept)', result.alreadyPresent),
            ('Skipped: OSCA ID, username or email now used by another record', result.skippedConflict),
            ('Could not be read', result.invalid),
          ])
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(label),
              trailing: Text(Fmt.count(value), style: t.titleSmall),
            ),
          if (result.problems.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Problems', style: t.titleSmall),
            for (final p in result.problems) Text('• $p', style: t.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// How old a backup may get before the dashboard asks for a new one.
const backupWarnAfter = Duration(days: 7);

/// "Last backup: …" under the dashboard title. Amber when there is no backup or
/// it is older than [backupWarnAfter]; the OSCA Head can tap it to open Settings.
class LastBackupNote extends ConsumerWidget {
  const LastBackupNote({super.key, this.onOpenSettings, this.now});

  final VoidCallback? onOpenSettings;
  final DateTime? now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(summaryProvider).value;
    if (summary == null) return const SizedBox.shrink();
    final last = summary.lastBackup;
    final at = last?.at;
    final stale = at == null || (now ?? DateTime.now()).difference(at) > backupWarnAfter;
    final text = at == null
        ? 'Last backup: none yet'
        : 'Last backup: ${Fmt.dateTime(at)}${last!.byName.isEmpty ? '' : ' by ${last.byName}'}';
    final color = stale ? const Color(0xFF8A5A0B) : PsbcColors.textMuted;
    final isAdmin = ref.watch(profileProvider)?.isAdmin ?? false;
    final note = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(stale ? Icons.warning_amber_rounded : Icons.cloud_done_outlined, size: 16, color: color),
        const SizedBox(width: 6),
        Text(text, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: color)),
      ],
    );
    if (!isAdmin || onOpenSettings == null) return note;
    return Tooltip(
      message: 'Open Settings to export a full backup',
      child: InkWell(borderRadius: BorderRadius.circular(6), onTap: onOpenSettings, child: note),
    );
  }
}
