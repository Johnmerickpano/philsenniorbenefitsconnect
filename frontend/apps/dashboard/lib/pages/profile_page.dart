import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';
import '../widgets/security_report_dialog.dart';

/// The signed-in staff member's own account details. Passwords: administrators
/// change their own in Staff Access (Manage on their row); Administrative Staff ask
/// an administrator to reset theirs.
class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    if (profile == null) return const LoadingRows();
    final details = _AccountDetails(profile: profile);
    final password = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Only administrators change their own password; Administrative Staff ask an
        // administrator to reset it (the API enforces the same rule).
        if (profile.isAdmin) const _PasswordInStaffAccessCard() else const _PasswordByAdminCard(),
        // Administrative Staff only: administrators receive the reports.
        if (!profile.isAdmin) ...[
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: PsbcColors.danger),
              onPressed: () => showSecurityReportDialog(context),
              icon: const Icon(Icons.report_gmailerrorred_outlined, size: 18),
              label: Text(context.tr('Something wrong with your account? Report a security concern')),
            ),
          ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth < 900
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [details, const SizedBox(height: 20), password],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: details),
                const SizedBox(width: 20),
                Expanded(flex: 4, child: password),
              ],
            ),
    );
  }
}

class _AccountDetails extends StatelessWidget {
  const _AccountDetails({required this.profile});
  final Profile profile;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget row(String label, String value, {IconData? icon}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(context.tr(label), style: t.bodySmall!.copyWith(fontWeight: FontWeight.w500)),
          ),
          if (icon != null) ...[Icon(icon, size: 16, color: PsbcColors.textMuted), const SizedBox(width: 6)],
          Expanded(
            child: Text(value, style: t.bodyMedium!.copyWith(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    return SectionCard(
      header: SectionHeader(
        title: context.tr('My profile'),
        subtitle: context.tr(
          profile.isAdmin
              ? 'Your OSCA Head account.'
              : 'Your OSCA staff account. Ask the OSCA Head if your role needs to change.',
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: PsbcSoft.selected,
                child: Text(
                  profile.initials,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: PsbcColors.primaryInk, fontSize: 18),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(profile.fullName, style: t.titleLarge),
                    const SizedBox(height: 4),
                    Pill(
                      context.tr(profile.roleLabel),
                      background: profile.isAdmin ? PsbcSoft.selected : PsbcColors.neutralBg,
                      foreground: profile.isAdmin ? PsbcColors.primaryInk : PsbcColors.neutralInk,
                      icon: profile.isAdmin ? Icons.admin_panel_settings_outlined : Icons.badge_outlined,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 32),
          row('Full name', profile.fullName),
          const Divider(height: 1),
          row('Staff ID', profile.staffId, icon: Icons.badge_outlined),
          const Divider(height: 1),
          row('Email', profile.email ?? '—', icon: Icons.mail_outline),
          const Divider(height: 1),
          row('Role', context.tr(profile.roleLabel)),
          const Divider(height: 1),
          row('Last sign-in', Fmt.dateTime(profile.lastLoginAt), icon: Icons.login_rounded),
          const Divider(height: 1),
          row('Account created', Fmt.date(profile.createdAt), icon: Icons.event_outlined),
        ],
      ),
    );
  }
}

/// Shown to Administrative Staff instead of the password form.
class _PasswordByAdminCard extends StatelessWidget {
  const _PasswordByAdminCard();

  @override
  Widget build(BuildContext context) => SectionCard(
    header: SectionHeader(title: context.tr('Password')),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoNotice(
          icon: Icons.admin_panel_settings_outlined,
          title: context.tr('Only the OSCA Head can change your password'),
          message: context.tr(
            'Ask the OSCA Head to reset it in Staff Access. You will then choose your own new password the next time you sign in.',
          ),
          background: PsbcColors.info,
          foreground: PsbcColors.infoInk,
        ),
      ],
    ),
  );
}

/// Shown to administrators: their own password is changed in Staff Access.
class _PasswordInStaffAccessCard extends StatelessWidget {
  const _PasswordInStaffAccessCard();

  @override
  Widget build(BuildContext context) => SectionCard(
    header: SectionHeader(title: context.tr('Password')),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoNotice(
          icon: Icons.manage_accounts_outlined,
          title: context.tr('Change your password in Staff Access'),
          message: context.tr('Open Staff Access, then choose Manage (⋯) on your own row and "Change my password".'),
          background: PsbcColors.info,
          foreground: PsbcColors.infoInk,
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => context.go('/staff'),
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(context.tr('Go to Staff Access')),
          ),
        ),
      ],
    ),
  );
}
