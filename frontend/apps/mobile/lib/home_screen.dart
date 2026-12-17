import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'account_screens.dart';
import 'card_reader.dart';
import 'privacy_screen.dart';
import 'providers.dart';
import 'result_screen.dart';
import 'scan_screen.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "1 minute", "5 minutes", "1 hour" in the chosen language (rounded up).
String waitText(BuildContext context, Duration wait) {
  final minutes = (wait.inSeconds / 60).ceil();
  if (minutes <= 1) return context.tr('1 minute');
  if (minutes < 60) return context.tr('{n} minutes', {'n': '$minutes'});
  return context.tr('1 hour');
}

/// Friendly message and icon for a failed lookup.
(String, IconData) lookupErrorMessage(BuildContext context, Object error) {
  final e = error is ApiException ? error : ApiException(0, '');
  if (e.isNetwork) {
    return (
      context.tr('No internet connection. Please check your mobile data or Wi-Fi and try again.'),
      Icons.wifi_off_rounded,
    );
  }
  if (e.isNotFound) {
    return (
      context.tr(
        'We could not find a record with that OSCA ID and birth date. Please check both and try again, or visit the OSCA office.',
      ),
      Icons.person_search_outlined,
    );
  }
  if (e.isRateLimited) {
    return (
      context.tr('Too many tries for this OSCA ID. Please wait {time}, or visit the OSCA office for help.', {
        'time': waitText(context, e.retryAfter ?? const Duration(hours: 1)),
      }),
      Icons.hourglass_bottom_rounded,
    );
  }
  return (context.tr(e.message.isEmpty ? 'Something went wrong. Please try again.' : e.message), Icons.error_outline);
}

