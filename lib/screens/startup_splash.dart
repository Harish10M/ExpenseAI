import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/constants.dart';

/// Bootstrap owns this timeline so the loading and auth views share one intro.
class StartupSplash extends StatelessWidget {
  const StartupSplash({
    super.key,
    this.progress = const AlwaysStoppedAnimation(1),
  });

  static const background = Color(0xff090b14);
  static const entranceDuration = Duration(milliseconds: 1650);
  static const mark = AssetImage(AppStrings.appMarkAsset);
  static const _ease = Cubic(.22, 1, .36, 1);

  final Animation<double> progress;

  static double _phase(double progress, int delay, int duration) {
    final total = entranceDuration.inMilliseconds;
    return Interval(
      delay / total,
      (delay + duration) / total,
      curve: _ease,
    ).transform(progress);
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: Semantics(
          label: '${AppStrings.appName} is loading',
          excludeSemantics: true,
          child: LayoutBuilder(
            builder: (context, bounds) {
              final compositionWidth = math.min(bounds.maxWidth * .91, 390.0);
              final size = ((compositionWidth - 36) * .17).clamp(40.0, 60.0);
              return Stack(
                fit: StackFit.expand,
                children: [
                  const CustomPaint(painter: _MidnightBackdrop()),
                  Center(
                    child: Transform.translate(
                      offset: const Offset(0, -17),
                      child: AnimatedBuilder(
                        animation: progress,
                        builder: (context, _) =>
                            _lockup(reducedMotion ? 1 : progress.value, size),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _lockup(double progress, double size) {
    final markReveal = _phase(progress, 0, 760);
    final nameReveal = _phase(progress, 95, 760);
    final underline = _phase(progress, 440, 720);
    final glow = _phase(progress, 0, 1650);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: Transform.scale(
              scaleX: 1.25 + .51 * glow,
              scaleY: 1.68 + .72 * glow,
              child: Opacity(
                opacity: glow,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        Color(0x217359bf),
                        Color(0x19383371),
                        Colors.transparent,
                      ],
                      stops: [0, .38, .68],
                      radius: .72,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 29, bottom: 20),
          child: ClipRect(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Opacity(
                  opacity: markReveal,
                  child: Transform.translate(
                    offset: Offset(0, size * .95 * (1 - markReveal)),
                    child: Transform.rotate(
                      angle: -.14 * (1 - markReveal),
                      child: Image(image: mark, width: size * .98),
                    ),
                  ),
                ),
                const SizedBox(width: 1),
                Opacity(
                  opacity: nameReveal,
                  child: Transform.translate(
                    offset: Offset(0, size * .68 * (1 - nameReveal)),
                    child: Text(
                      'harchu',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: size,
                        height: 1.15,
                        letterSpacing: -.075 * size,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xfff5f2ff),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          bottom: 11,
          left: size * .35,
          right: size * .35,
          child: Opacity(
            opacity: underline,
            child: Transform.scale(
              scaleX: .08 + .92 * underline,
              child: const SizedBox(
                height: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        Color(0xffaa8bef),
                        Color(0xffc4b8ff),
                        Colors.transparent,
                      ],
                      stops: [0, .37, .57, 1],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: -size * .36,
          top: 13,
          child: _CurrencyPop(
            symbol: '₹',
            progress: _phase(progress, 720, 540),
            size: size * .41,
            angle: -11 * math.pi / 180,
            color: const Color(0xffc3adfa),
          ),
        ),
        Positioned(
          right: -size * .34,
          top: 21,
          child: _CurrencyPop(
            symbol: r'$',
            progress: _phase(progress, 875, 540),
            size: size * .41,
            angle: 12 * math.pi / 180,
            color: const Color(0xff9dbcf0),
          ),
        ),
      ],
    );
  }
}

class _MidnightBackdrop extends CustomPainter {
  const _MidnightBackdrop();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height * .52);
    canvas.scale(size.width * .95, size.height * .65);
    final bounds = Rect.fromCenter(
      center: Offset.zero,
      width: 1 / .95,
      height: 2,
    );
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xff17162f), StartupSplash.background],
          stops: [0, .78],
          radius: 1,
        ).createShader(const Rect.fromLTWH(-.5, -.5, 1, 1)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MidnightBackdrop oldDelegate) => false;
}

class _CurrencyPop extends StatelessWidget {
  const _CurrencyPop({
    required this.symbol,
    required this.progress,
    required this.size,
    required this.angle,
    required this.color,
  });

  static final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: .63, end: 1.07), weight: 68),
    TweenSequenceItem(tween: Tween(begin: 1.07, end: 1), weight: 32),
  ]);
  static final _travel = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 13, end: -2), weight: 68),
    TweenSequenceItem(tween: Tween(begin: -2, end: 0), weight: 32),
  ]);

  final String symbol;
  final double progress, size, angle;
  final Color color;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: .92 * math.min(1, progress / .68),
    child: Transform.translate(
      offset: Offset(0, _travel.transform(progress)),
      child: Transform.rotate(
        angle: angle * math.min(1, progress / .68),
        child: Transform.scale(
          scale: _scale.transform(progress),
          child: Text(
            symbol,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontFamily: 'Roboto',
              color: color,
              fontSize: size,
              height: 1,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    ),
  );
}
