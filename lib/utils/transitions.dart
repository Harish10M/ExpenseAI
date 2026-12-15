import 'motion.dart';
import 'package:flutter/material.dart';
import 'package:animations/animations.dart';

/// Shared-axis horizontal page transition — use instead of MaterialPageRoute
/// for smooth horizontal slides between screens.
PageRouteBuilder<T> sharedAxisRoute<T>(
  Widget child, {
  SharedAxisTransitionType type = SharedAxisTransitionType.horizontal,
}) {
  return PageRouteBuilder<T>(
    pageBuilder: (context, animation, secondary) => child,
    transitionDuration: AppMotion.page,
    reverseTransitionDuration: AppMotion.exit,
    transitionsBuilder: (context, animation, secondary, child) {
      // Respect reduced-motion accessibility setting
      if (MediaQuery.disableAnimationsOf(context)) return child;
      return SharedAxisTransition(
        animation: animation,
        secondaryAnimation: secondary,
        transitionType: type,
        child: child,
      );
    },
  );
}

/// Fade-through transition — good for tab/section switches.
PageRouteBuilder<T> fadeThroughRoute<T>(Widget child) {
  return PageRouteBuilder<T>(
    pageBuilder: (context, animation, secondary) => child,
    transitionDuration: AppMotion.page,
    reverseTransitionDuration: AppMotion.exit,
    transitionsBuilder: (context, animation, secondary, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      return FadeThroughTransition(
        animation: animation,
        secondaryAnimation: secondary,
        child: child,
      );
    },
  );
}
