// ── filename: lib/widgets/coach_path_widget.dart ──
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../providers/coach_provider.dart';
import '../providers/expense_provider.dart';
import '../utils/constants.dart';

class CoachPathWidget extends StatefulWidget {
  const CoachPathWidget({super.key});

  @override
  State<CoachPathWidget> createState() => _CoachPathWidgetState();
}

class _CoachPathWidgetState extends State<CoachPathWidget> with TickerProviderStateMixin {
  late final AnimationController _ringController;
  late final AnimationController _staggerController;
  bool _showChart = true;

  @override
  void initState() {
    super.initState();
    _ringController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..forward();

    _staggerController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..forward();
  }

  @override
  void dispose() {
    _ringController.dispose();
    _staggerController.dispose();
    super.dispose();
  }

  // Parses month string (e.g. "June 2025" or "February 2026") into DateTime
  DateTime? _parseMonthYear(String monthStr) {
    try {
      final cleaned = monthStr
          .replaceAll(RegExp(r'\((.*?)\)'), '')
          .trim()
          .toLowerCase();
      final parts = cleaned.split(' ');
      if (parts.length < 2) return null;

      final monthName = parts[0];
      final yearVal = int.tryParse(parts[1]) ?? DateTime.now().year;

      final monthMap = {
        'january': 1, 'february': 2, 'march': 3, 'april': 4, 'may': 5, 'june': 6,
        'july': 7, 'august': 8, 'september': 9, 'october': 10, 'november': 11, 'december': 12,
        'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'jun': 6, 'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12
      };

      final monthVal = monthMap[monthName] ?? DateTime.now().month;
      return DateTime(yearVal, monthVal);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final coachProvider = context.watch<CoachProvider>();
    final expenseProvider = context.watch<ExpenseProvider>();
    final plan = coachProvider.goalPlan;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (plan == null || coachProvider.currentGoal == null) {
      return const SizedBox.shrink();
    }

    final breakdown = plan['monthly_breakdown'] as List? ?? [];
    final targetAmount = coachProvider.currentGoal!.targetAmount;
    final monthlyIncome = coachProvider.coachProfile?.monthlyIncome ?? 0.0;
    final now = DateTime.now();

    // 1. Month-by-month actual vs target calculations
    double cumulativeTarget = 0.0;
    double cumulativeActual = 0.0;
    final List<Map<String, dynamic>> processedMonths = [];

    for (final item in breakdown) {
      final monthItem = item as Map<String, dynamic>;
      final monthName = monthItem['month'] as String? ?? '';
      final targetSave = (monthItem['save'] as num?)?.toDouble() ?? 0.0;
      final parsedDate = _parseMonthYear(monthName) ?? now;
      final isProrated = monthItem['is_prorated'] as bool? ?? false;

      // Determine state: completed, current, locked
      String state = 'locked';
      if (parsedDate.year < now.year || (parsedDate.year == now.year && parsedDate.month < now.month)) {
        state = 'completed';
      } else if (parsedDate.year == now.year && parsedDate.month == now.month) {
        state = 'current';
      }

      // Calculate actual savings
      double actualSaved = 0.0;
      if (state == 'completed' || state == 'current') {
        final goalCreatedAt = coachProvider.currentGoal!.createdAt;
        final isBeforeCreationMonth = parsedDate.year < goalCreatedAt.year ||
            (parsedDate.year == goalCreatedAt.year && parsedDate.month < goalCreatedAt.month);

        if (isBeforeCreationMonth) {
          actualSaved = 0.0;
        } else {
          // Query ALL expenses in that month (without filtering by goal creation day)
          final monthlyExpenses = expenseProvider.expenses
              .where((e) => e.date.month == parsedDate.month && e.date.year == parsedDate.year && e.category.name != 'income')
              .fold(0.0, (sum, e) => sum + e.amount);

          // Use full monthly income as base, but only if the salary day has arrived in the current month
          double incomeToUse = monthlyIncome;
          if (state == 'current') {
            final salaryDay = coachProvider.coachProfile?.salaryDay ?? 31;
            if (now.day < salaryDay) {
              incomeToUse = 0.0;
            }
          }

          actualSaved = incomeToUse - monthlyExpenses;
          if (actualSaved < 0) actualSaved = 0.0; // clamp negative savings
        }

        // Add manually added savings for this month
        final manualSavedInMonth = coachProvider.manualSavings
            .where((s) => s.date.month == parsedDate.month && s.date.year == parsedDate.year)
            .fold(0.0, (sum, s) => sum + s.amount);
        
        actualSaved += manualSavedInMonth;
      }

      cumulativeTarget += targetSave;
      if (state == 'completed' || state == 'current') {
        cumulativeActual += actualSaved;
      }

      processedMonths.add({
        'month': monthName,
        'parsedDate': parsedDate,
        'state': state,
        'target': targetSave,
        'actual': actualSaved,
        'suggestedCuts': monthItem['suggested_cuts'] as List? ?? [],
        'isProrated': isProrated,
      });
    }

    final totalProgressPercent = targetAmount > 0 
        ? (cumulativeActual / targetAmount).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Bento Box Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: const Text(
                'YOUR MONTHLY ROADMAP',
                style: AppTextStyles.labelCaps,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Row(
              children: [
                IconButton(
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints(),
                  icon: Icon(
                    _showChart ? Icons.view_module_rounded : Icons.show_chart_rounded,
                    color: AppColors.primaryStart,
                    size: 20,
                  ),
                  onPressed: () {
                    setState(() {
                      _showChart = !_showChart;
                    });
                  },
                  tooltip: _showChart ? 'Show Month Cards' : 'Show Progress Chart',
                ),
                const SizedBox(width: 4),
                IconButton(
                  padding: const EdgeInsets.all(8),
                  constraints: const BoxConstraints(),
                  icon: const Icon(
                    Icons.calendar_month_rounded,
                    color: AppColors.primaryStart,
                    size: 20,
                  ),
                  onPressed: () => _showSalaryDayDialog(context, coachProvider),
                  tooltip: 'Set Salary Payout Day',
                ),
                const SizedBox(width: 4),
                ElevatedButton.icon(
                  onPressed: () => _showManualSavingsDialog(context, coachProvider),
                  icon: const Icon(Icons.add_circle_outline, size: 14),
                  label: const Text(
                    'Manual Log',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: AppColors.primaryStart,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Main Bento Container
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isDark ? AppColors.surfaceCard : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark 
                  ? AppColors.surfaceBorder.withAlpha(77) 
                  : AppColors.lightBorder.withAlpha(128),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // High Fidelity Progress Overview Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your Path to ₹${NumberFormat('#,##,###').format(targetAmount)}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: isDark ? Colors.white : AppColors.lightText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Total Saved: ₹${NumberFormat('#,##,###').format(cumulativeActual)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white70 : AppColors.lightTextMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  // Beautiful Animated Progress Ring
                  AnimatedBuilder(
                    animation: _ringController,
                    builder: (context, child) {
                      final val = _ringController.value * totalProgressPercent;
                      return SizedBox(
                        width: 54,
                        height: 54,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: val,
                              strokeWidth: 4.5,
                              backgroundColor: isDark 
                                  ? Colors.white.withAlpha(20) 
                                  : Colors.grey[200]!,
                              valueColor: const AlwaysStoppedAnimation<Color>(AppColors.success),
                              strokeCap: StrokeCap.round,
                            ),
                            Text(
                              '${(val * 100).toStringAsFixed(0)}%',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: isDark ? Colors.white : AppColors.lightText,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1, thickness: 0.5),
              const SizedBox(height: 20),

              // Swappable View: Chart or Grid Cards
              AnimatedSize(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeInOut,
                child: _showChart 
                    ? _buildSavingsChart(processedMonths, cumulativeTarget, isDark)
                    : _buildRoadmapGrid(processedMonths, isDark),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  // ── 1. high-fidelity fl_chart line visualization ────────────────────────
  Widget _buildSavingsChart(List<Map<String, dynamic>> months, double totalTarget, bool isDark) {
    if (months.isEmpty) return const SizedBox.shrink();

    // Build data points
    List<FlSpot> targetSpots = [];
    List<FlSpot> actualSpots = [];

    double tempTarget = 0.0;
    double tempActual = 0.0;

    for (int i = 0; i < months.length; i++) {
      final m = months[i];
      tempTarget += m['target'] as double;
      targetSpots.add(FlSpot(i.toDouble(), tempTarget));

      if (m['state'] != 'locked') {
        tempActual += m['actual'] as double;
        actualSpots.add(FlSpot(i.toDouble(), tempActual));
      }
    }

    return Column(
      children: [
        SizedBox(
          height: 160,
          child: LineChart(
            LineChartData(
              gridData: const FlGridData(show: false),
              titlesData: FlTitlesData(
                show: true,
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    getTitlesWidget: (val, meta) {
                      int idx = val.toInt();
                      if (idx < 0 || idx >= months.length) return const SizedBox.shrink();
                      final fullMonth = months[idx]['month'] as String;
                      final shortMonth = fullMonth.split(' ')[0].substring(0, 3);
                      return Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Text(
                          shortMonth,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white60 : Colors.grey[600],
                          ),
                        ),
                      );
                    },
                    reservedSize: 22,
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                // Target Curve
                LineChartBarData(
                  spots: targetSpots,
                  isCurved: true,
                  barWidth: 2,
                  color: isDark ? Colors.white24 : Colors.grey[300],
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(show: false),
                ),
                // Actual Progress Curve
                LineChartBarData(
                  spots: actualSpots,
                  isCurved: true,
                  barWidth: 3.5,
                  gradient: LinearGradient(
                    colors: [AppColors.primaryStart, AppColors.primaryEnd],
                  ),
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                      radius: 3.5,
                      color: AppColors.success,
                      strokeWidth: 1,
                      strokeColor: Colors.white,
                    ),
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      colors: [
                        AppColors.primaryStart.withAlpha(51),
                        AppColors.primaryEnd.withAlpha(0),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ],
              lineTouchData: LineTouchData(
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (spot) => isDark ? AppColors.surfaceHigh : Colors.white,
                  getTooltipItems: (touchedSpots) {
                    return touchedSpots.map((barSpot) {
                      final monthName = months[barSpot.x.toInt()]['month'] as String;
                      final isActual = barSpot.barIndex == 1;
                      return LineTooltipItem(
                        '$monthName\n${isActual ? 'Actual Saved' : 'Target'}: ₹${NumberFormat('#,##,###').format(barSpot.y)}',
                        TextStyle(
                          color: isDark ? Colors.white : AppColors.lightText,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      );
                    }).toList();
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Chart Legend
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.grey[300],
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Target Savings',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white60 : Colors.grey[600],
              ),
            ),
            const SizedBox(width: 20),
            Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(
                color: AppColors.primaryStart,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'Actual Saved',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white60 : Colors.grey[600],
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── 2. Grid Cards Layout (Matching HTML Mockup) ──────────────────────────
  Widget _buildRoadmapGrid(List<Map<String, dynamic>> months, bool isDark) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: months.length,
      itemBuilder: (context, index) {
        final m = months[index];
        final state = m['state'] as String;
        final target = m['target'] as double;
        final actual = m['actual'] as double;
        final monthName = m['month'] as String;

        // Custom styling based on state
        Color cardBg = isDark ? AppColors.surfaceCard : Colors.white;
        Border? cardBorder;
        Widget? statusIndicator;
        double opacity = 1.0;
        double progressVal = 0.0;

        if (state == 'completed') {
          opacity = 0.70;
          progressVal = 1.0;
          cardBg = isDark ? AppColors.surfaceHigh.withAlpha(102) : Colors.grey[50]!;
          cardBorder = Border.all(
            color: isDark ? Colors.white.withAlpha(13) : Colors.grey[200]!,
            width: 0.8,
          );
          statusIndicator = const Icon(
            Icons.check_circle_rounded,
            color: AppColors.success,
            size: 20,
          );
        } else if (state == 'current') {
          progressVal = target > 0 ? (actual / target).clamp(0.0, 1.0) : 0.0;
          cardBg = isDark ? AppColors.surfaceHigh : Colors.white;
          cardBorder = Border.all(
            color: AppColors.primaryStart,
            width: 1.2,
          );
          statusIndicator = Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.primaryStart.withAlpha(31),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              actual >= target ? 'ON TRACK' : 'IN PROGRESS',
              style: const TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w900,
                color: AppColors.primaryStart,
                letterSpacing: 0.5,
              ),
            ),
          );
        } else {
          // Locked
          progressVal = 0.0;
          cardBg = isDark ? Colors.transparent : Colors.transparent;
          cardBorder = Border.all(
            color: isDark ? AppColors.surfaceBorder.withAlpha(51) : AppColors.lightBorder.withAlpha(102),
            style: BorderStyle.solid,
            width: 0.8,
          );
          statusIndicator = Icon(
            Icons.lock_outline_rounded,
            color: isDark ? Colors.white24 : Colors.grey[400],
            size: 18,
          );
        }

        // Staggered Sequential Entrance
        final animatedOpacity = Tween<double>(begin: 0.0, end: opacity).animate(
          CurvedAnimation(
            parent: _staggerController,
            curve: Interval(
              (index / months.length) * 0.5,
              ((index + 1) / months.length) * 0.5 + 0.5,
              curve: Curves.easeOut,
            ),
          ),
        );

        return AnimatedBuilder(
          animation: _staggerController,
          builder: (context, child) {
            return Opacity(
              opacity: animatedOpacity.value,
              child: GestureDetector(
                onTap: () => _showMonthDetails(context, m),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: cardBorder,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            monthName,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: isDark 
                                  ? (state == 'locked' ? Colors.white30 : Colors.white)
                                  : (state == 'locked' ? Colors.grey[400] : AppColors.lightText),
                            ),
                          ),
                          statusIndicator ?? const SizedBox.shrink(),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            state == 'locked'
                                ? 'Target: ₹${NumberFormat('#,##,###').format(target)}'
                                : '₹${NumberFormat('#,##,###').format(actual)} / ₹${NumberFormat('#,##,###').format(target)}',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: isDark 
                                  ? (state == 'locked' ? Colors.white24 : Colors.white)
                                  : (state == 'locked' ? Colors.grey[400] : AppColors.lightText),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Progress Bar
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          height: 6,
                          width: double.infinity,
                          child: LinearProgressIndicator(
                            value: progressVal,
                            backgroundColor: isDark 
                                ? Colors.white.withAlpha(13) 
                                : Colors.grey[100]!,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              state == 'completed'
                                  ? AppColors.success.withAlpha(204)
                                  : AppColors.primaryStart,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Shows bottom sheet with suggested cuts & AI Advice for a clicked month
  void _showMonthDetails(BuildContext context, Map<String, dynamic> monthData) {
    final cuts = monthData['suggestedCuts'] as List? ?? [];
    final state = monthData['state'] as String;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceCard.withAlpha(242) : Colors.white.withAlpha(242),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              border: Border.all(
                color: isDark ? AppColors.surfaceBorder.withAlpha(77) : AppColors.lightBorder.withAlpha(128),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white24 : Colors.grey[300],
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  '${monthData['month']} plan details'.toUpperCase(),
                  style: AppTextStyles.labelCaps.copyWith(color: AppColors.primaryStart),
                ),
                const SizedBox(height: 8),
                Text(
                  state == 'locked' 
                      ? 'Future Target: ₹${NumberFormat('#,##,###').format(monthData['target'])}'
                      : 'Month Savings: ₹${NumberFormat('#,##,###').format(monthData['actual'])} saved',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: isDark ? Colors.white : AppColors.lightText,
                  ),
                ),
                const SizedBox(height: 20),
                const Divider(height: 1, thickness: 0.5),
                const SizedBox(height: 20),
                Text(
                  'AI SUGGESTED BUDGET SAVINGS',
                  style: AppTextStyles.labelCaps.copyWith(fontSize: 10),
                ),
                const SizedBox(height: 12),
                if (cuts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12.0),
                    child: Text(
                      'No specific budget cuts recommended for this month. Stay steady with your savings!',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: isDark ? Colors.white70 : AppColors.lightTextMuted,
                        height: 1.4,
                      ),
                    ),
                  )
                else
                  ...cuts.map((cut) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 4, right: 10),
                            child: CircleAvatar(
                              radius: 3,
                              backgroundColor: AppColors.primaryStart,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              cut as String,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isDark ? Colors.white70 : AppColors.lightTextMuted,
                                  height: 1.4,
                                ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      },
    );
  }

  // custom glassmorphic bottom sheet for setting salary day
  void _showSalaryDayDialog(BuildContext context, CoachProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    int currentDay = provider.coachProfile?.salaryDay ?? 31;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceCard.withAlpha(235) : Colors.white.withAlpha(235),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                    border: Border.all(
                      color: isDark ? AppColors.surfaceBorder.withAlpha(51) : AppColors.lightBorder.withAlpha(102),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white30 : Colors.grey[300],
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'SALARY PAYOUT TIMING',
                        style: AppTextStyles.labelCaps.copyWith(
                          color: AppColors.primaryStart,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Choose when your monthly salary is credited. The coach uses this to automatically calculate when your savings roadmap should update.',
                        style: AppTextStyles.bodyStandard.copyWith(
                          color: isDark ? AppColors.textSecondary : AppColors.lightTextMuted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Salary Day of Month:',
                            style: AppTextStyles.dataPoint.copyWith(
                              color: isDark ? Colors.white : AppColors.lightText,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: isDark ? Colors.white.withAlpha(13) : Colors.black.withAlpha(8),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark ? Colors.white12 : Colors.black12,
                              ),
                            ),
                            child: DropdownButton<int>(
                              value: currentDay,
                              dropdownColor: isDark ? AppColors.surfaceCard : Colors.white,
                              underline: const SizedBox(),
                              icon: const Icon(Icons.arrow_drop_down, color: AppColors.primaryStart),
                              items: List.generate(31, (index) {
                                final day = index + 1;
                                final label = day == 31 ? 'End of Month (31st)' : 'Day $day';
                                return DropdownMenuItem<int>(
                                  value: day,
                                  child: Text(
                                    label,
                                    style: TextStyle(
                                      color: isDark ? Colors.white : AppColors.lightText,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                );
                              }),
                              onChanged: (val) {
                                if (val != null) {
                                  setModalState(() {
                                    currentDay = val;
                                  });
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 32),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                side: BorderSide(
                                  color: isDark ? Colors.white24 : Colors.black12,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Text(
                                'Cancel',
                                style: TextStyle(
                                  color: isDark ? Colors.white70 : Colors.black87,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () async {
                                Navigator.pop(context);
                                await provider.updateSalaryDay(currentDay);
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryStart,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: const Text(
                                'Save & Recalculate',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // custom glassmorphic bottom sheet for manually logging savings
  void _showManualSavingsDialog(BuildContext context, CoachProvider provider) {
    final amountController = TextEditingController();
    final noteController = TextEditingController();
    DateTime selectedDate = DateTime.now();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceCard.withAlpha(235) : Colors.white.withAlpha(235),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
                    border: Border.all(
                      color: isDark ? AppColors.surfaceBorder.withAlpha(51) : AppColors.lightBorder.withAlpha(102),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4.5,
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white30 : Colors.grey[300],
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'MANUALLY LOG SAVINGS',
                        style: AppTextStyles.labelCaps,
                      ),
                      const SizedBox(height: 16),

                      // Amount Input
                      TextField(
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : AppColors.lightText,
                        ),
                        decoration: InputDecoration(
                          prefixText: '₹ ',
                          labelText: 'Savings Amount',
                          labelStyle: const TextStyle(fontSize: 14),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: isDark ? Colors.white24 : Colors.grey[300]!,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: AppColors.primaryStart, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Notes Input
                      TextField(
                        controller: noteController,
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white : AppColors.lightText,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Notes (e.g. Saved from bonus)',
                          labelStyle: const TextStyle(fontSize: 13),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: isDark ? Colors.white24 : Colors.grey[300]!,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(color: AppColors.primaryStart, width: 1.5),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Date Picker Trigger
                      GestureDetector(
                        onTap: () async {
                          final pickerRes = await showDatePicker(
                            context: context,
                            initialDate: selectedDate,
                            firstDate: DateTime(DateTime.now().year - 1),
                            lastDate: DateTime.now(),
                          );
                          if (pickerRes != null) {
                            setModalState(() {
                              selectedDate = pickerRes;
                            });
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark ? Colors.white24 : Colors.grey[300]!,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Savings Date: ${DateFormat('dd MMMM yyyy').format(selectedDate)}',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  color: isDark ? Colors.white70 : AppColors.lightText,
                                ),
                              ),
                              const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.primaryStart),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Submit Button
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: ElevatedButton(
                          onPressed: () async {
                            final amount = double.tryParse(amountController.text) ?? 0.0;
                            if (amount <= 0) return;

                            await provider.addManualSaving(
                              amount: amount,
                              note: noteController.text.isNotEmpty ? noteController.text : null,
                              date: selectedDate,
                            );

                            Navigator.pop(context);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryStart,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                            ),
                            elevation: 0,
                          ),
                          child: const Text(
                            'Confirm & Save Progress',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
