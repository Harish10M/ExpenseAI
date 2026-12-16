import 'plan_screen.dart';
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
                CurrencyFormatter.formatPrecise(stats.dailySpending[index]),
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
        TransactionsScreen(
          spendingRange: DateTimeRange(start: day, end: day),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    return Scaffold(
      appBar: AppBar(title: const Text('Stats')),
      body: Consumer<ExpenseProvider>(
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
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: cycle ? 'Previous cycle' : 'Previous month',
                    onPressed: () => setState(
                      () => _month = DateTime(_month.year, _month.month - 1),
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
                          child: Text(
                            cycle
                                ? '${DateFormat('d MMM').format(start)} – ${DateFormat('d MMM y').format(last)}'
                                : DateFormat('MMMM yyyy').format(_month),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w500,
                            ),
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
              if (_month == currentMonth)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Weekly recap'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    sharedAxisRoute(
                      const PlanScreen(section: PlanSection.recap),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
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
                  const Text('Recorded spending'),
                  const SizedBox(height: 8),
                  FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      CurrencyFormatter.formatPrecise(stats.spent),
                      style: const TextStyle(
                        fontSize: 44,
                        fontWeight: FontWeight.w400,
                        letterSpacing: -1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 28,
                    runSpacing: 16,
                    children: [
                      _Figure(
                        label: 'Income',
                        value: CurrencyFormatter.formatPrecise(stats.income),
                      ),
                      _Figure(
                        label: 'Net recorded',
                        value: CurrencyFormatter.formatPrecise(stats.net),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Income minus spending. Not an account balance.',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 32),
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
                  _DailyBars(values: stats.dailySpending, month: start),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(cycle ? DateFormat('d MMM').format(start) : '1'),
                      Text(
                        cycle
                            ? DateFormat('d MMM').format(last)
                            : '${stats.dailySpending.length}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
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
                          TransactionsScreen(
                            initialCategory: entry.key,
                            spendingRange: DateTimeRange(
                              start: start,
                              end: last,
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
                                  backgroundColor: entry.key.color.withValues(
                                    alpha: .15,
                                  ),
                                  child: Icon(
                                    entry.key.icon,
                                    color: entry.key.color,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(entry.key.label)),
                                const SizedBox(width: 8),
                                Text(
                                  CurrencyFormatter.formatPrecise(entry.value),
                                ),
                                const Icon(Icons.chevron_right, size: 18),
                              ],
                            ),
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value: stats.spent > 0
                                  ? (entry.value / stats.spent).clamp(0, 1)
                                  : 0,
                              minHeight: 4,
                              borderRadius: BorderRadius.circular(4),
                              color: entry.key.color,
                              semanticsLabel:
                                  '${entry.key.label} share of spending',
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 4),
      Text(value, style: const TextStyle(fontSize: 22)),
    ],
  );
}

class _DailyBars extends StatelessWidget {
  const _DailyBars({required this.values, required this.month});
  final List<double> values;
  final DateTime month;
  @override
  Widget build(BuildContext context) {
    final peak = values.fold<double>(0, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 120,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var day = 0; day < values.length; day++)
            Expanded(
              child: Tooltip(
                triggerMode: TooltipTriggerMode.tap,
                message:
                    '${DateFormat('d MMM').format(DateTime(month.year, month.month, month.day + day))}: ${CurrencyFormatter.formatPrecise(values[day])}',
                child: Semantics(
                  label:
                      '${DateFormat('d MMM').format(DateTime(month.year, month.month, month.day + day))}: ${CurrencyFormatter.formatPrecise(values[day])}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: AnimatedContainer(
                        duration: AppMotion.duration(context, AppMotion.chart),
                        curve: AppMotion.curve,
                        height: peak > 0
                            ? (values[day] / peak * 116).clamp(2, 116)
                            : 2,
                        decoration: BoxDecoration(
                          color: values[day] > 0
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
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
