import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/motion.dart';

/// A labeled floating dock with a moving selection pill and a separate Add action.
class BottomNav extends StatelessWidget {
  const BottomNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onAddTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onAddTap;

  static const _destinations = [
    (label: 'Home', glyph: _DockGlyph.home),
    (label: 'Activity', glyph: _DockGlyph.activity),
    (label: 'Add', glyph: null),
    (label: 'Stats', glyph: _DockGlyph.stats),
    (label: 'Goals', glyph: _DockGlyph.goals),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.page;
    final inset = MediaQuery.sizeOf(context).width < 340 ? 8.0 : 18.0;
    final outerRadius = BorderRadius.circular(42);
    final selectionRadius = BorderRadius.circular(34);

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: EdgeInsets.fromLTRB(inset, 6, inset, 6),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: dark ? theme.cardColor : colors.surface,
                border: Border.all(color: colors.outlineVariant),
                borderRadius: outerRadius,
                boxShadow: [
                  BoxShadow(
                    color: colors.shadow.withValues(alpha: dark ? .32 : .14),
                    blurRadius: 22,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final segmentWidth =
                        constraints.maxWidth / _destinations.length;
                    return Stack(
                      children: [
                        if (currentIndex != 2)
                          PositionedDirectional(
                            start: 0,
                            top: 0,
                            bottom: 0,
                            width: segmentWidth,
                            child: AnimatedSlide(
                              offset: Offset(
                                currentIndex.toDouble() *
                                    (Directionality.of(context) ==
                                            TextDirection.rtl
                                        ? -1
                                        : 1),
                                0,
                              ),
                              duration: motion,
                              curve: Curves.easeOutCubic,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: selectionRadius,
                                ),
                              ),
                            ),
                          ),
                        Row(
                          children: [
                            for (final (index, item) in _destinations.indexed)
                              Expanded(
                                child: _item(
                                  context,
                                  label: item.label,
                                  glyph: item.glyph,
                                  selected: index == currentIndex && index != 2,
                                  onPressed: index == 2
                                      ? onAddTap
                                      : () => onTap(index),
                                  colors: colors,
                                  radius: selectionRadius,
                                  motion: motion,
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context, {
    required String label,
    required _DockGlyph? glyph,
    required bool selected,
    required VoidCallback onPressed,
    required ColorScheme colors,
    required BorderRadius radius,
    required Duration motion,
  }) {
    final isAdd = glyph == null;
    final tooltip = isAdd ? 'Add transaction' : label;
    final foreground = selected || isAdd
        ? colors.primary
        : colors.onSurfaceVariant;
    final labelStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: foreground,
      fontSize: 12,
      fontWeight: selected || isAdd ? FontWeight.w700 : FontWeight.w500,
    );

    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: isAdd ? null : selected,
        label: tooltip,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: () {
              if (!selected) HapticFeedback.selectionClick();
              onPressed();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
                child: ExcludeSemantics(
                  child: AnimatedScale(
                    scale: selected ? 1 : .96,
                    duration: motion,
                    curve: Curves.easeOutCubic,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TweenAnimationBuilder<Color?>(
                          tween: ColorTween(end: foreground),
                          duration: motion,
                          builder: (context, color, _) => glyph == null
                              ? CircleAvatar(
                                  radius: 21,
                                  backgroundColor: colors.primary,
                                  child: Icon(
                                    Icons.add_rounded,
                                    color: colors.onPrimary,
                                    size: 28,
                                  ),
                                )
                              : TweenAnimationBuilder<double>(
                                  key: ValueKey(selected),
                                  tween: Tween<double>(
                                    begin: selected && motion != Duration.zero
                                        ? 0
                                        : 1,
                                    end: 1,
                                  ),
                                  duration: motion == Duration.zero
                                      ? Duration.zero
                                      : const Duration(milliseconds: 460),
                                  curve: AppMotion.entranceCurve,
                                  builder: (context, t, child) {
                                    final lift = 4 * (1 - (2 * t - 1).abs());
                                    return Transform.translate(
                                      offset: Offset(0, -lift),
                                      child: Transform.scale(
                                        scale: t < .5
                                            ? .75 + t * .96
                                            : 1.23 - (t - .5) * .46,
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: CustomPaint(
                                    size: const Size(26, 26),
                                    painter: _DockIconPainter(
                                      glyph,
                                      color ?? foreground,
                                    ),
                                  ),
                                ),
                        ),
                        if (!isAdd) ...[
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(label, style: labelStyle, maxLines: 1),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _DockGlyph { home, activity, stats, goals }

/// Reference silhouettes drawn as vectors so every icon shares the same stroke.
class _DockIconPainter extends CustomPainter {
  const _DockIconPainter(this.glyph, this.color);
  final _DockGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 28, size.height / 28);
    final ink = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    switch (glyph) {
      case _DockGlyph.home:
        final home = Path()
          ..moveTo(12, 3.6)
          ..quadraticBezierTo(14, 2.4, 16, 3.6)
          ..lineTo(24, 8.6)
          ..quadraticBezierTo(25.5, 9.6, 25, 11.7)
          ..lineTo(23.4, 21.5)
          ..quadraticBezierTo(23, 24, 20.4, 24)
          ..lineTo(7.6, 24)
          ..quadraticBezierTo(5, 24, 4.6, 21.5)
          ..lineTo(3, 11.7)
          ..quadraticBezierTo(2.5, 9.6, 4, 8.6)
          ..close();
        final door = Path()
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(13, 16.5, 2, 4.5),
              const Radius.circular(1),
            ),
          );
        canvas.drawPath(
          Path.combine(PathOperation.difference, home, door),
          Paint()..color = color,
        );
      case _DockGlyph.activity:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(5, 2, 18, 24),
            const Radius.circular(3),
          ),
          ink,
        );
        for (final y in [8.0, 14.0, 20.0]) {
          canvas.drawCircle(Offset(9, y), .8, Paint()..color = color);
          canvas.drawLine(Offset(13, y), Offset(19, y), ink);
        }
      case _DockGlyph.stats:
        for (final (i, h) in [9.0, 20.0, 14.0].indexed) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(4 + i * 8.0, 24 - h, 4.5, h),
              const Radius.circular(2),
            ),
            Paint()..color = color,
          );
        }
      case _DockGlyph.goals:
        canvas.drawCircle(const Offset(14, 14), 11, ink);
        canvas.drawCircle(const Offset(14, 14), 6, ink);
        canvas.drawCircle(const Offset(14, 14), 1.5, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(covariant _DockIconPainter oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color;
}
