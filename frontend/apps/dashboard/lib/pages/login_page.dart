import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

/// Sign-in layout shared by the login and change-password pages: the shield
/// mark and system name above one centred card (design screenshots).
class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    // One calm entrance when the page opens: the form fades and rises into place.
    body: _FormSide(
      child: FadeSlideIn(duration: const Duration(milliseconds: 450), offset: 14, child: child),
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
      color: PsbcSoft.canvas,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 40, 20, 40),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The PhilSenior logo: hand-and-family mark with the wordmark.
                const Center(child: PsbcWordmark(logoSize: 64)),
                const SizedBox(height: 22),
                Text(
                  'OSCA · CITY OF OROQUIETA',
                  textAlign: TextAlign.center,
                  style: t.labelMedium!.copyWith(
                    color: PsbcSoft.primary,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.0,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.tr('Office for Senior Citizens Affairs'),
                  textAlign: TextAlign.center,
                  style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
                ),
                const SizedBox(height: 26),
                PsbcCard(padding: const EdgeInsets.fromLTRB(36, 38, 36, 28), radius: 22, child: child),
                const SizedBox(height: 26),
                Text(
                  'City Government of Oroquieta · Province of Misamis Occidental',
                  textAlign: TextAlign.center,
                  style: t.bodyMedium!.copyWith(fontSize: 15, color: PsbcColors.textMuted),
                ),
                const SizedBox(height: 6),
                Text(
                  context.tr('Authorized OSCA Personnel Only'),
                  textAlign: TextAlign.center,
                  style: t.bodyMedium!.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: PsbcColors.textMuted),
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
    height: 36,
    child: Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.labelMedium!
                .copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: PsbcColors.heading),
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
    // Design: card title and one line of explanation. The access label is read
    // out to screen readers only.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          label: '$label. $title',
          child: ExcludeSemantics(
            child: Text(title, style: t.headlineSmall!.copyWith(fontSize: 23, fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(height: 10),
        Text(subtitle, style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted, height: 1.55)),
        const SizedBox(height: 26),
      ],
    );
  }
}

/// Accountability note under the sign-in button. (No inactivity timeout is
/// configured, so no session-length claim is made.)
class SecureSessionNotice extends StatelessWidget {
  const SecureSessionNotice({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Divider(color: PsbcSoft.line),
      const SizedBox(height: 16),
      Tooltip(
        message: context.tr('Every sign-in, import and export is recorded under your staff ID.'),
        child: Row(
          children: [
            const Icon(Icons.verified_user_outlined, size: 19, color: PsbcSoft.primary),
            const SizedBox(width: 10),
            Text(
              context.tr('Audit-logged session'),
              style: Theme.of(context).textTheme.bodyMedium!.copyWith(fontSize: 15, color: PsbcColors.textMuted),
            ),
          ],
        ),
      ),
    ],
  );
}

const _fieldText = TextStyle(fontSize: 16, color: PsbcColors.heading);

/// Field decoration for a [SoftInset] well: no fill or resting border, a green
/// outline only while focused.
InputDecoration _insetDecoration({String? hintText, Widget? suffixIcon}) {
  final focus = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: PsbcSoft.primary, width: 1.6),
  );
  return InputDecoration(
    hintText: hintText,
    suffixIcon: suffixIcon,
    filled: false,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
    hintStyle: const TextStyle(fontSize: 16, color: PsbcColors.textSubtle),
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: focus,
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
              title: context.tr('Sign In'),
              subtitle: context.tr(
                'For the OSCA Head and Administrative Staff. Enter your staff ID or email and your password.',
              ),
            ),
            _Label(context.tr('Staff ID or Official Email')),
            SoftInset(
              child: TextField(
                controller: _identifier,
                style: _fieldText,
                autofocus: true,
                autofillHints: const [AutofillHints.username],
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _passwordFocus.requestFocus(),
                decoration: _insetDecoration(hintText: context.tr('Staff ID or email')),
              ),
            ),
            const SizedBox(height: 18),
            _Label(
              context.tr('Password'),
              trailing: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  textStyle: t.labelMedium!.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                onPressed: () => _showHelp(
                  context,
                  title: context.tr('Forgot password?'),
                  message: context.tr(
                    'Contact the OSCA Head. They can reset your password from Staff Access; you will choose a new one at your next sign-in.',
                  ),
                ),
                child: Text(context.tr('Forgot password?')),
              ),
            ),
            SoftInset(
              child: TextField(
                controller: _password,
                style: _fieldText,
                focusNode: _passwordFocus,
                obscureText: !_show,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _submit(),
                decoration: _insetDecoration(
                  hintText: context.tr('Enter your password'),
                  suffixIcon: IconButton(
                    tooltip: context.tr(_show ? 'Hide password' : 'Show password'),
                    icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                    onPressed: () => setState(() => _show = !_show),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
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
                    Flexible(
                      child: Text(
                        context.tr('Keep me signed in on this OSCA workstation'),
                        style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
                      ),
                    ),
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
            const SizedBox(height: 20),
            SizedBox(
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  elevation: 7,
                ),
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
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock_outline_rounded, size: 21),
                          const SizedBox(width: 10),
                          Text(
                            context.tr('Sign in'),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 24),
            const SecureSessionNotice(),
          ],
        ),
      ),
    );
  }
}
