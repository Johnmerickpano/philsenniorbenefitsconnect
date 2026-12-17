import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import 'login_page.dart';

/// Shown when the account has a temporary password (first sign-in or reset).
class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_next.text.length < 10) {
      setState(() => _error = context.tr('The new password must have at least 10 characters.'));
      return;
    }
    if (_next.text != _repeat.text) {
      setState(() => _error = context.tr('The new passwords do not match.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final profile = await ref.read(apiProvider).changePassword(_current.text, _next.text);
      ref.read(authProvider.notifier).passwordChanged(profile);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(profileProvider)?.firstName ?? '';
    return AuthFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthHeading(
            label: context.tr('Authorized OSCA personnel'),
            title: context.tr('Choose a new password'),
            subtitle: context.tr('Hi {name}, your account has a temporary password. Choose your own to continue.', {
              'name': name,
            }),
          ),
          FormText(
            label: context.tr('Current (temporary) password'),
            controller: _current,
            obscure: true,
            autofocus: true,
          ),
          const SizedBox(height: 14),
          FormText(
            label: context.tr('New password'),
            controller: _next,
            obscure: true,
            hint: context.tr('At least 10 characters'),
          ),
          const SizedBox(height: 14),
          FormText(
            label: context.tr('Repeat new password'),
            controller: _repeat,
            obscure: true,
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
          const SizedBox(height: 22),
          SizedBox(
            height: 50,
            child: FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(context.tr('Save password and continue')),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: ref.read(authProvider.notifier).signOut, child: Text(context.tr('Sign out'))),
          const SizedBox(height: 12),
          const SecureSessionNotice(),
        ],
      ),
    );
  }
}
