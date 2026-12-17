// NET2 guide, section 14 steps 4 and 5: sign in and create an account
// against the Node/Express API on the Ubuntu server (see services/api_service.dart).
//
// These screens use the app's own look (psbc_ui), and are separate from the
// OSCA record lookup on the home screen, which keeps working as before.

import 'package:flutter/material.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'services/api_service.dart';
import 'services/token_storage.dart';

final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// Opens the right account screen: the profile if a token is saved, else sign in.
Future<void> openAccount(BuildContext context) async {
  final token = await TokenStorage.read();
  if (!context.mounted) return;
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => token == null ? const LoginScreen() : const ProfileScreen()));
}

// ---------------------------------------------------------------- Sign in

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  bool _hidePassword = true;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _error = context.tr('Please enter your email and password.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    final result = await ApiService.login(email, password);
    if (!mounted) return;

    if (result['token'] is String) {
      await TokenStorage.save(result['token'] as String);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const ProfileScreen()));
    } else {
      setState(() {
        _busy = false;
        _error = _friendly(context, result, fallback: 'Wrong email or password.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _AccountPage(
      icon: Icons.lock_open_rounded,
      title: context.tr('Sign in'),
      subtitle: context.tr('Sign in with the email and password of your account.'),
      children: [
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          style: t.bodyLarge!.copyWith(fontSize: 20),
          decoration: _outlined(label: context.tr('Email'), icon: Icons.email_outlined),
          onChanged: (_) => setState(() => _error = null),
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _passwordController,
          obscureText: _hidePassword,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.done,
          style: t.bodyLarge!.copyWith(fontSize: 20),
          decoration: _outlined(label: context.tr('Password'), icon: Icons.lock_outline).copyWith(
            suffixIcon: _ShowPasswordButton(
              hidden: _hidePassword,
              onPressed: () => setState(() => _hidePassword = !_hidePassword),
            ),
          ),
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _busy ? null : _login(),
        ),
        if (_error != null) ...[const SizedBox(height: 18), _ErrorNotice(_error!)],
        const SizedBox(height: 22),
        _MainButton(busy: _busy, icon: Icons.login_rounded, label: context.tr('Sign in'), onPressed: _login),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const RegisterScreen())),
          icon: const Icon(Icons.person_add_alt_1_outlined, size: 26),
          label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr('Create an account').toUpperCase())),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Create account

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _fullnameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _busy = false;
  bool _hidePassword = true;
  String? _error;

  @override
  void dispose() {
    _fullnameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  /// Same rules as the server (net2/api/app.js), checked first so the user
  /// gets a clear message instead of "Invalid registration details".
  String? _check() {
    final fullname = _fullnameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (fullname.isEmpty) return context.tr('Please enter your full name.');
    if (!_emailPattern.hasMatch(email)) return context.tr('Please enter a valid email address.');
    if (password.length < 8) return context.tr('The password must have at least 8 characters.');
    if (password.length > 72) return context.tr('The password must have at most 72 characters.');
    if (password != _confirmController.text) return context.tr('The two passwords do not match.');
    return null;
  }

  Future<void> _register() async {
    FocusScope.of(context).unfocus();
    final problem = _check();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    final result = await ApiService.register(
      _fullnameController.text.trim(),
      _emailController.text.trim(),
      _passwordController.text,
    );
    if (!mounted) return;

    if (result['statusCode'] == 201) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.tr('Account created. You can now sign in.'))));
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
    } else {
      setState(() {
        _busy = false;
        _error = result['statusCode'] == 409
            ? context.tr('This email already has an account. Please sign in instead.')
            : _friendly(context, result, fallback: 'Could not create the account. Please check your details.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final fieldStyle = t.bodyLarge!.copyWith(fontSize: 20);
    void clear(String _) => setState(() => _error = null);
    final eye = _ShowPasswordButton(
      hidden: _hidePassword,
      onPressed: () => setState(() => _hidePassword = !_hidePassword),
    );
    return _AccountPage(
      icon: Icons.person_add_alt_1_outlined,
      title: context.tr('Create an account'),
      subtitle: context.tr('Fill in your details. The password needs at least 8 characters.'),
      children: [
        TextField(
          controller: _fullnameController,
          textCapitalization: TextCapitalization.words,
          autofillHints: const [AutofillHints.name],
          textInputAction: TextInputAction.next,
          style: fieldStyle,
          decoration: _outlined(label: context.tr('Full name'), icon: Icons.person_outline),
          onChanged: clear,
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          style: fieldStyle,
          decoration: _outlined(label: context.tr('Email'), icon: Icons.email_outlined),
          onChanged: clear,
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _passwordController,
          obscureText: _hidePassword,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
          style: fieldStyle,
          decoration: _outlined(label: context.tr('Password'), icon: Icons.lock_outline).copyWith(suffixIcon: eye),
          onChanged: clear,
        ),
        const SizedBox(height: 18),
        TextField(
          controller: _confirmController,
          obscureText: _hidePassword,
          textInputAction: TextInputAction.done,
          style: fieldStyle,
          decoration: _outlined(label: context.tr('Confirm password'), icon: Icons.lock_outline),
          onChanged: clear,
          onSubmitted: (_) => _busy ? null : _register(),
        ),
        if (_error != null) ...[const SizedBox(height: 18), _ErrorNotice(_error!)],
        const SizedBox(height: 22),
        _MainButton(busy: _busy, icon: Icons.check_rounded, label: context.tr('Create account'), onPressed: _register),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen())),
          icon: const Icon(Icons.login_rounded, size: 26),
          label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr('I already have an account').toUpperCase())),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Profile

/// Shows GET /api/profile for the saved token. Goes back to sign in when the
/// token has expired (the server gives tokens for 1 hour).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late Future<Map<String, dynamic>> _profile = _load();

  Future<Map<String, dynamic>> _load() async {
    final token = await TokenStorage.read();
    if (token == null) return {'statusCode': 401};
    final result = await ApiService.getProfile(token);
    if (result['statusCode'] == 401) await TokenStorage.clear();
    return result;
  }

  Future<void> _logout() async {
    await TokenStorage.clear();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return FutureBuilder<Map<String, dynamic>>(
      future: _profile,
      builder: (context, snapshot) {
        final result = snapshot.data;
        final List<Widget> body;
        if (result == null) {
          body = const [
            Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            ),
          ];
        } else if (result['statusCode'] == 401) {
          body = [
            _ErrorNotice(context.tr('Your sign-in has expired. Please sign in again.')),
            const SizedBox(height: 22),
            _MainButton(busy: false, icon: Icons.login_rounded, label: context.tr('Sign in'), onPressed: _logout),
          ];
        } else if (result['statusCode'] != 200) {
          body = [
            _ErrorNotice(_friendly(context, result, fallback: 'Could not load your account.')),
            const SizedBox(height: 22),
            _MainButton(
              busy: false,
              icon: Icons.refresh_rounded,
              label: context.tr('Try again'),
              onPressed: () => setState(() => _profile = _load()),
            ),
          ];
        } else {
          body = [
            _ProfileRow(
              icon: Icons.person_outline,
              label: context.tr('Full name'),
              value: '${result['fullname'] ?? ''}',
            ),
            _ProfileRow(icon: Icons.email_outlined, label: context.tr('Email'), value: '${result['email'] ?? ''}'),
            const SizedBox(height: 22),
            OutlinedButton.icon(
              onPressed: _logout,
              icon: const Icon(Icons.logout_rounded, size: 26),
              label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr('Sign out').toUpperCase())),
            ),
          ];
        }
        return _AccountPage(
          icon: Icons.account_circle_outlined,
          title: context.tr('My account'),
          subtitle: result != null && result['statusCode'] == 200
              ? context.tr('You are signed in.')
              : context.tr('Loading your account…'),
          titleStyle: t.headlineSmall,
          children: body,
        );
      },
    );
  }
}

