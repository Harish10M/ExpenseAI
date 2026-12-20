import 'plan_screen.dart';
import '../widgets/ledger_summary.dart';
import '../widgets/home_privacy.dart';
import '../services/money_plan.dart';
import '../utils/motion.dart';
import '../utils/transitions.dart';
import 'transactions_screen.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/expense_provider.dart';
import '../services/monthly_stats.dart';
import '../utils/formatters.dart';
import '../widgets/expense_sync_banner.dart';

/// Stats starts with recorded values only; derived advice belongs elsewhere.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});
  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  bool _cycle = false;
  Future<void> _choosePeriod(bool cycle) async {
    final selected = await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final option in [true, false])
              ListTile(
                title: Text(option ? 'Pay cycle' : 'Calendar month'),
                trailing: cycle == option ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, option),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _cycle = selected;
      final now = DateTime.now();
      _month = DateTime(now.year, now.month);
    });
  }

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Future<void> _chooseDay(MonthlyStats stats) async {
    final hidden = HomePrivacy.of(context);
    final day = await showModalBottomSheet<DateTime>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView.builder(
          itemCount: stats.dailySpending.length,
          itemBuilder: (context, index) {
            final date = DateTime(
              stats.month.year,
              stats.month.month,
              stats.month.day + index,
            );
            return ListTile(
              title: Text(DateFormat('EEE, d MMM').format(date)),
              subtitle: Text(
                hidden
                    ? '•••'
                    : CurrencyFormatter.formatPrecise(
                        stats.dailySpending[index],
                      ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(context, date),
            );
          },
        ),
      ),
    );
    if (!mounted || day == null) return;
    Navigator.push(
      context,
      sharedAxisRoute(
        HomePrivacy(
          hidden: hidden,
          child: TransactionsScreen(
            spendingRange: DateTimeRange(start: day, end: day),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    final compact =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 17;
    void recap() => Navigator.push(
      context,
      sharedAxisRoute(const PlanScreen(section: PlanSection.recap)),
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Consumer<ExpenseProvider>(
          builder: (context, provider, _) {
            final plan = provider.plan ?? MoneyPlan();
            final cycle = _cycle && plan.payday != 1;
            final current = plan.cycleStart(now);
            final offset =
                (_month.year - now.year) * 12 + _month.month - now.month;
            final start = cycle
                ? monthDay(current.year, current.month + offset, plan.payday)
                : _month;
            final end = monthDay(
              start.year,
              start.month + 1,
              cycle ? plan.payday : 1,
            );
            final last = DateTime(end.year, end.month, end.day - 1);
            final stats = MonthlyStats.inPeriod(provider.expenses, start, end);
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                Row(
                  children: [
                    if (Navigator.canPop(context)) const BackButton(),
                    const Expanded(
                      child: Text(
                        'Stats',
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (_month == currentMonth && compact)
                      IconButton(
                        tooltip: 'Weekly recap',
                        onPressed: recap,
                        icon: const Icon(Icons.auto_graph_rounded),
                      )
                    else if (_month == currentMonth)
                      TextButton.icon(
                        onPressed: recap,
                        icon: const Icon(Icons.auto_graph_rounded, size: 18),
                        label: const Text('Weekly recap'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Material(
                  color: cs.surface,
                  borderRadius: BorderRadius.circular(18),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: cycle ? 'Previous cycle' : 'Previous month',
                        onPressed: () => setState(
                          () =>
                              _month = DateTime(_month.year, _month.month - 1),
                        ),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: plan.payday == 1
                              ? null
                              : () => _choosePeriod(cycle),
                          child: Center(
                            child: Reveal(
                              key: ValueKey((start, cycle)),
                              offset: const Offset(0, 4),
                              child: Column(
                                children: [
                                  if (plan.payday != 1)
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Flexible(
                                          child: Text(
                                            cycle
                                                ? 'Pay cycle'
                                                : 'Calendar month',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: cs.primary,
                                            ),
                                          ),
                                        ),
                                        Icon(
                                          Icons.expand_more_rounded,
                                          size: 16,
                                          color: cs.primary,
                                        ),
                                      ],
                                    ),
                                  Text(
                                    cycle
                                        ? '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM y').format(last)}'
                                        : DateFormat(
                                            'MMMM yyyy',
                                          ).format(_month),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: cycle ? 'Next cycle' : 'Next month',
                        onPressed: _month.isBefore(currentMonth)
                            ? () => setState(
                                () => _month = DateTime(
                                  _month.year,
                                  _month.month + 1,
                                ),
                              )
                            : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (provider.isLoading)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (provider.isSyncing ||
                      provider.pendingSyncCount > 0 ||
                      provider.loadError != null) ...[
                    ExpenseSyncBanner(provider: provider),
                    const SizedBox(height: 16),
                  ],
                  if (stats.count == 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 56),
                      child: Column(
                        children: [
                          Icon(
                            Icons.bar_chart_rounded,
                            size: 40,
                            color: cs.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            provider.loadError == null
                                ? (cycle
                                      ? 'No records this cycle'
                                      : 'No records this month')
                                : 'Stats unavailable',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            provider.loadError == null
                                ? 'Your saved entries will appear here.'
                                : 'Resolve the loading issue above and try again.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else ...[
                    LedgerSummary(spent: stats.spent, income: stats.income),
                    const SizedBox(height: 14),
                    _Panel(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Daily spending',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            IconButton(
                              tooltip: 'View spending by day',
                              icon: const Icon(Icons.format_list_bulleted),
                              onPressed: () => _chooseDay(stats),
                            ),
                          ],
                        ),
                        _DailyBars(
                          key: ValueKey(start),
                          values: stats.dailySpending,
                          month: start,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _Panel(
                      children: [
                        const SizedBox(height: 14),
                        Text(
                          'By category',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        if (stats.categories.isEmpty)
                          Text(
                            cycle
                                ? 'No expenses recorded in this cycle.'
                                : 'No expenses recorded in this month.',
                          ),
                        for (final entry in stats.categories.entries)
                          InkWell(
                            onTap: () => Navigator.push(
                              context,
                              sharedAxisRoute(
                                HomePrivacy(
                                  hidden: HomePrivacy.of(context),
                                  child: TransactionsScreen(
                                    initialCategory: entry.key,
                                    spendingRange: DateTimeRange(
                                      start: start,
                                      end: last,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 20),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 17,
                                        backgroundColor: entry.key.color
                                            .withValues(alpha: .15),
                                        child: Icon(
                                          entry.key.icon,
                                          color: entry.key.color,
                                          size: 18,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(child: Text(entry.key.label)),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: FittedBox(
                                          alignment: Alignment.centerRight,
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            HomePrivacy.mask(
                                              context,
                                              CurrencyFormatter.formatPrecise(
                                                entry.value,
                                              ),
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right, size: 18),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ProgressTrack(
                                          value: entry.value / stats.spent,
                                          height: 7,
                                          color: entry.key.color,
                                          background: cs.onSurface.withValues(
                                            alpha: .07,
                                          ),
                                          label:
                                              '${entry.key.label} share of spending',
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        '${(100 * entry.value / stats.spent).round()}%',
                                        style: TextStyle(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(22),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _DailyBars extends StatefulWidget {
  const _DailyBars({super.key, required this.values, required this.month});
  final List<double> values;
  final DateTime month;
  @override
  State<_DailyBars> createState() => _DailyBarsState();
}

class _DailyBarsState extends State<_DailyBars> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final values = widget.values;
    final month = widget.month;
    final peak = values.reduce((a, b) => a > b ? a : b);
    final active = selected ?? values.indexOf(peak);
    DateTime date(int i) => DateTime(month.year, month.month, month.day + i);
    String detail(int i) =>
        '${DateFormat('d MMM').format(date(i))} · ${HomePrivacy.mask(context, CurrencyFormatter.formatPrecise(values[i]))}';
    void select(double x, double width) {
      final next = (x / width * values.length).floor().clamp(
        0,
        values.length - 1,
      );
      if (next != selected) setState(() => selected = next);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          selected == null
              ? (peak == 0
                    ? 'No spending recorded'
                    : 'Peak  ·  ${detail(active)}')
              : detail(active),
          style: TextStyle(color: cs.primary, fontWeight: FontWeight.w500),
          semanticsLabel: selected == null ? null : detail(active),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => select(d.localPosition.dx, box.maxWidth),
            onHorizontalDragUpdate: (d) =>
                select(d.localPosition.dx, box.maxWidth),
            child: ChartEntrance(
              builder: (context, progress) => SizedBox(
                height: 104,
                child: Stack(
                  children: [
                    for (final y in [-1.0, 0.0, 1.0])
                      Align(
                        alignment: Alignment(0, y),
                        child: Divider(
                          height: 1,
                          color: cs.onSurface.withValues(alpha: .07),
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (int i = 0; i < values.length; i++)
                          Expanded(
                            child: Semantics(
                              label: detail(i),
                              selected: active == i,
                              onTap: () => setState(() => selected = i),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 1.5,
                                ),
                                child: ChartEntrance.bar(
                                  progress: progress,
                                  index: i,
                                  child: AnimatedContainer(
                                    duration: AppMotion.duration(
                                      context,
                                      AppMotion.chart,
                                    ),
                                    curve: AppMotion.curve,
                                    height: peak == 0
                                        ? 3
                                        : (values[i] / peak * 104).clamp(
                                            3,
                                            104,
                                          ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(5),
                                      color:
                                          active == i &&
                                              (peak > 0 || selected != null)
                                          ? cs.primary
                                          : values[i] > 0
                                          ? cs.primary.withValues(alpha: .46)
                                          : cs.outlineVariant,
                                    ),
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
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final i in [
              0,
              if (MediaQuery.textScalerOf(context).scale(12) < 17 &&
                  month.day == 1) ...[
                7,
                14,
                21,
              ],
              values.length - 1,
            ])
              Text(
                DateFormat(month.day == 1 ? 'd' : 'd MMM').format(date(i)),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
          ],
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}
