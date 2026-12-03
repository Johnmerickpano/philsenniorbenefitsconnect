import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

/// Sign-in layout shared by the login and change-password pages:
/// institutional panel (left) and the form (right). On narrow screens the
/// panel collapses to a header bar above the form.
class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: LayoutBuilder(
      builder: (context, c) {
        // One calm entrance when the page opens: the form fades and rises into place.
        final form = _FormSide(
          child: FadeSlideIn(duration: const Duration(milliseconds: 450), offset: 14, child: child),
        );
        if (c.maxWidth >= 960) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: (c.maxWidth * 0.42).clamp(400, 560), child: const _InstitutionPanel()),
              Expanded(child: form),
            ],
          );
        }
        return Column(
          children: [
            const _InstitutionBar(),
            Expanded(child: form),
          ],
        );
      },
    ),
  );
}

const _panelColor = PsbcColors.panel; // dark panel #183A36
const _onPanel = Colors.white;
final _onPanelMuted = Colors.white.withValues(alpha: 0.72);

Widget _logo({double size = 52}) => PsbcWordmark(logoSize: size, light: true);

/// Left panel: identity, what the system is for, registry totals, office.
class _InstitutionPanel extends ConsumerWidget {
  const _InstitutionPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(loginStatsProvider).value;
    return Container(
      color: _panelColor,
      padding: const EdgeInsets.fromLTRB(48, 40, 48, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _logo(),
          const Spacer(),
          Text(
            'City of Oroquieta · Misamis Occidental',
            style: const TextStyle(color: PsbcColors.brandMint, fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          // Mint accent bar (logo colour) above the title.
          Container(
            width: 44,
            height: 3,
            decoration: BoxDecoration(color: PsbcColors.brandMint, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 14),
          const Text(
            'Senior Citizen Beneficiary Management System',
            style: TextStyle(color: _onPanel, fontSize: 28, fontWeight: FontWeight.w600, height: 1.25),
          ),
          const SizedBox(height: 14),
          Text(
            'Beneficiary records, quarterly pension payouts and reports of the Office for Senior Citizens '
            'Affairs. Restricted to authorized OSCA personnel.',
            style: TextStyle(color: _onPanelMuted, fontSize: 15, height: 1.55),
          ),
          // Registry totals from the API (hidden when unavailable or disabled).
          if (stats != null) ...[
            const SizedBox(height: 32),
            Container(
              padding: const EdgeInsets.only(top: 16),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: PsbcColors.brandMint.withValues(alpha: 0.35))),
              ),
              child: Row(
                children: [
                  _Figure(value: stats['beneficiary_records'] ?? 0, label: 'Beneficiary records'),
                  _Figure(value: stats['active_pensioners'] ?? 0, label: 'Active pensioners'),
                  _Figure(value: stats['awaiting_review'] ?? 0, label: 'Awaiting review'),
                ],
              ),
            ),
          ],
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.policy_outlined, size: 16, color: PsbcColors.brandMint),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Use of this system is monitored. Sign-ins, record changes, imports and exports are recorded '
                  'under your staff ID.',
                  style: TextStyle(color: _onPanelMuted, fontSize: 12.5, height: 1.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label});
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          Fmt.count(value),
          style: const TextStyle(
            color: PsbcColors.brandMint,
            fontSize: 22,
            fontWeight: FontWeight.w600,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(color: _onPanelMuted, fontSize: 12)),
      ],
    ),
  );
}

/// Narrow screens: slim header bar instead of the panel.
class _InstitutionBar extends StatelessWidget {
  const _InstitutionBar();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: _panelColor,
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
    child: SafeArea(
      bottom: false,
      child: Align(alignment: Alignment.centerLeft, child: _logo(size: 40)),
    ),
  );
}

