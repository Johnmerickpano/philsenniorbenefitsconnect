import 'package:flutter/material.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'payout_watch.dart';

/// Record result: beneficiary info, next payout and proxy guidance.
class ResultScreen extends StatelessWidget {
  const ResultScreen({super.key, required this.result, this.payoutChange = PayoutChange.none});
  final LookupResult result;

  /// Whether the payout schedule changed since this phone last showed it.
  final PayoutChange payoutChange;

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
                  // Back bar
                  Material(
                    color: PsbcColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(PsbcRadii.xl),
                      side: const BorderSide(color: PsbcColors.border),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(PsbcRadii.xl),
                      onTap: () => Navigator.of(context).pop(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: const BoxDecoration(color: PsbcColors.mint, shape: BoxShape.circle),
                              child: const Icon(Icons.arrow_back_rounded, color: PsbcColors.primary),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Text(context.tr('Search another ID'), style: t.titleMedium)),
                            Text(result.oscaId, style: t.bodyMedium!.copyWith(color: PsbcColors.textSubtle)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (payoutChange != PayoutChange.none) ...[
                    _PayoutChangeBanner(change: payoutChange),
                    const SizedBox(height: 16),
                  ],
                  _BeneficiaryCard(result: result),
                  const SizedBox(height: 16),
                  if (result.eligible)
                    result.payout == null ? const _NoPayoutCard() : _PayoutCard(payout: result.payout!)
                  else
                    _NotEligibleCard(reason: result.eligibilityReason),
                  const SizedBox(height: 16),
                  const _ProxyGuidance(),
                  const SizedBox(height: 30),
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

/// Deep green header card: name, eligibility and the three key facts, with
/// the PhilSenior mark as a soft watermark.
class _BeneficiaryCard extends StatelessWidget {
  const _BeneficiaryCard({required this.result});
  final LookupResult result;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final badgeText = context.tr(result.eligible ? 'Eligible' : 'Not eligible').toUpperCase();
    Widget fact(String label, String value, int flex) => Expanded(
      flex: flex,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(PsbcRadii.md),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr(label), style: t.bodySmall!.copyWith(color: Colors.white.withValues(alpha: 0.72))),
            const SizedBox(height: 6),
            Text(
              value,
              style: t.titleSmall!.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(PsbcRadii.xl),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [PsbcColors.primary, Color(0xFF0F4A43)],
        ),
        boxShadow: [
          BoxShadow(color: PsbcColors.primaryInk.withValues(alpha: 0.22), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          // Watermark: the logo in white, faded, bleeding off the right edge.
          Positioned(
            right: -34,
            bottom: -26,
            child: Opacity(
              opacity: 0.13,
              child: ColorFiltered(
                colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                child: const PsbcLogoMark(size: 190),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          context.tr('Beneficiary information').toUpperCase(),
                          style: t.labelMedium!.copyWith(color: Colors.white.withValues(alpha: 0.75), letterSpacing: 2),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: result.eligible ? Colors.white : PsbcColors.warningBg,
                        borderRadius: BorderRadius.circular(PsbcRadii.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            result.eligible ? Icons.check_circle : Icons.info_outline,
                            size: 18,
                            color: result.eligible ? PsbcColors.primary : PsbcColors.warning,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            badgeText,
                            style: t.labelLarge!.copyWith(
                              color: result.eligible ? PsbcColors.primary : PsbcColors.warning,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  result.fullName,
                  style: t.headlineMedium!.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 18),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      fact('OSCA ID', result.oscaId, 5),
                      const SizedBox(width: 10),
                      fact('Barangay', result.barangay, 5),
                      const SizedBox(width: 10),
                      fact('Age', '${result.age}', 3),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Payout "ticket": amount on top, a perforated tear line, then date and venue.
class _PayoutCard extends StatelessWidget {
  const _PayoutCard({required this.payout});
  final LookupPayout payout;

  static const _ticket = Color(0xFFE8F2EC);
  static const _ticketBorder = Color(0xFFC5DDD0);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget label(String text) => Text(
      context.tr(text).toUpperCase(),
      style: t.labelMedium!.copyWith(color: PsbcColors.textMuted, letterSpacing: 1.4, fontWeight: FontWeight.w700),
    );
    Widget detail(IconData icon, String title, String value, [String? sub]) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, color: PsbcColors.primary, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              label(title),
              const SizedBox(height: 4),
              Text(value, style: t.titleLarge!.copyWith(color: PsbcColors.primaryInk)),
              if (sub != null) Text(sub, style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted)),
            ],
          ),
        ),
      ],
    );
    return PsbcCard(
      radius: PsbcRadii.xl,
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: PsbcColors.mint, borderRadius: BorderRadius.circular(PsbcRadii.md)),
                child: const PsbcLogoMark(size: 36),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  context.tr('Quarterly pension payout schedule').toUpperCase(),
                  style: t.titleMedium!.copyWith(
                    color: PsbcColors.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ],
          ),
          if (payout.updatedAt != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.schedule_rounded, size: 18, color: PsbcColors.textMuted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${context.tr('Updated')}: ${Fmt.date(payout.updatedAt)}',
                    style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: _ticket,
                  borderRadius: BorderRadius.circular(PsbcRadii.lg),
                  border: Border.all(color: _ticketBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label('Amount'),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              Fmt.money(payout.amount),
                              style: t.displaySmall!.copyWith(color: PsbcColors.primary, fontWeight: FontWeight.w900),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 1, child: CustomPaint(painter: _DashPainter(_ticketBorder))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          detail(
                            Icons.calendar_today_rounded,
                            'Confirmed date',
                            '${Fmt.isoDate(payout.date)} (${Fmt.timeOfDay(payout.time)})',
                          ),
                          const SizedBox(height: 18),
                          detail(Icons.location_on_rounded, 'Venue location', payout.venueName, payout.venueAddress),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Ticket notches on the tear line.
              for (final left in [true, false])
                Positioned(
                  top: 0,
                  bottom: 0,
                  left: left ? -9 : null,
                  right: left ? null : -9,
                  child: Align(
                    alignment: const Alignment(0, -0.12),
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: PsbcColors.surface,
                        shape: BoxShape.circle,
                        border: Border.all(color: _ticketBorder),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (payout.instructions != null) ...[
            const SizedBox(height: 14),
            Text(payout.instructions!, style: t.bodyLarge),
          ],
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.badge_outlined, size: 22, color: PsbcColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.tr('Please bring your OSCA Senior ID card on payout day.'),
                  style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var x = 14.0; x < size.width - 14; x += 10) {
      canvas.drawLine(Offset(x, 0), Offset(x + 5, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}

class _NoPayoutCard extends StatelessWidget {
  const _NoPayoutCard();

  @override
  Widget build(BuildContext context) => InfoNotice(
    large: true,
    icon: Icons.event_busy_outlined,
    title: context.tr('No upcoming payout schedule yet'),
    message: context.tr('OSCA has not announced the next payout date for your barangay. Please check again later.'),
    background: PsbcColors.surface,
    foreground: PsbcColors.primary,
  );
}

class _NotEligibleCard extends StatelessWidget {
  const _NotEligibleCard({required this.reason});
  final String reason;

  @override
  Widget build(BuildContext context) {
    final message = switch (reason) {
      'PAYOUT_ON_HOLD' => 'Your payout is on hold while OSCA reviews your record. Please visit the OSCA office.',
      'UNDER_AGE' => 'The social pension starts at age 60.',
      _ => 'Your record is not active for payouts. Please visit the OSCA office to update your record.',
    };
    return InfoNotice(
      large: true,
      icon: Icons.info_outline,
      title: context.tr('No payout schedule to show'),
      message: context.tr(message),
      background: PsbcColors.warningBg,
      foreground: PsbcColors.warning,
    );
  }
}

/// Collapsible checklist of what a representative must bring.
class _ProxyGuidance extends StatefulWidget {
  const _ProxyGuidance();

  @override
  State<_ProxyGuidance> createState() => _ProxyGuidanceState();
}

class _ProxyGuidanceState extends State<_ProxyGuidance> {
  bool _open = true;

  static const _items = [
    'Original OSCA Senior ID Card',
    'Valid Government-issued ID of Authorized Representative',
    'Signed Authorization Letter or Barangay Certificate of Representation',
    'Medical Certificate (if required)',
  ];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return PsbcCard(
      radius: PsbcRadii.xl,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(PsbcRadii.xl),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 14, 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: const BoxDecoration(color: PsbcColors.mint, shape: BoxShape.circle),
                    child: const Icon(Icons.group_rounded, color: PsbcColors.primary),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr('Representative / Proxy Claim Guidance'),
                          style: t.titleLarge!.copyWith(color: PsbcColors.primaryInk),
                        ),
                        const SizedBox(height: 8),
                        Pill(
                          context.tr('Official requirement'),
                          background: PsbcColors.cream,
                          foreground: PsbcColors.textMuted,
                          border: PsbcColors.border,
                          radius: PsbcRadii.pill,
                        ),
                      ],
                    ),
                  ),
                  Semantics(
                    label: context.tr(_open ? 'Hide' : 'Show'),
                    child: AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.expand_more_rounded, size: 30, color: PsbcColors.textMuted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          context.tr(
                            'For senior citizens who cannot come in person due to illness or physical disability, an authorized representative may collect the pension by bringing:',
                          ),
                          style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted),
                        ),
                        const SizedBox(height: 14),
                        for (final item in _items)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            decoration: BoxDecoration(
                              color: PsbcColors.cream,
                              borderRadius: BorderRadius.circular(PsbcRadii.md),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(Icons.check_circle, color: PsbcColors.primary, size: 26),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    context.tr(item),
                                    style: t.bodyLarge!.copyWith(color: PsbcColors.primaryInk),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// "Your payout schedule was updated" notice, shown above the record when the
/// schedule differs from the one this phone showed last time.
class _PayoutChangeBanner extends StatelessWidget {
  const _PayoutChangeBanner({required this.change});
  final PayoutChange change;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final updated = change == PayoutChange.updated;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: PsbcColors.warningBg,
          borderRadius: BorderRadius.circular(PsbcRadii.lg),
          border: Border.all(color: PsbcColors.warningBorder, width: 1.5),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.notifications_active_rounded, color: PsbcColors.warning, size: 32),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.tr(updated ? 'Your payout schedule was updated' : 'Your payout schedule was removed'),
                    style: t.titleLarge!.copyWith(color: PsbcColors.warning, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    context.tr(
                      updated
                          ? 'The date, time, place or amount changed since you last checked. Please read the new schedule below.'
                          : 'There is no payout schedule for you right now. Please check again later or visit the OSCA office.',
                    ),
                    style: t.bodyLarge!.copyWith(color: PsbcColors.text),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
