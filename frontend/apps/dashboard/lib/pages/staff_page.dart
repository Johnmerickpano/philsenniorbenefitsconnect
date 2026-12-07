import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../widgets/change_password_dialog.dart';

/// Admin only (route guard + API role check): create, deactivate and assign roles.
class StaffPage extends ConsumerWidget {
  const StaffPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final me = ref.watch(profileProvider);
    return SectionCard(
      padBody: false,
      header: SectionHeader(
        title: context.tr('Staff Access'),
        subtitle: context.tr(
          'Create staff accounts, assign roles and deactivate accounts. New accounts must change their temporary password at first sign-in.',
        ),
        actions: [
          FilledButton.icon(
            onPressed: () => showDialog(context: context, builder: (_) => const _StaffForm()),
            icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
            label: Text(context.tr('Add staff')),
          ),
        ],
      ),
      child: AsyncValueView<List<StaffMember>>(
        value: ref.watch(staffProvider),
        onRetry: () => ref.invalidate(staffProvider),
        isEmpty: (l) => l.isEmpty,
        empty: EmptyState(icon: Icons.group_off_outlined, title: context.tr('No staff accounts')),
        builder: (context, staff) => PsbcTable(
          columns: [
            PsbcColumn(context.tr('Name'), flex: 4),
            PsbcColumn(context.tr('Staff ID'), flex: 2),
            PsbcColumn(context.tr('Role'), flex: 3),
            PsbcColumn(context.tr('Last sign-in'), flex: 3),
            PsbcColumn(context.tr('Status'), flex: 2),
            PsbcColumn(context.tr('Actions'), flex: 3, align: TextAlign.right),
          ],
          rows: [
            for (final m in staff)
              [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.fullName, style: t.titleSmall),
                    if (m.email != null) Text(m.email!, style: t.bodySmall!.copyWith(fontSize: 11.5)),
                  ],
                ),
                Text(m.staffId, style: t.bodyMedium),
                Text(context.tr(m.roleLabel), style: t.bodyMedium),
                Text(m.lastLoginAt == null ? context.tr('Never') : Fmt.dateTime(m.lastLoginAt), style: t.bodySmall),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    m.isActive
                        ? Pill(context.tr('Active'), background: PsbcColors.successBg, foreground: PsbcColors.success)
                        : Pill(context.tr('Deactivated'), background: PsbcColors.neutralBg),
                    if (m.lockedUntil != null)
                      Pill(context.tr('Locked'), background: PsbcColors.warningBg, foreground: PsbcColors.warning),
                    if (m.mustChangePassword) Pill(context.tr('Temporary password')),
                  ],
                ),
                m.userId == me?.userId
                    // Your own row: only "Change my password" (no role change, deactivation
                    // or deletion of yourself, so an administrator cannot lock themselves out).
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(context.tr('You'), style: t.bodySmall),
                          PopupMenuButton<String>(
                            useRootNavigator: true,
                            tooltip: context.tr('Manage'),
                            icon: const Icon(Icons.more_horiz),
                            onSelected: (_) => showChangeOwnPasswordDialog(context),
                            itemBuilder: (context) => [
                              PopupMenuItem(
                                value: 'own-password',
                                child: Row(
                                  children: [
                                    const Icon(Icons.lock_reset_rounded, size: 18),
                                    const SizedBox(width: 10),
                                    Text(context.tr('Change my password')),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      )
                    : PopupMenuButton<String>(
                        // Over the whole window, so clicking the sidebar or top bar closes it.
                        useRootNavigator: true,
                        tooltip: context.tr('Manage'),
                        icon: const Icon(Icons.more_horiz),
                        onSelected: (action) => _act(context, ref, m, action),
                        itemBuilder: (context) => [
                          PopupMenuItem(
                            value: 'role',
                            child: Text(context.tr(m.isAdmin ? 'Make Administrative Staff' : 'Make OSCA Head')),
                          ),
                          PopupMenuItem(value: 'reset', child: Text(context.tr('Reset password'))),
                          PopupMenuItem(
                            value: 'active',
                            child: Text(
                              context.tr(m.isActive ? 'Deactivate' : 'Reactivate'),
                              style: TextStyle(color: m.isActive ? PsbcColors.danger : null),
                            ),
                          ),
                          const PopupMenuDivider(),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(context.tr('Delete account'), style: const TextStyle(color: PsbcColors.danger)),
                          ),
                        ],
                      ),
              ],
          ],
        ),
      ),
    );
  }

  Future<void> _act(BuildContext context, WidgetRef ref, StaffMember m, String action) async {
    final api = ref.read(apiProvider);
    try {
      switch (action) {
        case 'role':
          final role = m.isAdmin ? 'OSCA_STAFF' : 'OSCA_ADMIN';
          if (!await confirm(
            context,
            title: context.tr('Change role?'),
            message: context.tr('{name} will be signed out and must sign in again.', {'name': m.fullName}),
            confirmLabel: context.tr('Change role'),
          )) {
            return;
          }
          await api.updateStaff(m.userId, {'role': role});
        case 'active':
          if (m.isActive &&
              !await confirm(
                context,
                title: context.tr('Deactivate {name}?', {'name': m.fullName}),
                message: context.tr('They are signed out immediately and cannot sign in until reactivated.'),
                confirmLabel: context.tr('Deactivate'),
                danger: true,
              )) {
            return;
          }
          await api.updateStaff(m.userId, {'is_active': !m.isActive});
        case 'delete':
          if (!await confirm(
            context,
            title: context.tr('Delete {name}?', {'name': m.fullName}),
            message: context.tr(
              'Use this only for an account created by mistake. The account ({id}) is removed permanently and '
              'its staff ID and email can be used again. Accounts that have already made changes cannot be '
              'deleted; deactivate them instead.',
              {'id': m.staffId},
            ),
            confirmLabel: context.tr('Delete account'),
            danger: true,
          )) {
            return;
          }
          await api.deleteStaff(m.userId);
          ref.refreshData();
          if (context.mounted) toast(context, context.tr('{name} was deleted.', {'name': m.fullName}));
          return;
        case 'reset':
          if (!context.mounted) return;
          await showDialog(
            context: context,
            builder: (_) => _ResetPassword(member: m),
          );
          return;
      }
      ref.refreshData();
      if (context.mounted) toast(context, context.tr('Staff account updated.'));
    } catch (e) {
      if (context.mounted) toast(context, errorText(e), error: true);
    }
  }
}

