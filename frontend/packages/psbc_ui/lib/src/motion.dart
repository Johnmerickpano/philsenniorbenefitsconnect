import 'package:flutter/material.dart';

/// Shared motion values: short, eased, never bouncy.
abstract final class PsbcMotion {
  static const fast = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 180);
  static const count = Duration(milliseconds: 900);
  static const curve = Curves.easeOutCubic;

  /// True when the platform asks for reduced motion.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Plays a short fade + slide-up when it first appears. Give it a new [Key]
/// (or a different [id]) to replay the entrance, for example when a tab changes.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.duration = PsbcMotion.medium, this.offset = 8});
  final Widget child;
  final Duration duration;

  /// How far (in logical pixels) the content rises while fading in.
  final double offset;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: widget.duration);
  late final _curve = CurvedAnimation(parent: _controller, curve: PsbcMotion.curve);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller.isDismissed) {
      PsbcMotion.reduced(context) ? _controller.value = 1 : _controller.forward();
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _curve,
    child: widget.child,
    builder: (context, child) => Opacity(
      opacity: _curve.value,
      child: Transform.translate(offset: Offset(0, (1 - _curve.value) * widget.offset), child: child),
    ),
  );
}

/// Counts a whole number up from 0 (first build) or from the previous value.
class CountUpText extends StatelessWidget {
  const CountUpText({super.key, required this.value, required this.format, this.style});
  final num value;
  final String Function(num value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    if (PsbcMotion.reduced(context)) return Text(format(value), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: PsbcMotion.count,
      curve: PsbcMotion.curve,
      builder: (context, v, _) => Text(format(v.round()), style: style),
    );
  }
}
