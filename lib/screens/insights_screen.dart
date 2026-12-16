// lib/screens/insights_screen.dart
import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dart:ui';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/expense_provider.dart';
import '../providers/budget_provider.dart';
import '../services/insights_service.dart';
import '../services/subscription_service.dart';
import '../models/category.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen>
    with TickerProviderStateMixin {
  int _touchedPieIndex = -1;

  // Animation Choreography
  late AnimationController _headerCtrl; // 700ms - hero fade+slide
  late AnimationController
      _masterCtrl; // 1400ms - everything below (bars, pie, cards)
  late AnimationController
      _scoreRingCtrl; // 1600ms easeOutQuart - health ring sweep
  late AnimationController
      _personalityCtrl; // 800ms elasticOut - personality card bounce

  late Animation<double> _headerFade;
  late Animation<Offset> _headerSlide;
  late Animation<double> _masterAnim;
  late Animation<double> _scoreRingAnim;
  late Animation<double> _personalityScale;

  @override
  void initState() {
    super.initState();

    _headerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _headerFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOut),
    );
    _headerSlide =
        Tween<Offset>(begin: const Offset(0.0, 0.08), end: Offset.zero).animate(
      CurvedAnimation(parent: _headerCtrl, curve: Curves.easeOutCubic),
    );

    _masterCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _masterAnim =
        CurvedAnimation(parent: _masterCtrl, curve: Curves.easeOutCubic);

    _scoreRingCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _scoreRingAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _scoreRingCtrl, curve: Curves.easeOutQuart),
    );

    _personalityCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _personalityScale = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _personalityCtrl, curve: Curves.elasticOut),
    );

    // Run animations
    _headerCtrl.forward();
    _masterCtrl.forward();
    _scoreRingCtrl.forward();
    _personalityCtrl.forward();
  }

  @override
  void dispose() {
    _headerCtrl.dispose();
    _masterCtrl.dispose();
    _scoreRingCtrl.dispose();
    _personalityCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Consumer2<ExpenseProvider, BudgetProvider>(
        builder: (context, expenseProvider, budgetProvider, _) {
          final expenses = expenseProvider.expenses;
          final breakdown = expenseProvider.categoryBreakdown;
          final monthlyTotal = expenseProvider.monthlyTotal;
          final trend = expenseProvider.monthlyTrend(months: 6);
          final dailyAvg = expenseProvider.dailyAverage;
          final subscriptions = SubscriptionService.detect(expenses);
          final insights = InsightsService.generateInsights(
            expenses: expenses,
            monthlyTotal: monthlyTotal,
            breakdown: breakdown,
            dailyAvg: dailyAvg,
          );

          // Calculate Health Score Parameters
          bool anyBudgetExceeded = false;
          int overBudgetCategoryCount = 0;
          for (final e in breakdown.entries) {
            final b = budgetProvider.getBudgetAmount(e.key.name);
            if (b > 0 && e.value > b) {
              anyBudgetExceeded = true;
              overBudgetCategoryCount++;
            }
          }
          if (overBudgetCategoryCount > 3) overBudgetCategoryCount = 3;

          final totalBudget = budgetProvider.totalMonthlyBudget;
          final projectedSpending = dailyAvg * 30;
          final isSpendingPaceHigh =
              totalBudget > 0 && projectedSpending > totalBudget * 1.2;

          bool spendingIsDown = false;
          if (trend.length >= 2) {
            final currentMonthSpend = trend.last.total;
            final prevMonthSpend = trend[trend.length - 2].total;
            if (currentMonthSpend < prevMonthSpend) {
              spendingIsDown = true;
            }
          }

          return CustomScrollView(
            physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              // Hero Header (Violet → Cyan full bleed)
              SliverToBoxAdapter(
                child: _buildHeroHeader(
                    monthlyTotal, dailyAvg, expenses.length, cs),
              ),

              if (expenseProvider.isLoading)
                const SliverFillRemaining(
                  child: Center(
                    child: CircularProgressIndicator(
                        color: AppColors.primaryStart, strokeWidth: 2),
                  ),
                )
              else ...[
                // Health Score Ring (Speedometer style)
                SliverToBoxAdapter(
                  child: _buildHealthScoreRing(
                    anyBudgetExceeded,
                    isSpendingPaceHigh,
                    overBudgetCategoryCount,
                    spendingIsDown,
                    cs,
                  ),
                ),

                // Monthly Trend with Sparkline LineChart overlay
                SliverToBoxAdapter(
                  child: _buildSectionHeader('Monthly Trend', cs),
                ),
                SliverToBoxAdapter(
                  child: _buildTrendChart(trend, cs),
                ),

                // Category Breakdown Pie & Glassmorphic Cards
                if (breakdown.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _buildSectionHeader('Category Breakdown', cs),
                  ),
                  SliverToBoxAdapter(
                    child: _buildPieChart(breakdown, monthlyTotal, cs),
                  ),
                  SliverToBoxAdapter(
                    child: _buildCategoryBars(
                        breakdown, monthlyTotal, budgetProvider, cs),
                  ),
                ],

                // Recurring Payments & Subscriptions
                if (subscriptions.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _buildSectionHeader('Recurring Payments', cs),
                  ),
                  SliverToBoxAdapter(
                    child: _buildSubscriptions(subscriptions, cs),
                  ),
                ],

                // Cash Flow Heatmap with glowing spent days
                SliverToBoxAdapter(
                  child: _buildSectionHeader('Cash Flow Heatmap', cs),
                ),
                SliverToBoxAdapter(
                  child: _buildCashFlowHeatmap(expenseProvider, cs),
                ),

                // Spending Personality (Tinted bounce card)
                SliverToBoxAdapter(
                  child: _buildSectionHeader('Spending Personality', cs),
                ),
                SliverToBoxAdapter(
                  child: _buildSpendingPersonality(expenseProvider, cs),
                ),

                // Staggered tip cards with pulsing warnings
                if (insights.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: _buildSectionHeader('Smart Tips', cs),
                  ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (ctx, i) {
                        final start = (0.5 + i * 0.1).clamp(0.0, 1.0);
                        final slide = Tween<Offset>(
                                begin: const Offset(0.0, 0.2), end: Offset.zero)
                            .animate(
                          CurvedAnimation(
                            parent: _masterCtrl,
                            curve: Interval(start, 1.0,
                                curve: Curves.easeOutCubic),
                          ),
                        );
                        final fade =
                            Tween<double>(begin: 0.0, end: 1.0).animate(
                          CurvedAnimation(
                            parent: _masterCtrl,
                            curve: Interval(start, 1.0, curve: Curves.ease),
                          ),
                        );

                        return FadeTransition(
                          opacity: fade,
                          child: SlideTransition(
                            position: slide,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                              child: _buildInsightCard(insights[i], cs),
                            ),
                          ),
                        );
                      },
                      childCount: insights.length,
                    ),
                  ),
                ],

                // Pulsing + orbiting Empty State
                if (expenses.isEmpty)
                  SliverFillRemaining(
                    child: AnimatedEmptyState(cs: cs),
                  ),

                SliverToBoxAdapter(
                  child: SizedBox(
                      height: MediaQuery.of(context).padding.bottom + 80),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  // ── Hero Header ──────────────────────────────────────────────────────────

  Widget _buildHeroHeader(
      double monthlyTotal, double dailyAvg, int txCount, ColorScheme cs) {
    return FadeTransition(
      opacity: _headerFade,
      child: SlideTransition(
        position: _headerSlide,
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: AppColors.primaryGradient,
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(32),
              bottomRight: Radius.circular(32),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Analytics',
                    style: GoogleFonts.outfit(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Align(
                    alignment: Alignment.center,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'TOTAL SPENT THIS MONTH',
                          style: GoogleFonts.outfit(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withAlpha(191),
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: CountingText(
                            value: monthlyTotal,
                            style: GoogleFonts.outfit(
                              fontSize: 40,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                              letterSpacing: -1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withAlpha(46),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: Colors.white.withAlpha(64)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.trending_up_rounded,
                                  color: Colors.white, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                'Avg: ${CurrencyFormatter.format(dailyAvg)}/day',
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withAlpha(46),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: Colors.white.withAlpha(64)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.receipt_long_rounded,
                                  color: Colors.white, size: 14),
                              const SizedBox(width: 6),
                              Text(
                                '$txCount Transactions',
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Health Score Speedometer Ring ────────────────────────────────────────

  Widget _buildHealthScoreRing(
    bool anyBudgetExceeded,
    bool isSpendingPaceHigh,
    int overBudgetCategoryCount,
    bool spendingIsDown,
    ColorScheme cs,
  ) {
    int score = 100;
    if (anyBudgetExceeded) score -= 20;
    if (isSpendingPaceHigh) score -= 15;
    score -= (overBudgetCategoryCount * 10);
    if (spendingIsDown) score += 10;
    score = score.clamp(0, 100);

    String label = 'Excellent';
    Color labelColor = AppColors.success;
    if (score >= 90) {
      label = 'Excellent';
      labelColor = AppColors.success;
    } else if (score >= 70) {
      label = 'Good';
      labelColor = AppColors.primaryEnd;
    } else if (score >= 50) {
      label = 'Watch Out';
      labelColor = Colors.orangeAccent;
    } else {
      label = 'Overspending';
      labelColor = AppColors.error;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            decoration: BoxDecoration(
              color: cs.surface.withAlpha(179),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: cs.outline.withAlpha(38)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 3,
                      height: 16,
                      decoration: const BoxDecoration(
                        gradient: AppColors.primaryGradient,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'FINANCIAL HEALTH SCORE',
                      style: GoogleFonts.outfit(
                        color: cs.onSurface.withAlpha(102),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                AnimatedBuilder(
                  animation: _scoreRingAnim,
                  builder: (context, _) {
                    return SizedBox(
                      width: 200,
                      height: 125,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: ScoreArcPainter(
                                progress: _scoreRingAnim.value,
                                score: score.toDouble(),
                                cs: cs,
                              ),
                            ),
                          ),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${(score * _scoreRingAnim.value).toInt()}',
                                  style: GoogleFonts.outfit(
                                    fontSize: 38,
                                    fontWeight: FontWeight.w900,
                                    color: cs.onSurface,
                                    letterSpacing: -1,
                                  ),
                                ),
                                Text(
                                  label.toUpperCase(),
                                  style: GoogleFonts.outfit(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: labelColor,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                                const SizedBox(height: 6),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Combined Trend Chart with Sparkline ──────────────────────────────────

  Widget _buildTrendChart(List<MonthlySpend> trend, ColorScheme cs) {
    if (trend.every((t) => t.total == 0)) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
        child: Container(
          height: 180,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: cs.surface.withAlpha(179),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: cs.outline.withAlpha(38)),
          ),
          child: Text('No data yet',
              style: GoogleFonts.outfit(
                  color: cs.onSurface.withAlpha(102), fontSize: 13)),
        ),
      );
    }

    final maxVal = trend.map((t) => t.total).reduce((a, b) => a > b ? a : b);

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];

    // Compute rolling average line spots
    final lineSpots = <FlSpot>[];
    double runningSum = 0.0;
    for (int i = 0; i < trend.length; i++) {
      runningSum += trend[i].total;
      lineSpots.add(FlSpot(i.toDouble(), runningSum / (i + 1)));
    }

    final maxY = maxVal * 1.2;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            decoration: BoxDecoration(
              color: cs.surface.withAlpha(179),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: cs.outline.withAlpha(38)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('MONTHLY TREND',
                              style: GoogleFonts.outfit(
                                  color: cs.onSurface.withAlpha(102),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.5)),
                          const SizedBox(height: 4),
                          Text('Last 6 months spending',
                              style: GoogleFonts.outfit(
                                  color: cs.onSurface.withAlpha(140),
                                  fontSize: 12),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildTrendPercentageBadge(trend, cs),
                  ],
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 150,
                  child: Stack(
                    children: [
                      BarChart(
                        BarChartData(
                          alignment: BarChartAlignment.spaceAround,
                          maxY: maxY,
                          barTouchData: BarTouchData(
                            enabled: true,
                            touchTooltipData: BarTouchTooltipData(
                              getTooltipItem:
                                  (group, groupIndex, rod, rodIndex) {
                                final t = trend[groupIndex];
                                return BarTooltipItem(
                                  CurrencyFormatter.format(t.total),
                                  const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                );
                              },
                            ),
                          ),
                          titlesData: FlTitlesData(
                            leftTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            rightTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            topTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false)),
                            bottomTitles: AxisTitles(
                              sideTitles: SideTitles(
                                showTitles: true,
                                getTitlesWidget: (value, meta) {
                                  final idx = value.toInt();
                                  if (idx < 0 || idx >= trend.length) {
                                    return const SizedBox.shrink();
                                  }
                                  return Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      months[trend[idx].month - 1],
                                      style: GoogleFonts.outfit(
                                          color: cs.onSurface.withAlpha(115),
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          gridData: FlGridData(
                            drawVerticalLine: false,
                            getDrawingHorizontalLine: (val) => FlLine(
                              color: cs.outline.withAlpha(26),
                              strokeWidth: 0.5,
                            ),
                          ),
                          borderData: FlBorderData(show: false),
                          barGroups: trend.asMap().entries.map((entry) {
                            final i = entry.key;
                            final t = entry.value;
                            final isCurrentMonth =
                                t.month == DateTime.now().month &&
                                    t.year == DateTime.now().year;
                            return BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: t.total * _masterAnim.value,
                                  width: 24,
                                  borderRadius: BorderRadius.circular(6),
                                  gradient: LinearGradient(
                                    colors: isCurrentMonth
                                        ? [
                                            AppColors.primaryStart,
                                            AppColors.primaryEnd
                                          ]
                                        : [
                                            AppColors.primaryStart
                                                .withAlpha(89),
                                            AppColors.primaryEnd
                                                .withAlpha(89),
                                          ],
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                        ),
                      ),
                      Positioned.fill(
                        child: IgnorePointer(
                          child: LineChart(
                            LineChartData(
                              maxY: maxY,
                              minX: -0.2,
                              maxX: trend.length - 0.8,
                              titlesData: const FlTitlesData(
                                leftTitles: AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                rightTitles: AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                topTitles: AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                              ),
                              gridData: const FlGridData(show: false),
                              borderData: FlBorderData(show: false),
                              lineBarsData: [
                                LineChartBarData(
                                  spots: lineSpots
                                      .map((spot) => FlSpot(
                                          spot.x, spot.y * _masterAnim.value))
                                      .toList(),
                                  isCurved: true,
                                  color: AppColors.primaryEnd.withAlpha(217),
                                  barWidth: 2,
                                  dotData: const FlDotData(show: false),
                                  belowBarData: BarAreaData(show: false),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTrendPercentageBadge(List<MonthlySpend> trend, ColorScheme cs) {
    if (trend.length < 2) return const SizedBox.shrink();
    final cur = trend.last.total;
    final prev = trend[trend.length - 2].total;
    if (prev <= 0) return const SizedBox.shrink();
    final change = ((cur - prev) / prev) * 100;
    final isIncrease = change > 0;
    final color = isIncrease ? AppColors.error : AppColors.success;
    final icon =
        isIncrease ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded;
    final sign = isIncrease ? '+' : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(31),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(64)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 10),
          const SizedBox(width: 3),
          Text(
            '$sign${change.toStringAsFixed(0)}%',
            style: GoogleFonts.outfit(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── Category Pie & Glassmorphic Breakdown Cards ───────────────────────────

  Widget _buildPieChart(
      Map<ExpenseCategory, double> breakdown, double total, ColorScheme cs) {
    final sorted = breakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cs.surface.withAlpha(179),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: cs.outline.withAlpha(38)),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 230,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      RotationTransition(
                        turns: Tween<double>(begin: -0.25, end: 0.0)
                            .animate(_masterAnim),
                        child: SizedBox(
                          height: 230,
                          child: PieChart(
                            PieChartData(
                              pieTouchData: PieTouchData(
                                touchCallback: (_, response) {
                                  setState(() {
                                    _touchedPieIndex = response?.touchedSection
                                            ?.touchedSectionIndex ??
                                        -1;
                                  });
                                },
                              ),
                              startDegreeOffset: -90,
                              sectionsSpace: 3,
                              centerSpaceRadius: 65,
                              sections: sorted.asMap().entries.map((entry) {
                                final i = entry.key;
                                final e = entry.value;
                                final pct = total > 0 ? e.value / total : 0.0;
                                final isTouched = _touchedPieIndex == i;
                                return PieChartSectionData(
                                  value: e.value,
                                  color: e.key.color
                                      .withAlpha(isTouched ? 255 : 191),
                                  radius: isTouched ? 52 : 44,
                                  showTitle: false,
                                  badgeWidget: isTouched
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: e.key.color,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            '${(pct * 100).toStringAsFixed(0)}%',
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        )
                                      : null,
                                  badgePositionPercentageOffset: 1.6,
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('TOTAL',
                              style: GoogleFonts.outfit(
                                color: cs.onSurface.withAlpha(102),
                                fontSize: 9,
                                letterSpacing: 1.5,
                                fontWeight: FontWeight.bold,
                              )),
                          const SizedBox(height: 4),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: ShaderMask(
                                shaderCallback: (b) =>
                                    AppColors.primaryGradient.createShader(b),
                                child: Text(
                                  CurrencyFormatter.format(total),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: sorted.map((e) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              color: e.key.color, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 4),
                        Text(e.key.label,
                            style: GoogleFonts.outfit(
                                color: cs.onSurface.withAlpha(153),
                                fontSize: 11)),
                      ],
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCategoryBars(
    Map<ExpenseCategory, double> breakdown,
    double total,
    BudgetProvider budgetProvider,
    ColorScheme cs,
  ) {
    final sorted = breakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        children: sorted.asMap().entries.map((entry) {
          final idx = entry.key;
          final item = entry.value;
          final budget = budgetProvider.getBudgetAmount(item.key.name);
          final hasBudget = budget > 0;
          final pct = hasBudget ? (item.value / budget).clamp(0.0, 1.0) : 0.0;
          final isOver = hasBudget && item.value > budget;

          // Sequentially stagger category bars using interval
          final start = (0.2 + idx * 0.08).clamp(0.0, 1.0);
          final end = (start + 0.45).clamp(0.0, 1.0);
          final slide =
              Tween<Offset>(begin: const Offset(0.2, 0.0), end: Offset.zero)
                  .animate(
            CurvedAnimation(
              parent: _masterCtrl,
              curve: Interval(start, end, curve: Curves.easeOutCubic),
            ),
          );
          final fade = Tween<double>(begin: 0.0, end: 1.0).animate(
            CurvedAnimation(
              parent: _masterCtrl,
              curve: Interval(start, end, curve: Curves.ease),
            ),
          );

          return FadeTransition(
            opacity: fade,
            child: SlideTransition(
              position: slide,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: cs.surface.withAlpha(179),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: cs.outline.withAlpha(38)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 4,
                            height: 38,
                            decoration: BoxDecoration(
                              color: item.key.color,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.key.label,
                                        style: GoogleFonts.outfit(
                                          color: cs.onSurface,
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      CurrencyFormatter.format(item.value),
                                      style: GoogleFonts.outfit(
                                        color: isOver
                                            ? AppColors.accent
                                            : cs.onSurface,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                                if (hasBudget) ...[
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: Stack(
                                      children: [
                                        Container(
                                          height: 6,
                                          color: cs.onSurface.withAlpha(20),
                                        ),
                                        FractionallySizedBox(
                                          widthFactor: pct * _masterAnim.value,
                                          child: Container(
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: isOver
                                                  ? AppColors.accent
                                                  : item.key.color,
                                              boxShadow: isOver
                                                  ? [
                                                      BoxShadow(
                                                        color: AppColors.accent
                                                            .withAlpha(102),
                                                        blurRadius: 4,
                                                        spreadRadius: 1,
                                                      ),
                                                    ]
                                                  : null,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          isOver
                                              ? '${CurrencyFormatter.format(item.value - budget)} over'
                                              : '${CurrencyFormatter.format(budget - item.value)} left',
                                          style: GoogleFonts.outfit(
                                            color: isOver
                                                ? AppColors.accent
                                                : cs.onSurface
                                                    .withAlpha(115),
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Budget: ${CurrencyFormatter.format(budget)}',
                                        style: GoogleFonts.outfit(
                                          color: cs.onSurface.withAlpha(102),
                                          fontSize: 10,
                                        ),
                                        maxLines: 1,
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Recurring Payments & Subscriptions ────────────────────────────────────

  Widget _buildSubscriptions(
      List<DetectedSubscription> subscriptions, ColorScheme cs) {
    final monthlySubscriptionTotal =
        subscriptions.fold(0.0, (s, sub) => s + sub.amount);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          // Glassmorphic total banner with gradient border
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: cs.surface.withAlpha(179),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: AppColors.primaryStart.withAlpha(89),
                      width: 1.5),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'TOTAL SUBSCRIPTIONS',
                        style: GoogleFonts.outfit(
                          color: cs.onSurface.withAlpha(153),
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ShaderMask(
                          shaderCallback: (b) =>
                              AppColors.primaryGradient.createShader(b),
                          child: Text(
                            CurrencyFormatter.format(monthlySubscriptionTotal),
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ...subscriptions.take(8).map((sub) {
            // Render individual glassmorphic subscription rows
            return ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: cs.surface.withAlpha(179),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cs.outline.withAlpha(38)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: sub.category.color.withAlpha(31),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(sub.category.icon,
                            color: sub.category.color, size: 17),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sub.merchant,
                              style: GoogleFonts.outfit(
                                  color: cs.onSurface,
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${sub.monthCount} months detected',
                              style: GoogleFonts.outfit(
                                  color: cs.onSurface.withAlpha(102),
                                  fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      // Tiny Sparkline overlaying subscription values (mock last 3 months)
                      _buildTinySparkline(sub.amount, sub.category.color),
                      const SizedBox(width: 12),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${CurrencyFormatter.format(sub.amount)}/mo',
                            style: GoogleFonts.outfit(
                                color: cs.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTinySparkline(double amount, Color color) {
    final spots = [
      FlSpot(0, amount * 0.95),
      FlSpot(1, amount * 1.05),
      FlSpot(2, amount),
    ];

    return SizedBox(
      width: 48,
      height: 24,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: 2,
          minY: amount <= 0.1 ? 0.0 : amount * 0.8,
          maxY: amount <= 0.1 ? 1.0 : amount * 1.2,
          titlesData: const FlTitlesData(
            leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              color: color,
              barWidth: 1.5,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: false),
            ),
          ],
        ),
      ),
    );
  }

  // ── Cash Flow Heatmap ─────────────────────────────────────────────────────

  Widget _buildCashFlowHeatmap(ExpenseProvider provider, ColorScheme cs) {
    final now = DateTime.now();
    final expenses = provider.expenses;

    final Map<DateTime, double> dailyTotals = {};
    for (var e in expenses) {
      final date = DateTime(e.date.year, e.date.month, e.date.day);
      dailyTotals[date] = (dailyTotals[date] ?? 0.0) + e.amount;
    }

    final maxVal =
        dailyTotals.values.isEmpty ? 1.0 : dailyTotals.values.reduce(math.max);
    final maxDaily = maxVal <= 0 ? 1.0 : maxVal;

    final firstDayOfMonth = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    // DateTime.weekday: 1 = Monday, 7 = Sunday
    // Indian/Europe/US custom offset so Sunday is 0, Monday is 1... Saturday is 6
    final firstWeekdayOffset =
        firstDayOfMonth.weekday == 7 ? 0 : firstDayOfMonth.weekday;

    final totalCells = firstWeekdayOffset + daysInMonth;
    final weekdayLabels = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cs.surface.withAlpha(179),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: cs.outline.withAlpha(38)),
            ),
            child: Column(
              children: [
                // Weekday Labels Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: weekdayLabels.map((label) {
                    return SizedBox(
                      width: 32,
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: cs.onSurface.withAlpha(102),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                // Calendar Grid
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: totalCells,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                  ),
                  itemBuilder: (context, index) {
                    if (index < firstWeekdayOffset) {
                      return const SizedBox.shrink();
                    }

                    final day = index - firstWeekdayOffset + 1;
                    final date = DateTime(now.year, now.month, day);
                    final spent = dailyTotals[date] ?? 0.0;
                    final intensity =
                        spent == 0 ? 0.0 : (spent / maxDaily).clamp(0.1, 1.0);
                    final isHighSpend = intensity > 0.7;

                    final isToday = day == now.day;

                    return Container(
                      decoration: BoxDecoration(
                        color: spent == 0
                            ? Colors.transparent
                            : AppColors.primaryStart.withAlpha((255.0 * intensity).round()),
                        shape: BoxShape.circle,
                        boxShadow: isHighSpend
                            ? [
                                BoxShadow(
                                  color:
                                      AppColors.primaryStart.withAlpha(140),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                        border: Border.all(
                          color: isToday
                              ? AppColors.primaryEnd
                              : (spent == 0
                                  ? cs.outline.withAlpha(26)
                                  : Colors.transparent),
                          width: isToday ? 2.0 : 0.5,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          '$day',
                          style: GoogleFonts.outfit(
                            fontSize: 11,
                            color: spent == 0
                                ? cs.onSurface.withAlpha(128)
                                : (intensity > 0.6
                                    ? Colors.white
                                    : cs.onSurface),
                            fontWeight: (spent > 0 || isToday)
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 20),
                // Legend
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _buildLegendItem(
                        'Low', AppColors.primaryStart.withAlpha(51), cs),
                    _buildLegendItem(
                        'Medium', AppColors.primaryStart.withAlpha(140), cs),
                    _buildLegendItem(
                        'High (Glowing)', AppColors.primaryStart, cs,
                        isHigh: true),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color, ColorScheme cs,
      {bool isHigh = false}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            boxShadow: isHigh
                ? [
                    BoxShadow(
                      color: AppColors.primaryStart.withAlpha(153),
                      blurRadius: 4,
                      spreadRadius: 1,
                    )
                  ]
                : null,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 10,
            color: cs.onSurface.withAlpha(128),
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // ── Spending Personality Card ────────────────────────────────────────────

  Widget _buildSpendingPersonality(ExpenseProvider provider, ColorScheme cs) {
    final breakdown = provider.categoryBreakdown;
    final food = breakdown[ExpenseCategory.food] ?? 0.0;
    final shopping = breakdown[ExpenseCategory.shopping] ?? 0.0;
    final total = provider.monthlyTotal;

    String trait = 'The Planner';
    String desc = 'You have a balanced spending habit. Keep it up!';
    String icon = '🎯';
    Color color = AppColors.primaryStart;

    if (food > total * 0.4) {
      trait = 'The Foodie';
      desc =
          'A significant portion of your budget goes to dining out. Time to cook?';
      icon = '🍕';
      color = AppColors.food;
    } else if (shopping > total * 0.3) {
      trait = 'The Trendsetter';
      desc = 'You love shopping! Make sure those deals are worth it.';
      icon = '🛍️';
      color = AppColors.shopping;
    } else if (total < 10000 && provider.expenses.isNotEmpty) {
      trait = 'The Frugalist';
      desc =
          'Impressive savings! You really know how to keep your wallet heavy.';
      icon = '💰';
      color = AppColors.success;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: ScaleTransition(
        scale: _personalityScale,
        child: ShimmerSweepCard(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color.withAlpha(46), color.withAlpha(10)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: color.withAlpha(89), width: 1.5),
            ),
            child: Row(
              children: [
                Text(icon, style: const TextStyle(fontSize: 54)),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trait,
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        desc,
                        style: GoogleFonts.outfit(
                          fontSize: 12,
                          color: cs.onSurface.withAlpha(179),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Insight cards ────────────────────────────────────────────────────────

  Widget _buildInsightCard(InsightItem insight, ColorScheme cs) {
    final Color color;
    switch (insight.type) {
      case InsightType.warning:
        color = AppColors.accent;
        break;
      case InsightType.suggestion:
        color = AppColors.primaryStart;
        break;
      case InsightType.positive:
        color = AppColors.success;
        break;
      case InsightType.info:
        color = AppColors.primaryEnd;
        break;
    }

    final cardContent = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cs.surface.withAlpha(179),
            gradient: LinearGradient(
              colors: [color.withAlpha(18), color.withAlpha(5)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.transparent),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 4,
                height: 48,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(insight.icon,
                            style: const TextStyle(fontSize: 18)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            insight.title,
                            style: GoogleFonts.outfit(
                              color: cs.onSurface,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withAlpha(31),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            _insightTypeLabel(insight.type),
                            style: GoogleFonts.outfit(
                              color: color,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      insight.description,
                      style: GoogleFonts.outfit(
                        color: cs.onSurface.withAlpha(166),
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                    if (insight.savingsAmount > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Save ${CurrencyFormatter.format(insight.savingsAmount)}/month',
                        style: GoogleFonts.outfit(
                          color: AppColors.success,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (insight.type == InsightType.warning) {
      return PulsingBorderContainer(
        color: color,
        child: cardContent,
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outline.withAlpha(38), width: 1.5),
      ),
      child: cardContent,
    );
  }

  String _insightTypeLabel(InsightType t) {
    switch (t) {
      case InsightType.warning:
        return 'Alert';
      case InsightType.suggestion:
        return 'Tip';
      case InsightType.positive:
        return 'Great';
      case InsightType.info:
        return 'Info';
    }
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Widget _buildSectionHeader(String title, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 16,
            decoration: const BoxDecoration(
              gradient: AppColors.primaryGradient,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title.toUpperCase(),
            style: GoogleFonts.outfit(
              color: cs.onSurface.withAlpha(102),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pulsing Border container for Warning Smart Tips ─────────────────────────

class PulsingBorderContainer extends StatefulWidget {
  final Widget child;
  final Color color;
  const PulsingBorderContainer(
      {super.key, required this.child, required this.color});

  @override
  State<PulsingBorderContainer> createState() => _PulsingBorderContainerState();
}

class _PulsingBorderContainerState extends State<PulsingBorderContainer>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (context, child) {
        final double opacity = 0.15 + (_pulseCtrl.value * 0.25);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: widget.color.withAlpha((255.0 * opacity).round()), width: 1.5),
          ),
          child: widget.child,
        );
      },
    );
  }
}

// ── Speedometer Score Arc Painter ──────────────────────────────────────────

class ScoreArcPainter extends CustomPainter {
  final double progress;
  final double score;
  final ColorScheme cs;

  ScoreArcPainter(
      {required this.progress, required this.score, required this.cs});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height);
    final radius = size.width / 2 - 10;

    // Background track arc
    final bgPaint = Paint()
      ..color = cs.outline.withAlpha(20)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi,
      math.pi,
      false,
      bgPaint,
    );

    // Active health progress arc
    if (progress > 0) {
      final activePaint = Paint()
        ..shader = AppColors.primaryGradient.createShader(
          Rect.fromCircle(center: center, radius: radius),
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round;

      final sweepAngle = math.pi * (score / 100.0) * progress;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        math.pi,
        sweepAngle,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ── Orbiting Dot Particle Empty State Widget ────────────────────────────────

class OrbitParticlesPainter extends CustomPainter {
  final double angle;
  final Color color;

  OrbitParticlesPainter({required this.angle, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    const double radius = 60.0;
    for (int i = 0; i < 3; i++) {
      final double offsetAngle = angle + (i * 2 * math.pi / 3);
      final double x = center.dx + radius * math.cos(offsetAngle);
      final double y = center.dy + radius * math.sin(offsetAngle);
      canvas.drawCircle(Offset(x, y), 3.0, paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class AnimatedEmptyState extends StatefulWidget {
  final ColorScheme cs;
  const AnimatedEmptyState({super.key, required this.cs});

  @override
  State<AnimatedEmptyState> createState() => _AnimatedEmptyStateState();
}

class _AnimatedEmptyStateState extends State<AnimatedEmptyState>
    with TickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late AnimationController _orbitCtrl;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _scale = Tween<double>(begin: 0.95, end: 1.05).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );

    _orbitCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _orbitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 140,
            height: 140,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _orbitCtrl,
                    builder: (context, _) {
                      return CustomPaint(
                        painter: OrbitParticlesPainter(
                          angle: _orbitCtrl.value * 2 * math.pi,
                          color: AppColors.primaryEnd.withAlpha(128),
                        ),
                      );
                    },
                  ),
                ),
                ScaleTransition(
                  scale: _scale,
                  child: Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          AppColors.primaryStart,
                          AppColors.primaryEnd,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryStart.withAlpha(77),
                          blurRadius: 12,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(Icons.analytics_outlined,
                        color: Colors.white, size: 34),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'No data yet',
            style: GoogleFonts.outfit(
              color: widget.cs.onSurface,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add expenses to see your analytics',
            style: GoogleFonts.outfit(
              color: widget.cs.onSurface.withAlpha(102),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Shimmer Sweep Animation wrapper for cards ──────────────────────────────

class ShimmerSweepCard extends StatefulWidget {
  final Widget child;
  const ShimmerSweepCard({super.key, required this.child});

  @override
  State<ShimmerSweepCard> createState() => _ShimmerSweepCardState();
}

class _ShimmerSweepCardState extends State<ShimmerSweepCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _shimmerCtrl;

  @override
  void initState() {
    super.initState();
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
  }

  @override
  void dispose() {
    _shimmerCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shimmerCtrl,
      builder: (context, _) {
        final double val = _shimmerCtrl.value;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (bounds) {
            return LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withAlpha(0),
                Colors.white.withAlpha(31),
                Colors.white.withAlpha(89),
                Colors.white.withAlpha(31),
                Colors.white.withAlpha(0),
              ],
              stops: [
                (val - 0.45).clamp(0.0, 1.0),
                (val - 0.25).clamp(0.0, 1.0),
                val.clamp(0.0, 1.0),
                (val + 0.25).clamp(0.0, 1.0),
                (val + 0.45).clamp(0.0, 1.0),
              ],
            ).createShader(bounds);
          },
          child: widget.child,
        );
      },
    );
  }
}

// ── Premium Counting Text Widget ────────────────────────────────────────────

class CountingText extends StatefulWidget {
  final double value;
  final TextStyle style;
  final String prefix;

  const CountingText({
    super.key,
    required this.value,
    required this.style,
    this.prefix = '',
  });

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
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _anim = Tween<double>(begin: 0.0, end: widget.value).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOutQuart),
    );
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(covariant CountingText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _anim = Tween<double>(begin: oldWidget.value, end: widget.value).animate(
        CurvedAnimation(parent: _ctrl, curve: Curves.easeOutQuart),
      );
      _ctrl.forward(from: 0.0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        return Text(
          '${widget.prefix}${CurrencyFormatter.format(_anim.value)}',
          style: widget.style,
        );
      },
    );
  }
}
