import '../widgets/home_privacy.dart';
import 'plan_screen.dart';
import '../widgets/money_form.dart';
import '../models/category.dart';
import '../widgets/app_tab_frame.dart';
import '../services/monthly_stats.dart';
import '../widgets/spending_breakdown.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/expense.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';
import '../utils/constants.dart';
import '../utils/transitions.dart';
import '../widgets/budget_status_card.dart';
import '../widgets/expense_card.dart';
import '../widgets/expense_sync_banner.dart';
import '../widgets/notification_widgets.dart';
import '../widgets/weekly_spending_card.dart';
import 'transactions_screen.dart';
import 'onboarding_screen.dart';
import '../services/money_plan.dart';
import 'edit_expense_screen.dart';
import 'stats_screen.dart';
import 'settings_screen.dart' show CaptureScreen;

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.onStats, this.onShowActivity});

  final VoidCallback? onShowActivity;
  final VoidCallback? onStats;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else if (!_started) {
      _entrance.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  // One timeline for the entire feed. Rows built later by scrolling pick up
  // its current position, so refreshes and returning to Home don't replay it.
  List<Widget> _enter(List<Widget> items) {
    var index = 0;
    return [
      for (final child in items)
        if (child is SizedBox) child else _reveal(child, index++),
    ];
  }

  Widget _reveal(Widget child, int index) {
    final start = index.clamp(0, 9) * .05;
    final progress = _entrance.drive(
      CurveTween(
        curve: Interval(start, start + .55, curve: Curves.easeOutCubic),
      ),
    );
    return AnimatedBuilder(
      key: child.key,
      animation: progress,
      child: child,
      builder: (context, content) {
        final t = progress.value;
        return Transform.translate(
          offset: Offset(0, (1 - t) * 14),
          child: Opacity(
            opacity: 1 - (index == 0 ? 0.3 : 0.75) * (1 - t),
            child: content,
          ),
        );
      },
    );
  }

  bool _showAllAttention = false;

  @override
  Widget build(BuildContext context) => AutoTransactionListener(
    child: Consumer2<ExpenseProvider, BudgetProvider>(
      builder: (context, expenses, budgets, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final now = DateTime.now();
        final plan = expenses.plan ?? MoneyPlan();
        final p = plan.period(
          now,
          expenses.expenses,
          (budgets.totalMonthlyBudget * 100).round(),
        );
        final week = Recap.forDate(expenses.expenses, now);
        final difference = week.current - week.previous;
        final month = MonthlyStats.inPeriod(expenses.expenses, p.start, p.end);
        final range = plan.payday == 1
            ? null
            : DateTimeRange(start: p.start, end: p.lastDay);
        void openStats() {
          if (widget.onStats != null) {
            widget.onStats!();
            return;
          }
          Navigator.push(context, sharedAxisRoute(const StatsScreen()));
        }

        final ordered = List<Expense>.of(expenses.expenses)
          ..sort((a, b) => b.date.compareTo(a.date));
        final recent = ordered.take(3);
        final attention = <Widget>[
          if (expenses.loadError == null &&
              (expenses.syncError != null ||
                  (expenses.pendingSyncCount > 0 && !expenses.isSyncing)))
            ExpenseSyncBanner(provider: expenses, showCapture: false),
          if (budgets.loadError != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(budgets.loadError!),
              trailing: TextButton(
                onPressed: budgets.loadBudgets,
                child: const Text('Retry'),
              ),
            ),
          if (expenses.expensesNeedingReview.isNotEmpty)
            _ReviewQueueCard(
              count: expenses.expensesNeedingReview.length,
              onTap: () => Navigator.push(
                context,
                sharedAxisRoute(
                  const TransactionsScreen(showReviewQueue: true),
                ),
              ),
            ),
        ];
        return Material(
          color: theme.scaffoldBackgroundColor,
          child: RefreshIndicator(
            onRefresh: () async {
              await Future.wait([expenses.loadData(), budgets.loadBudgets()]);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              children: _enter([
                if (expenses.loadError != null)
                  ExpenseSyncBanner(provider: expenses, showCapture: false),
                if (expenses.captureError case final message?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.info_outline, color: colors.primary),
                    title: const Text('Check automatic capture'),
                    subtitle: Text(message),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      sharedAxisRoute(const CaptureScreen()),
                    ),
                  ),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: [
                        Color.alphaBlend(
                          colors.primary.withValues(alpha: .19),
                          colors.surface,
                        ),
                        colors.surface,
                      ],
                    ),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: .17),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    type: MaterialType.transparency,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 6),
                        SpendingBreakdown(
                          stats: month,
                          range: range,
                          onStats: range == null
                              ? openStats
                              : () => Navigator.push(
                                  context,
                                  sharedAxisRoute(
                                    TransactionsScreen(spendingRange: range),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 14),
                        Divider(
                          height: 1,
                          color: colors.onSurface.withValues(alpha: .1),
                        ),
                        if (budgets.isLoading && p.budget <= 0)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Text('Checking monthly budget…'),
                          )
                        else
                          BudgetStatusCard(
                            spent: month.spent,
                            budget: p.budget / 100,
                            period: p,
                            showDaily:
                                expenses.captureError == null &&
                                expenses.loadError == null,
                            budgetAvailable:
                                budgets.loadError == null ||
                                plan.payday != 1 ||
                                budgets.totalMonthlyBudget > 0,
                            onSetBudget: () => Navigator.push(
                              context,
                              sharedAxisRoute(
                                const OnboardingScreen.editBudget(),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                if (expenses.expenses.isEmpty) const _QuickCategories(),
                WeeklySpendingCard(
                  expenses: expenses.expenses,
                  onRange: (range) => Navigator.push(
                    context,
                    sharedAxisRoute(TransactionsScreen(spendingRange: range)),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_note_outlined),
                  title: const Text('Bills & subscriptions'),
                  subtitle: const Text('Upcoming payments and reminders'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    sharedAxisRoute(const PlanScreen()),
                  ),
                ),
                if (attention.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Needs attention',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  AnimatedSize(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    alignment: Alignment.topCenter,
                    curve: Curves.easeOutCubic,
                    child: Column(
                      children: [
                        attention.first,
                        if (_showAllAttention)
                          for (final item in attention.skip(1))
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: item,
                            ),
                      ],
                    ),
                  ),
                  if (attention.length > 1)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => setState(
                          () => _showAllAttention = !_showAllAttention,
                        ),
                        child: Text(
                          HomePrivacy.mask(
                            context,
                            _showAllAttention
                                ? 'Show less'
                                : '${attention.length - 1} more ${attention.length == 2 ? 'item' : 'items'}',
                          ),
                        ),
                      ),
                    ),
                ],
                if (recent.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Recent transactions',
                            style: theme.textTheme.titleMedium,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed:
                            widget.onShowActivity ??
                            () => Navigator.push(
                              context,
                              sharedAxisRoute(const TransactionsScreen()),
                            ),
                        child: const Text('View all'),
                      ),
                    ],
                  ),
                  for (final expense in recent)
                    Padding(
                      key: ValueKey(expense.id),
                      padding: const EdgeInsets.only(bottom: 4),
                      child: ExpenseCard(
                        expense: expense,
                        showExpandedLabels: true,
                        onTap: () => Navigator.push(
                          context,
                          sharedAxisRoute(EditExpenseScreen(expense: expense)),
                        ),
                      ),
                    ),
                ],

                if (expenses.expenses.isNotEmpty && month.spent == 0)
                  const _QuickCategories(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.insights_outlined),
                  title: const Text('Weekly recap'),
                  subtitle: Text(
                    HomePrivacy.mask(
                      context,
                      expenses.loadError != null ||
                              expenses.captureError != null
                          ? 'Some spending may be missing'
                          : week.previous == 0
                          ? 'See this week’s spending'
                          : difference == 0
                          ? 'Same as last week so far'
                          : '${money(difference.abs())} ${difference > 0 ? 'more' : 'less'} than the same days last week',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    sharedAxisRoute(
                      const PlanScreen(section: PlanSection.recap),
                    ),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Automatic tracking'),
                  subtitle: Text(
                    HomePrivacy.mask(
                      context,
                      expenses.heldPayments.isEmpty
                          ? 'Check access, retries and missed payments'
                          : '${expenses.heldPayments.length} possible payments to review',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    sharedAxisRoute(const CaptureScreen()),
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    ),
  );
}

class _ReviewQueueCard extends StatelessWidget {
  const _ReviewQueueCard({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: AppColors.warning.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.warning.withValues(alpha: .22)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.fact_check_outlined,
                  color: AppColors.warning,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      HomePrivacy.mask(
                        context,
                        '$count ${count == 1 ? 'transaction needs' : 'transactions need'} review',
                      ),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Confirm the merchant or category',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                color: AppColors.warning,
                size: 19,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickCategories extends StatelessWidget {
  const _QuickCategories();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const choices = [
      (ExpenseCategory.food, 'Food'),
      (ExpenseCategory.transport, 'Transport'),
      (ExpenseCategory.shopping, 'Shopping'),
      (ExpenseCategory.bills, 'Bills'),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Quick add', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Choose a category to log an expense.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns =
                  constraints.maxWidth >=
                      5.8 * MediaQuery.textScalerOf(context).scale(13) * 4
                  ? 4
                  : 2;
              return Wrap(
                runSpacing: 8,
                children: [
                  for (final (category, label) in choices)
                    SizedBox(
                      width: constraints.maxWidth / columns,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () =>
                            showQuickExpenseEntry(context, category: category),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 25,
                                backgroundColor: category.color.withValues(
                                  alpha: .16,
                                ),
                                child: Icon(
                                  category.icon,
                                  color: theme.brightness == Brightness.dark
                                      ? category.color
                                      : Color.alphaBlend(
                                          Colors.black38,
                                          category.color,
                                        ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(label, style: theme.textTheme.labelMedium),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
