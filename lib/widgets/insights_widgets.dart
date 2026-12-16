// lib/widgets/insights_widgets.dart
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';
import 'insights_painters.dart';

// ── Counting animated number text ──────────────────────────────────────────────
class CountingText extends StatefulWidget {
  final double value;
  final TextStyle? style;
  final Widget Function(String formatted)? builder;
  const CountingText({super.key, required this.value, this.style, this.builder});
  @override
  State<CountingText> createState() => _CountingTextState();
}

class _CountingTextState extends State<CountingText>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    _anim = Tween<double>(begin: 0, end: widget.value)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutQuart));
    _ctrl.forward();
  }
  @override
  void didUpdateWidget(CountingText old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) {
      _anim = Tween<double>(begin: _anim.value, end: widget.value)
          .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutQuart));
      _ctrl.forward(from: 0);
    }
  }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) {
        final formatted = CurrencyFormatter.format(_anim.value);
        if (widget.builder != null) return widget.builder!(formatted);
        return Text(formatted, style: widget.style);
      },
    );
  }
}

// ── Pulsing border container (warning cards) ───────────────────────────────────
class PulsingBorder extends StatefulWidget {
  final Widget child;
  final Color color;
  final double radius;
  const PulsingBorder({super.key, required this.child, required this.color, this.radius = 16});
  @override
  State<PulsingBorder> createState() => _PulsingBorderState();
}

class _PulsingBorderState extends State<PulsingBorder>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;
  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat(reverse: true);
    _anim = Tween<double>(begin: 0.15, end: 0.55)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, child) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(color: widget.color.withAlpha((255.0 * _anim.value).round()), width: 1.5),
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}

// ── Animated empty state with orbit dots ──────────────────────────────────────
class InsightsEmptyState extends StatefulWidget {
  const InsightsEmptyState({super.key});
  @override
  State<InsightsEmptyState> createState() => _InsightsEmptyStateState();
}

class _InsightsEmptyStateState extends State<InsightsEmptyState>
    with TickerProviderStateMixin {
  late AnimationController _pulseCtrl, _orbitCtrl;
  late Animation<double> _scale;
  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
      ..repeat(reverse: true);
    _scale = Tween<double>(begin: 0.95, end: 1.05)
        .animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
    _orbitCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 3000))
      ..repeat();
  }
  @override
  void dispose() { _pulseCtrl.dispose(); _orbitCtrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 140, height: 140,
          child: Stack(alignment: Alignment.center, children: [
            AnimatedBuilder(
              animation: _orbitCtrl,
              builder: (_, __) => CustomPaint(
                size: const Size(140, 140),
                painter: OrbitPainter(
                  angle: _orbitCtrl.value * 2 * math.pi,
                  color: AppColors.primaryEnd.withAlpha(128),
                ),
              ),
            ),
            ScaleTransition(
              scale: _scale,
              child: Container(
                width: 76, height: 76,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [BoxShadow(color: AppColors.primaryStart.withAlpha(89), blurRadius: 16, spreadRadius: 2)],
                ),
                child: const Icon(Icons.analytics_outlined, color: Colors.white, size: 32),
              ),
            ),
          ]),
        ),
        const SizedBox(height: 20),
        Text('No data yet', style: GoogleFonts.outfit(color: cs.onSurface, fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text('Add your first expense to see insights', style: GoogleFonts.outfit(color: cs.onSurface.withAlpha(115), fontSize: 13)),
      ]),
    );
  }
}

// ── Section header with gradient left bar ─────────────────────────────────────
Widget buildSectionHeader(String title, ColorScheme cs) {
  return Padding(
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
    child: Row(children: [
      Container(
        width: 3, height: 16,
        decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 8),
      Text(title.toUpperCase(), style: AppTextStyles.labelCaps.copyWith(
        color: cs.onSurface.withAlpha(128),
        letterSpacing: 1.8,
        fontFamily: GoogleFonts.outfit().fontFamily,
      )),
    ]),
  );
}

// ── Glassmorphic card helper ───────────────────────────────────────────────────
Widget glassCard({required Widget child, required ColorScheme cs, double radius = 20, EdgeInsetsGeometry? padding, EdgeInsetsGeometry margin = const EdgeInsets.symmetric(horizontal: 24)}) {
  return Padding(
    padding: margin,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: padding ?? const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: cs.surface.withAlpha(179),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: cs.outline.withAlpha(38)),
          ),
          child: child,
        ),
      ),
    ),
  );
}
