import 'dart:math' as math;
import 'dart:ui' show Shader;

import 'package:flutter/material.dart';

import '../utils/formatters.dart';
import '../utils/motion.dart';
import 'home_privacy.dart';

/// One shared surface for the recorded total, categories, and budget.
class SpendingCardSurface extends StatefulWidget {
  const SpendingCardSurface({
    super.key,
    required this.animateWave,
    required this.child,
  });

  final bool animateWave;
  final Widget child;

  @override
  State<SpendingCardSurface> createState() => _SpendingCardSurfaceState();
}

class _SpendingCardSurfaceState extends State<SpendingCardSurface>
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave;

  @override
  void initState() {
    super.initState();
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 7200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncWave();
  }

  @override
  void didUpdateWidget(SpendingCardSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animateWave != widget.animateWave) _syncWave();
  }

  void _syncWave() {
    final canAnimate =
        widget.animateWave &&
        TickerMode.of(context) &&
        !MediaQuery.disableAnimationsOf(context);
    if (canAnimate && !_wave.isAnimating) {
      _wave.repeat();
    } else if (!canAnimate) {
      _wave.stop();
    }
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color.alphaBlend(
              colors.primary.withValues(alpha: dark ? .23 : .20),
              colors.surface,
            ),
            Color.alphaBlend(
              colors.primary.withValues(alpha: .035),
              colors.surface,
            ),
          ],
        ),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.primary.withValues(alpha: .20)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _SpendingWave(
                  reduceMotion ? const AlwaysStoppedAnimation(0) : _wave,
                  tint: dark
                      ? const Color(0xffc7a9ff)
                      : const Color(0xff8158cc),
                ),
              ),
            ),
          ),
          Material(type: MaterialType.transparency, child: widget.child),
        ],
      ),
    );
  }
}

class SpendingHero extends StatefulWidget {
  const SpendingHero({
    super.key,
    required this.title,
    required this.amount,
    required this.action,
    required this.onAction,
    this.spendingRevision = 0,
  });

  final String title;
  final double amount;
  final String action;
  final VoidCallback onAction;
  final int spendingRevision;

  @override
  State<SpendingHero> createState() => _SpendingHeroState();
}

class _SpendingHeroState extends State<SpendingHero> {
  bool _animateAmount = false;

  @override
  void didUpdateWidget(SpendingHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.amount != widget.amount) {
      _animateAmount = oldWidget.spendingRevision != widget.spendingRevision;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final hidden = HomePrivacy.of(context);
    final amount = widget.amount;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 5, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                HomePrivacy.mask(context, widget.title),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: widget.onAction,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_outward_rounded, size: 16),
                label: Text(widget.action),
              ),
            ],
          ),
          Semantics(
            label: hidden
                ? 'Amount hidden'
                : CurrencyFormatter.formatPrecise(amount),
            excludeSemantics: true,
            child: FittedBox(
              alignment: AlignmentDirectional.centerStart,
              fit: BoxFit.scaleDown,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: amount),
                duration: _animateAmount
                    ? AppMotion.duration(
                        context,
                        const Duration(milliseconds: 650),
                      )
                    : Duration.zero,
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => Text(
                  HomePrivacy.mask(
                    context,
                    CurrencyFormatter.formatPrecise(reduced ? amount : value),
                  ),
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: colors.onSurface,
                    fontSize: 52,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -1.8,
                    height: 1.05,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpendingWave extends CustomPainter {
  _SpendingWave(this.motion, {required this.tint})
    : _fade = LinearGradient(
        colors: [
          Colors.transparent,
          Colors.transparent,
          tint.withValues(alpha: .10),
          tint.withValues(alpha: .25),
        ],
        stops: const [0, .49, .73, 1],
      ).createShader(const Rect.fromLTWH(0, 0, 540, 260)),
      super(repaint: motion);

  final Animation<double> motion;
  final Color tint;
  final Shader _fade;
  static final _ribbons = List.generate(
    46,
    (i) => Path()
      ..moveTo(120 + i * 6, 320)
      ..cubicTo(
        450 + i * 3,
        230 - i * 6,
        300 + i * 3,
        50 + i * 4,
        620,
        -64 + i * 4,
      ),
    growable: false,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = _fade
      ..style = PaintingStyle.stroke
      ..strokeWidth = .95;
    final phase = math.pi * 2 * motion.value;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final waveHeight = math.min(size.height * .55, size.width * .72);
    canvas.scale(size.width / 540, waveHeight / 260);
    for (var group = 0; group < 2; group++) {
      final t = group == 0
          ? .48 + .25 * math.sin(phase)
          : .50 + .20 * math.sin(phase + math.pi * .65);
      canvas.save();
      canvas.translate(
        421.2 + (-.05 + .09 * t) * 540,
        140.4 + (.03 - .07 * t) * 260,
      );
      canvas.rotate((-7 + 16 * t) * math.pi / 180);
      canvas.scale(1.12 + .07 * t);
      canvas.translate(-421.2, -140.4);
      for (var i = group * 23; i < (group + 1) * 23; i++) {
        canvas.drawPath(_ribbons[i], paint);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpendingWave oldDelegate) =>
      oldDelegate.motion != motion || oldDelegate.tint != tint;
}