// ---------------------------------------------------------------- Shared pieces

/// The server's message when it sent one, else [fallback]. A lost connection
/// (statusCode 0) or a server error shows the ApiService message.
String _friendly(BuildContext context, Map<String, dynamic> result, {required String fallback}) {
  final status = result['statusCode'];
  final message = result['message'];
  if (status == 429 || status == 0 || (status is int && status >= 500)) {
    return context.tr(message is String && message.isNotEmpty ? message : 'Something went wrong. Please try again.');
  }
  return context.tr(fallback);
}

/// Page frame matching the app's other screens: Back button, round icon,
/// title, then a white card with the form.
class _AccountPage extends StatelessWidget {
  const _AccountPage({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.children,
    this.titleStyle,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> children;
  final TextStyle? titleStyle;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded, size: 26),
                        label: Text(context.tr('Back'), style: t.titleMedium!.copyWith(color: PsbcColors.primary)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: const BoxDecoration(color: PsbcColors.mint, shape: BoxShape.circle),
                          child: Icon(icon, color: PsbcColors.primary, size: 30),
                        ),
                        const SizedBox(width: 14),
                        Expanded(child: Text(title, style: titleStyle ?? t.headlineSmall)),
                      ],
                    ),
                    const SizedBox(height: 20),
                    PsbcCard(
                      radius: PsbcRadii.xl,
                      padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(subtitle, style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted)),
                          const SizedBox(height: 22),
                          ...children,
                        ],
                      ),
                    ),
                    const SizedBox(height: 34),
                    const OscaFooter(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MainButton extends StatelessWidget {
  const _MainButton({required this.busy, required this.icon, required this.label, required this.onPressed});
  final bool busy;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: busy ? null : onPressed,
    icon: busy
        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
        : Icon(icon, size: 26),
    label: FittedBox(fit: BoxFit.scaleDown, child: Text((busy ? context.tr('Please wait…') : label).toUpperCase())),
  );
}

class _ShowPasswordButton extends StatelessWidget {
  const _ShowPasswordButton({required this.hidden, required this.onPressed});
  final bool hidden;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.tr(hidden ? 'Show password' : 'Hide password'),
    icon: Icon(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
    onPressed: onPressed,
  );
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: InfoNotice(
      large: true,
      icon: Icons.error_outline,
      title: message,
      background: PsbcColors.dangerBg,
      foreground: PsbcColors.danger,
    ),
  );
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Icon(icon, size: 26, color: PsbcColors.textMuted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label.toUpperCase(),
                  style: t.labelMedium!.copyWith(color: PsbcColors.textMuted, letterSpacing: 0.6),
                ),
                const SizedBox(height: 2),
                Text(value, style: t.titleMedium!.copyWith(fontSize: 20)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Same field style as the lookup form on the home screen.
InputDecoration _outlined({required String label, required IconData icon}) => InputDecoration(
  labelText: label.toUpperCase(),
  floatingLabelBehavior: FloatingLabelBehavior.always,
  labelStyle: const TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.6,
    color: PsbcColors.primaryInk,
  ),
  prefixIcon: Icon(icon, size: 24, color: PsbcColors.textMuted),
  contentPadding: const EdgeInsets.fromLTRB(4, 22, 12, 22),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(PsbcRadii.lg)),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(PsbcRadii.lg),
    borderSide: const BorderSide(color: PsbcColors.border),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(PsbcRadii.lg),
    borderSide: const BorderSide(color: PsbcColors.primary, width: 2),
  ),
);
