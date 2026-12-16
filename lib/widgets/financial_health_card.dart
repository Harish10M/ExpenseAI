import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/expense_provider.dart';
import '../providers/budget_provider.dart';
import '../models/category.dart';
import '../utils/constants.dart';

/// Locally-calculated financial health score (0-100).
/// No AI needed — pure math from expense + budget data.
class FinancialHealthCard extends StatefulWidget {
  const FinancialHealthCard({super.key});

  @override
  State<FinancialHealthCard> createState() => _FinancialHealthCardState();
}

class _FinancialHealthCardState extends State<FinancialHealthCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1500));
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    // Respect reduced motion
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final reduce = MediaQuery.of(context).disableAnimations;
        if (reduce) {
          _ctrl.value = 1.0;
        } else {
          Future.delayed(const Duration(milliseconds: 400), () {
            if (mounted) _ctrl.forward();
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  // ── Score calculation ─────────────────────────────────────────────────────

  int _score(ExpenseProvider ep, BudgetProvider bp) {
    final breakdown = ep.categoryBreakdown;
    final monthlyTotal = ep.monthlyTotal;
    final totalBudget = bp.budgets.fold(0.0, (s, b) => s + b.amount);
    final now = DateTime.now();
    int score = 0;

    // Component 1: overall budget adherence (0-40 pts)
    if (totalBudget > 0) {
      final ratio = monthlyTotal / totalBudget;
      if (ratio <= 0.70) score += 40;
      else if (ratio <= 0.85) score += 34;
      else if (ratio <= 1.00) score += 26;
      else if (ratio <= 1.15) score += 16;
      else score += 6;
    } else {
      score += 20; // neutral — no budget set
    }

    // Component 2: category discipline (0-40 pts)
    int withBudget = 0;
    int underBudget = 0;
    for (final cat in ExpenseCategory.values) {
      final budget = bp.getBudgetAmount(cat.name);
      if (budget > 0) {
        withBudget++;
        if ((breakdown[cat] ?? 0) <= budget) underBudget++;
      }
    }
    if (withBudget > 0) {
      score += (underBudget / withBudget * 40).round();
    } else {
      score += 20;
    }

    // Component 3: spending trend (0-20 pts)
    int prevMonth = now.month - 1;
    int prevYear = now.year;
    if (prevMonth <= 0) { prevMonth += 12; prevYear -= 1; }
    final lastMonthTotal = ep.expenses
        .where((e) => e.date.month == prevMonth && e.date.year == prevYear)
        .fold(0.0, (s, e) => s + e.amount);
    if (lastMonthTotal > 0 && monthlyTotal > 0) {
      final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
      final projected = (monthlyTotal / now.day) * daysInMonth;
      if (projected < lastMonthTotal) score += 20;
      else if (projected < lastMonthTotal * 1.1) score += 12;
      else if (projected < lastMonthTotal * 1.3) score += 5;
    } else {
      score += 10;
    }

    return score.clamp(0, 100);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Consumer2<ExpenseProvider, BudgetProvider>(
      builder: (context, ep, bp, _) {
        final score = _score(ep, bp);
        final Color color;
        final String label;
        if (score >= 80) {
          color = AppColors.success;
          label = 'Excellent';
        } else if (score >= 60) {
          color = AppColors.primaryEnd;
          label = 'Good';
        } else if (score >= 40) {
          color = AppColors.accentAlt;
          label = 'Fair';
        } else {
          color = AppColors.accent;
          label = 'Needs Work';
        }

        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: cs.outline.withAlpha(38)),
          ),
          child: Row(
            children: [
              // Animated circular score
              AnimatedBuilder(
                animation: _anim,
                builder: (_, __) {
                  final display = (score * _anim.value).round();
                  return SizedBox(
                    width: 80,
                    height: 80,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          size: const Size(80, 80),
                          painter: _RingPainter(
                            progress: _anim.value * score / 100,
                            color: color,
                            bg: cs.onSurface.withAlpha(20),
                          ),
                        ),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('$display',
                                style: TextStyle(
                                    color: color,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900,
                                    height: 1)),
                            Text('/100',
                                style: TextStyle(
                                    color: cs.onSurface.withAlpha(89),
                                    fontSize: 10)),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('FINANCIAL HEALTH',
                        style: TextStyle(
                            color: cs.onSurface.withAlpha(115),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.2)),
                    const SizedBox(height: 4),
                    Text(label,
                        style: TextStyle(
                            color: color,
                            fontSize: 20,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(
                      _desc(score),
                      style: TextStyle(
                          color: cs.onSurface.withAlpha(128),
                          fontSize: 12,
                          height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _desc(int s) {
    if (s >= 80) return 'Great budget discipline this month!';
    if (s >= 60) return 'Spending mostly within limits.';
    if (s >= 40) return 'A few categories need attention.';
    return 'Review your budgets to improve.';
  }
}

// ── Custom ring painter ───────────────────────────────────────────────────────

class _RingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color bg;

  const _RingPainter({
    required this.progress,
    required this.color,
    required this.bg,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 5;
    const start = -math.pi / 2;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      start,
      2 * math.pi,
      false,
      Paint()
        ..color = bg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );

    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        2 * math.pi * progress,
        false,
        Paint()
          ..shader = SweepGradient(
            startAngle: start,
            endAngle: start + 2 * math.pi * progress,
            colors: [color.withAlpha(128), color],
            tileMode: TileMode.clamp,
          ).createShader(Rect.fromCircle(center: center, radius: radius))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter o) =>
      o.progress != progress || o.color != color;
}