class _StaffForm extends ConsumerStatefulWidget {
  const _StaffForm();

  @override
  ConsumerState<_StaffForm> createState() => _StaffFormState();
}

class _StaffFormState extends ConsumerState<_StaffForm> {
  final _staffId = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String _role = 'OSCA_STAFF';
  String? _error;

  Future<void> _save() async {
    try {
      await ref.read(apiProvider).createStaff({
        'staff_id': _staffId.text,
        'full_name': _name.text,
        'email': _email.text,
        'role': _role,
        'temporary_password': _password.text,
      });
      if (!mounted) return;
      Navigator.pop(context);
      ref.refreshData();
      toast(context, context.tr('Account created. Share the temporary password privately.'));
    } catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    icon: Icons.person_add_alt_1_outlined,
    title: context.tr('Add staff account'),
    width: 520,
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
      BusyButton(label: context.tr('Create account'), icon: Icons.check, onPressed: _save),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormText(label: context.tr('Full name'), controller: _name, required: true),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: FormText(label: context.tr('Staff ID'), controller: _staffId, required: true, hint: 'OSCA-0142'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FormSelect<String>(
                label: context.tr('Role'),
                value: _role,
                items: [('OSCA_STAFF', context.tr('Administrative Staff')), ('OSCA_ADMIN', context.tr('OSCA Head'))],
                onChanged: (v) => setState(() => _role = v ?? _role),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FormText(label: context.tr('Email (optional, can be used to sign in)'), controller: _email),
        const SizedBox(height: 12),
        FormText(
          label: context.tr('Temporary password'),
          controller: _password,
          required: true,
          hint: context.tr('At least 10 characters'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            style: const TextStyle(color: PsbcColors.danger, fontWeight: FontWeight.w600),
          ),
        ],
      ],
    ),
  );
}

class _ResetPassword extends ConsumerStatefulWidget {
  const _ResetPassword({required this.member});
  final StaffMember member;

  @override
  ConsumerState<_ResetPassword> createState() => _ResetPasswordState();
}

class _ResetPasswordState extends ConsumerState<_ResetPassword> {
  final _password = TextEditingController();
  String? _error;

  @override
  Widget build(BuildContext context) => FormDialog(
    icon: Icons.lock_reset_outlined,
    title: context.tr('Reset password'),
    subtitle: context.tr('{name} must choose a new password at next sign-in. Their open sessions end now.', {
      'name': widget.member.fullName,
    }),
    width: 480,
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
      BusyButton(
        label: context.tr('Reset password'),
        onPressed: () async {
          try {
            await ref.read(apiProvider).resetStaffPassword(widget.member.userId, _password.text);
            if (!context.mounted) return;
            Navigator.pop(context);
            ref.refreshData();
            toast(context, context.tr('Password reset.'));
          } catch (e) {
            setState(() => _error = errorText(e));
          }
        },
      ),
    ],
    child: FormText(
      label: context.tr('Temporary password'),
      controller: _password,
      error: _error,
      hint: context.tr('At least 10 characters'),
      autofocus: true,
    ),
  );
}
