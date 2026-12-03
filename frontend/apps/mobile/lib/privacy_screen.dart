import 'package:flutter/material.dart';
import 'package:psbc_ui/psbc_ui.dart';

/// Plain-language privacy notice for senior citizens (PIT security item 19:
/// inform users of privacy and security rules). Shown in ENG / CEB / FIL.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  /// (icon, heading, explanation), all translated.
  static const points = [
    (
      Icons.badge_outlined,
      'Only you can see your record',
      'The app shows your record only when you enter both your OSCA ID and your birth date.',
    ),
    (
      Icons.lock_clock_outlined,
      'Guessing is blocked',
      'After several wrong tries, the lookup for that OSCA ID is paused for a while, so no one can guess your birth date.',
    ),
    (
      Icons.visibility_off_outlined,
      'We show only what you need',
      'The app shows your name, barangay, age, eligibility and payout schedule. It never shows your full address or ID numbers of your representative.',
    ),
    (
      Icons.phone_android_outlined,
      'Your record is not saved on this phone',
      'The app only remembers your chosen language and a short code that tells it when your payout schedule changes. It does not keep your name, birth date or record.',
    ),
    (
      Icons.account_balance_outlined,
      'Kept by the OSCA office',
      'Your information is kept by the Office for Senior Citizens Affairs of Oroquieta City and is protected under the Data Privacy Act of 2012 (Republic Act No. 10173).',
    ),
    (
      Icons.support_agent_outlined,
      'Questions or corrections',
      'If something is wrong in your record, or you think someone used your OSCA ID, visit the OSCA office. Bring your OSCA ID card.',
    ),
  ];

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
                        child: const Icon(Icons.shield_outlined, color: PsbcColors.primary, size: 30),
                      ),
                      const SizedBox(width: 14),
                      Expanded(child: Text(context.tr('How we protect your data'), style: t.headlineSmall)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  for (final (icon, heading, text) in points)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: PsbcCard(
                        radius: PsbcRadii.lg,
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(icon, color: PsbcColors.primary, size: 28),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    context.tr(heading),
                                    style: t.titleMedium!.copyWith(color: PsbcColors.primaryInk),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(context.tr(text), style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 18),
                  const OscaFooter(compact: true),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