/// Home / lookup screen. The form fields are local UI state; the lookup
/// request (loading / result / error) lives in [lookupProvider].
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _oscaId = TextEditingController();
  DateTime? _birth;

  /// Form validation message (missing ID or birth date).
  String? _validation;
  IconData _validationIcon = Icons.error_outline;

  void _clearMessages() {
    if (_validation != null) setState(() => _validation = null);
    if (ref.read(lookupProvider).hasError) ref.read(lookupProvider.notifier).reset();
  }

  /// Birth date as YYYY-MM-DD for the API.
  String? get _birthDate {
    final b = _birth;
    if (b == null) return null;
    return '${b.year.toString().padLeft(4, '0')}-${'${b.month}'.padLeft(2, '0')}-${'${b.day}'.padLeft(2, '0')}';
  }

  /// Opens the calendar on the year list first (birth years are decades
  /// back), then the month and day. Seniors are 60 or older.
  Future<void> _pickBirthDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final last = DateTime(now.year - 60, 12, 31);
    final picked = await showDatePicker(
      context: context,
      initialDate: _birth ?? DateTime(now.year - 65, 1, 1),
      firstDate: DateTime(now.year - 120),
      lastDate: last,
      initialDatePickerMode: DatePickerMode.year,
      helpText: context.tr('Select your birth date').toUpperCase(),
    );
    if (picked != null && mounted) {
      setState(() => _birth = picked);
      _clearMessages();
    }
  }

  /// Scans the OSCA ID card (Control No. + date of birth) and opens the record at once.
  Future<void> _scan() async {
    final card = await Navigator.of(context).push<CardReading>(MaterialPageRoute(builder: (_) => const ScanScreen()));
    if (card == null || !mounted) return;
    _oscaId.text = card.controlNo;
    setState(() => _birth = card.birthDate);
    _clearMessages();
    _check();
  }

  void _check() {
    FocusScope.of(context).unfocus();
    final id = _oscaId.text.trim();
    if (id.isEmpty) {
      setState(() {
        _validation = context.tr('Please enter your OSCA ID, or scan your OSCA ID card.');
        _validationIcon = Icons.badge_outlined;
      });
      return;
    }
    final birth = _birthDate;
    if (birth == null) {
      setState(() {
        _validation = context.tr('Please choose your birth date.');
        _validationIcon = Icons.cake_outlined;
      });
      return;
    }
    setState(() => _validation = null);
    ref.read(lookupProvider.notifier).lookup(oscaId: id, birthDate: birth);
  }

  @override
  Widget build(BuildContext context) {
    // Open the result screen when a lookup succeeds, then return to idle.
    ref.listen(lookupProvider, (previous, next) {
      final result = next.value;
      if (result != null && !next.isLoading) {
        ref.read(lookupProvider.notifier).reset();
        // Compare with the schedule this phone showed last time (for the "updated" notice).
        final change = ref.read(payoutWatchProvider).check(result.oscaId, result.eligible ? result.payout : null);
        final proxyNotice = ref.read(proxyWatchProvider).check(result.oscaId, result.proxy);
        // The typed birth date stays in memory, for the representative request screens.
        final SeniorLogin login = (oscaId: _oscaId.text.trim(), birthDate: _birthDate ?? '');
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ResultScreen(result: result, payoutChange: change, login: login, proxyNotice: proxyNotice),
          ),
        );
      }
    });
    final lookup = ref.watch(lookupProvider);
    final busy = lookup.isLoading;
    final (String, IconData)? message = _validation != null
        ? (_validation!, _validationIcon)
        : lookup.hasError
        ? lookupErrorMessage(context, lookup.error!)
        : null;

    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: PsbcWordmark(logoSize: 52),
                        ),
                      ),
                      const SizedBox(width: 12),
                      LanguageSwitcher(
                        value: ref.watch(languageProvider),
                        onChanged: ref.read(languageProvider.notifier).set,
                        large: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  _WelcomeCard(),
                  const SizedBox(height: 22),
                  // Lookup card: title, OSCA ID, birth date, then the two actions.
                  PsbcCard(
                    radius: PsbcRadii.xl,
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(context.tr('Find your information'), style: t.headlineSmall),
                        const SizedBox(height: 6),
                        Text(
                          context.tr('Enter or scan your OSCA ID to view your record.'),
                          style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
                        ),
                        const SizedBox(height: 22),
                        TextField(
                          controller: _oscaId,
                          textCapitalization: TextCapitalization.characters,
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9-]')),
                            LengthLimitingTextInputFormatter(32),
                          ],
                          style: t.bodyLarge!.copyWith(fontSize: 20, letterSpacing: 1),
                          decoration: _outlined(label: context.tr('OSCA ID number'), icon: Icons.badge_outlined)
                              .copyWith(
                                hintText: 'e.g. 20279',
                                helperText: context.tr('The Control No. on your OSCA ID card'),
                                helperMaxLines: 2,
                                helperStyle: t.bodyMedium!.copyWith(color: PsbcColors.textMuted),
                              ),
                          onChanged: (_) => _clearMessages(),
                        ),
                        const SizedBox(height: 18),
                        _BirthDateField(
                          value: _birth,
                          text: _birth == null ? null : _formatDate(context, _birth!),
                          decoration: _outlined(label: context.tr('Birth date'), icon: Icons.cake_outlined),
                          onTap: busy ? null : _pickBirthDate,
                        ),
                        if (message != null) ...[
                          const SizedBox(height: 18),
                          Semantics(
                            liveRegion: true,
                            child: InfoNotice(
                              large: true,
                              icon: message.$2,
                              title: message.$1,
                              background: PsbcColors.dangerBg,
                              foreground: PsbcColors.danger,
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        FilledButton.icon(
                          onPressed: busy ? null : _check,
                          icon: busy
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                                )
                              : const Icon(Icons.search_rounded, size: 26),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(context.tr(busy ? 'Checking…' : 'Check my record').toUpperCase()),
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: busy ? null : _scan,
                          icon: const Icon(Icons.qr_code_scanner_rounded, size: 26),
                          label: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(context.tr('Scan OSCA ID card').toUpperCase()),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  InfoNotice(
                    large: true,
                    icon: Icons.shield_outlined,
                    title: context.tr('Your information is protected'),
                    message: context.tr('Never share your OSCA ID or personal information with other people.'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PrivacyScreen())),
                    icon: const Icon(Icons.privacy_tip_outlined, size: 26),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr('How we protect your data'))),
                  ),
                  const SizedBox(height: 10),
                  // NET2 guide section 14: sign in / create an account on the school server.
                  OutlinedButton.icon(
                    onPressed: () => openAccount(context),
                    icon: const Icon(Icons.account_circle_outlined, size: 26),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(context.tr('Sign in or create an account'))),
                  ),
                  const SizedBox(height: 34),
                  const OscaFooter(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return PsbcCard(
      color: PsbcColors.mint,
      borderColor: null,
      radius: PsbcRadii.xl,
      padding: const EdgeInsets.all(26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(PsbcRadii.pill)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.favorite_rounded, size: 20, color: PsbcColors.primary),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    context.tr('Here to serve you').toUpperCase(),
                    style: t.labelMedium!.copyWith(color: PsbcColors.primaryInk, letterSpacing: 1.4, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(context.tr('Welcome!'), style: t.displaySmall),
          const SizedBox(height: 10),
          Text(
            context.tr('Access information about your senior citizen benefits and services.'),
            style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted, fontSize: 19),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Icon(Icons.location_city_outlined, size: 22, color: PsbcColors.primary),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'OSCA · OROQUIETA CITY',
                  style: t.labelLarge!.copyWith(color: PsbcColors.primaryInk, letterSpacing: 1.2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "March 3, 1960", with the month name in the chosen language.
String _formatDate(BuildContext context, DateTime d) => '${context.tr(_months[d.month - 1])} ${d.day}, ${d.year}';

/// Outlined field with a small uppercase label sitting on the border and a
/// leading icon (the lookup form's field style).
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

/// Tappable birth-date field that opens the calendar.
class _BirthDateField extends StatelessWidget {
  const _BirthDateField({required this.value, required this.text, required this.decoration, required this.onTap});
  final DateTime? value;
  final String? text;
  final InputDecoration decoration;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: context.tr('Birth date'),
      value: text ?? context.tr('Select your birth date'),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(PsbcRadii.lg),
        child: InputDecorator(
          isEmpty: false,
          decoration: decoration.copyWith(
            suffixIcon: const Icon(Icons.calendar_month_outlined, size: 26, color: PsbcColors.primaryInk),
          ),
          child: ExcludeSemantics(
            child: Text(
              text ?? context.tr('Select your birth date'),
              style: text == null
                  ? t.bodyLarge!.copyWith(fontSize: 19, color: PsbcColors.textMuted)
                  : t.bodyLarge!.copyWith(fontSize: 20),
            ),
          ),
        ),
      ),
    );
  }
}
