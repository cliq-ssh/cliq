import 'package:flutter/widgets.dart';

/// Zooms its [child] in from nothing, with a slight overshoot, when first built.
///
/// Give it a new [key] to play the animation again.
class const ZoomInAnimation({
  super.key,
  required final Widget child,
  final Duration duration = const Duration(milliseconds: 250),
  final Curve curve = Curves.easeOutBack,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: curve,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: child,
    );
  }
}