/// Right side: the form card and the access note.
class _FormSide extends StatelessWidget {
  const _FormSide({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Container(
      color: PsbcColors.cream,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PsbcCard(padding: const EdgeInsets.fromLTRB(28, 28, 28, 24), child: child),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(context.tr('Need access?'), style: t.bodySmall),
                    TextButton(
                      onPressed: () => _showHelp(
                        context,
                        title: context.tr('Need access?'),
                        message: context.tr(
                          'Staff accounts are created by the OSCA administrator. Ask the Records Officer or administrator at the OSCA office to set up your account.',
                        ),
                      ),
                      child: Text(context.tr('Contact the Records Officer')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Office for Senior Citizens Affairs · City of Oroquieta, Misamis Occidental',
                  textAlign: TextAlign.center,
                  style: t.labelSmall!.copyWith(color: PsbcColors.textSubtle),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void _showHelp(BuildContext context, {required String title, required String message}) => showDialog<void>(
  context: context,
  builder: (context) => FormDialog(
    icon: Icons.support_agent_outlined,
    title: title,
    width: 440,
    actions: [FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('OK')))],
    child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
  ),
);

/// Field label with an optional trailing action ("Forgot password?").
class _Label extends StatelessWidget {
  const _Label(this.text, {this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 28,
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.labelMedium!
                .copyWith(fontWeight: FontWeight.w600, color: PsbcColors.heading),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Heading shared by the sign-in and change-password cards. [label] is the
/// access context line (e.g. "Authorized OSCA personnel").
class AuthHeading extends StatelessWidget {
  const AuthHeading({super.key, required this.label, required this.title, required this.subtitle});
  final String label;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.lock_outline, size: 15, color: PsbcColors.primary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: t.labelMedium!.copyWith(fontWeight: FontWeight.w600, color: PsbcColors.primary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Semantics(header: true, child: Text(title, style: t.headlineMedium)),
        const SizedBox(height: 4),
        Text(subtitle, style: t.bodySmall),
        const SizedBox(height: 22),
      ],
    );
  }
}

/// Accountability note under the sign-in button. (No inactivity timeout is
/// configured, so no session-length claim is made.)
class SecureSessionNotice extends StatelessWidget {
  const SecureSessionNotice({super.key});

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(top: 1),
        child: Icon(Icons.verified_user_outlined, size: 16, color: PsbcColors.textMuted),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          context.tr('Secure staff session. Every sign-in, import and export is recorded under your staff ID.'),
          style: Theme.of(context).textTheme.labelSmall!.copyWith(height: 1.45),
        ),
      ),
    ],
  );
}

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _show = false;
  bool _remember = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final notice = ref.read(authProvider).value?.notice;
    if (notice != null) _error = notice;
  }

  void _setError(String? message) {
    setState(() => _error = message);
    if (message != null) SemanticsService.sendAnnouncement(View.of(context), message, TextDirection.ltr);
  }

  // The fields stay editable while signing in: making them read-only (or disabled)
  // drops the browser's keyboard connection on Flutter web, and after a wrong
  // password the field then could not be typed in again. Double submits are
  // blocked by the _busy check instead.
  Future<void> _submit() async {
    if (_busy) return;
    if (_identifier.text.trim().isEmpty || _password.text.isEmpty) {
      _setError(context.tr('Enter your staff ID or email and your password.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).signIn(_identifier.text.trim(), _password.text, remember: _remember);
      final name = ref.read(profileProvider)?.firstName;
      notify(name == null || name.isEmpty ? 'Signed in.' : 'Signed in. Welcome back, $name.');
    } catch (e) {
      if (mounted) {
        _setError(errorText(e));
        // Put the cursor back in the password field, with the old password selected so typing replaces it.
        _passwordFocus.requestFocus();
        _password.selection = TextSelection(baseOffset: 0, extentOffset: _password.text.length);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AuthFrame(
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthHeading(
              label: context.tr('Authorized OSCA personnel'),
              title: context.tr('Staff sign in'),
              subtitle: context.tr('Use your staff ID or registered email and your password.'),
            ),
            _Label(context.tr('Staff ID / Email')),
            TextField(
              controller: _identifier,
              autofocus: true,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              onSubmitted: (_) => _passwordFocus.requestFocus(),
              decoration: InputDecoration(
                hintText: context.tr('e.g. OSCA-0142 or email'),
                prefixIcon: const Icon(Icons.badge_outlined, size: 18),
              ),
            ),
            const SizedBox(height: 16),
            _Label(
              context.tr('Password'),
              trailing: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  textStyle: t.labelMedium!.copyWith(fontWeight: FontWeight.w600),
                ),
                onPressed: () => _showHelp(
                  context,
                  title: context.tr('Forgot password?'),
                  message: context.tr(
                    'Contact your OSCA administrator. They can reset your password from Staff Access; you will choose a new one at your next sign-in.',
                  ),
                ),
                child: Text(context.tr('Forgot password?')),
              ),
            ),
            TextField(
              controller: _password,
              focusNode: _passwordFocus,
              obscureText: !_show,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: context.tr('Enter your password'),
                prefixIcon: const Icon(Icons.lock_outline, size: 18),
                suffixIcon: IconButton(
                  tooltip: context.tr(_show ? 'Hide password' : 'Show password'),
                  icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                  onPressed: () => setState(() => _show = !_show),
                ),
              ),
            ),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(PsbcRadii.control),
              onTap: _busy ? null : () => setState(() => _remember = !_remember),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Checkbox(
                      value: _remember,
                      visualDensity: VisualDensity.compact,
                      onChanged: _busy ? null : (v) => setState(() => _remember = v ?? false),
                    ),
                    Flexible(child: Text(context.tr('Keep me signed in on this office device'), style: t.bodyMedium)),
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: InfoNotice(
                  icon: Icons.error_outline,
                  title: _error!,
                  background: PsbcColors.dangerBg,
                  foreground: PsbcColors.danger,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 44,
              child: FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: PsbcColors.textMuted),
                          ),
                          const SizedBox(width: 10),
                          Text(context.tr('Signing in…')),
                        ],
                      )
                    : Text(context.tr('Sign in')),
              ),
            ),
            const SizedBox(height: 18),
            const SecureSessionNotice(),
          ],
        ),
      ),
    );
  }
}
