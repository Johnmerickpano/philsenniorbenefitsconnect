import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

/// Opens the administrator's "Change my password" dialog (Staff Access > own row > Manage).
Future<void> showChangeOwnPasswordDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const ChangeOwnPasswordDialog());

/// An administrator changes their own password. Administrative Staff cannot (the API
/// refuses); an administrator resets theirs instead.
class ChangeOwnPasswordDialog extends ConsumerStatefulWidget {
  const ChangeOwnPasswordDialog({super.key});

  @override
  ConsumerState<ChangeOwnPasswordDialog> createState() => _ChangeOwnPasswordDialogState();
}

class _ChangeOwnPasswordDialogState extends ConsumerState<ChangeOwnPasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    String? problem;
    if (_current.text.isEmpty) {
      problem = 'Enter your current password.';
    } else if (_next.text.length < 10) {
      problem = 'The new password must have at least 10 characters.';
    } else if (_next.text != _repeat.text) {
      problem = 'The new passwords do not match.';
    }
    if (problem != null) {
      setState(() => _error = context.tr(problem!));
      return;
    }
    setState(() => _error = null);
    try {
      final profile = await ref.read(apiProvider).changePassword(_current.text, _next.text);
      ref.read(authProvider.notifier).passwordChanged(profile);
      if (!mounted) return;
      Navigator.pop(context);
      notify('Password changed. Any other devices signed in to your account were signed out.');
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    icon: Icons.lock_reset_rounded,
    title: context.tr('Change my password'),
    subtitle: context.tr('Changing it signs out your account on every other device.'),
    width: 460,
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
      BusyButton(label: context.tr('Save new password'), icon: Icons.check, onPressed: _submit),
    ],
    child: AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormText(
            label: context.tr('Current password'),
            controller: _current,
            obscure: true,
            autofocus: true,
            autofill: const [AutofillHints.password],
          ),
          const SizedBox(height: 14),
          FormText(
            label: context.tr('New password'),
            controller: _next,
            obscure: true,
            hint: context.tr('At least 10 characters'),
            autofill: const [AutofillHints.newPassword],
          ),
          const SizedBox(height: 14),
          FormText(
            label: context.tr('Repeat new password'),
            controller: _repeat,
            obscure: true,
            autofill: const [AutofillHints.newPassword],
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            InfoNotice(
              icon: Icons.error_outline,
              title: _error!,
              background: PsbcColors.dangerBg,
              foreground: PsbcColors.danger,
            ),
          ],
        ],
      ),
    ),
  );
}
