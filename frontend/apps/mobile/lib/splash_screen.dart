import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'home_screen.dart';

/// Opening animation (about 5 seconds) on a white background: the mark grows
/// in, the name appears, the mark beats gently like a heart, then everything
/// fades into the lookup screen. Tapping skips it; with the phone's
/// "remove animations" setting it is shortened to a brief still logo.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.next = const HomeScreen()});

  /// Screen shown after the animation.
  final Widget next;

  static const duration = Duration(seconds: 5);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: SplashScreen.duration);
  bool _left = false;

  // Timeline, as fractions of the 5 seconds.
  late final _markIn = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.0, 0.26, curve: Curves.easeOutBack),
  );
  late final _markFade = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.0, 0.16, curve: Curves.easeOut),
  );
  late final _nameIn = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.22, 0.42, curve: Curves.easeOutCubic),
  );
  late final _taglineIn = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.34, 0.56, curve: Curves.easeOutCubic),
  );
  late final _footerIn = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.48, 0.66, curve: Curves.easeOut),
  );
  late final _beat = CurvedAnimation(parent: _c, curve: const Interval(0.52, 0.84));
  late final _out = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.9, 1.0, curve: Curves.easeIn),
  );

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((status) {
      if (status == AnimationStatus.completed) _leave();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    if (MediaQuery.of(context).disableAnimations) {
      // Reduced motion: show the finished logo briefly, no movement.
      _c.value = 0.88;
      Future<void>.delayed(const Duration(milliseconds: 1200), _leave);
    } else {
      _c.forward();
    }
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, _, _) => widget.next,
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Two soft heartbeats: 1.0 → 1.05 → 1.0, twice.
  double _beatScale(double t) {
    if (t <= 0 || t >= 1) return 1;
    final phase = (t * 2) % 1; // two beats
    final pulse = phase < 0.35
        ? Curves.easeOut.transform(phase / 0.35)
        : 1 - Curves.easeInOut.transform((phase - 0.35) / 0.65);
    return 1 + 0.05 * pulse;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final mark = (width * 0.42).clamp(120.0, 200.0);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.white, systemNavigationBarColor: Colors.white),
      child: Scaffold(
        backgroundColor: Colors.white,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _leave,
          child: Semantics(
            label: 'PhilSenior Benefits Connect',
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final fadeOut = 1 - _out.value;
                  return Opacity(
                    opacity: fadeOut.clamp(0, 1),
                    child: SafeArea(
                      // Full width so every line is centred on the screen.
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          children: [
                            const Spacer(flex: 5),
                            // The mark: grows in, then beats.
                            Opacity(
                              opacity: _markFade.value.clamp(0, 1),
                              child: Transform.scale(
                                scale: (0.55 + 0.45 * _markIn.value) * _beatScale(_beat.value),
                                child: PsbcLogoMark(size: mark),
                              ),
                            ),
                            SizedBox(height: mark * 0.16),
                            // PHILSENIOR rises into place.
                            Opacity(
                              opacity: _nameIn.value.clamp(0, 1),
                              child: Transform.translate(
                                offset: Offset(0, 18 * (1 - _nameIn.value)),
                                child: Text(
                                  'PHILSENIOR',
                                  style: TextStyle(
                                    fontSize: mark * 0.2,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: mark * 0.024,
                                    color: PsbcColors.primary,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: mark * 0.03),
                            // BENEFITS CONNECT spreads out as it fades in.
                            Opacity(
                              opacity: _taglineIn.value.clamp(0, 1),
                              child: Text(
                                'BENEFITS CONNECT',
                                style: TextStyle(
                                  fontSize: mark * 0.085,
                                  fontWeight: FontWeight.w400,
                                  letterSpacing: mark * (0.02 + 0.028 * _taglineIn.value),
                                  color: PsbcColors.primary,
                                ),
                              ),
                            ),
                            const Spacer(flex: 4),
                            // Progress line and the office name.
                            Opacity(
                              opacity: _footerIn.value.clamp(0, 1),
                              child: Column(
                                children: [
                                  SizedBox(
                                    width: 120,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(2),
                                      child: LinearProgressIndicator(
                                        value: _c.value,
                                        minHeight: 3,
                                        backgroundColor: PsbcColors.primary.withValues(alpha: 0.12),
                                        color: PsbcColors.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Text(
                                    'Office for Senior Citizens Affairs',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 15, color: PsbcColors.primaryInk.withValues(alpha: 0.8)),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'City of Oroquieta',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 13, color: PsbcColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 36),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
