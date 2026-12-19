import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Short, finite animations; honours the system's reduced-motion preference.
class MotionEntrance extends StatelessWidget {
  const MotionEntrance({super.key, required this.child, this.distance = 14});
  final Widget child;
  final double distance;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 420),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (context, value, child) => Opacity(
      opacity: value,
      child: Transform.translate(
        offset: Offset(0, distance * (1 - value)),
        child: child,
      ),
    ),
  );
}

class MotionIllustration extends StatelessWidget {
  const MotionIllustration({
    super.key,
    required this.child,
    this.gentle = false,
  });
  final Widget child;
  final bool gentle;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: gentle ? 650 : 800),
    child: child,
    builder: (context, value, child) => Transform.translate(
      offset: Offset(0, -math.sin(value * math.pi) * (gentle ? 4 : 10)),
      child: Transform.rotate(
        angle: gentle ? 0 : math.sin(value * math.pi * 2) * .06 * (1 - value),
        child: child,
      ),
    ),
  );
}

class ActionMotion extends StatelessWidget {
  const ActionMotion({super.key, required this.kind, required this.label});
  final String kind, label;
  @override
  Widget build(BuildContext context) {
    final loss = kind == 'death';
    final color = loss ? const Color(0xFFC58C68) : const Color(0xFF168A57);
    final asset = ['death', 'feed', 'treatment', 'flock'].contains(kind)
        ? 'chicken-icon'
        : 'basket-mark';
    return Semantics(
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          MotionIllustration(
            gentle: loss,
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .1),
                    shape: BoxShape.circle,
                  ),
                  child: Image.asset(
                    'assets/illustrations/$asset.png',
                    width: 72,
                    height: 72,
                    excludeFromSemantics: true,
                  ),
                ),
                CircleAvatar(
                  backgroundColor: color,
                  radius: 15,
                  child: Icon(
                    loss ? Icons.favorite_outline : Icons.check,
                    color: Colors.white,
                    size: 19,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

Future<void> showActionMotion(
  BuildContext context,
  String kind,
  String label,
) async {
  if (MediaQuery.disableAnimationsOf(context)) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (ctx) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 950),
      onEnd: () {
        if (ctx.mounted && ModalRoute.of(ctx)?.isCurrent == true) {
          Navigator.pop(ctx);
        }
      },
      builder: (_, value, child) => AlertDialog(
        content: ActionMotion(kind: kind, label: label),
      ),
    ),
  );
}

class KadurnoTransitions extends PageTransitionsBuilder {
  const KadurnoTransitions();
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final curved = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: curved.drive(
          Tween(begin: const Offset(.035, .02), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}
