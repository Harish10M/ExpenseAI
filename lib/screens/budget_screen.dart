import '../services/money_plan.dart';
import 'onboarding_screen.dart';
import '../utils/motion.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/category.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';
import '../utils/formatters.dart';
import '../utils/transitions.dart';
import '../widgets/budget_status_card.dart';
import 'categories_screen.dart';

class BudgetScreen extends StatelessWidget {
  const BudgetScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final budgets = context.watch<BudgetProvider>();
    final expenses = context.watch<ExpenseProvider>();
    final spending = expenses.categoryBreakdown;
    final period = (expenses.plan ?? MoneyPlan()).period(
      DateTime.now(),
      expenses.expenses,
      (budgets.totalMonthlyBudget * 100).round(),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Budget')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            if (budgets.isLoading)
              const Center(child: CircularProgressIndicator())
            else if (budgets.loadError != null && period.budget <= 0)
              ListTile(
                title: Text(budgets.loadError!),
                trailing: TextButton(
                  onPressed: budgets.loadBudgets,
                  child: const Text('Retry'),
                ),
              )
            else ...[
              BudgetStatusCard(
                spent: period.spent / 100,
                period: period,
                showDaily:
                    !expenses.isLoading &&
                    expenses.loadError == null &&
                    expenses.captureError == null,
                budget: period.budget / 100,
                onSetBudget: () => Navigator.push(
                  context,
                  sharedAxisRoute(const OnboardingScreen.editBudget()),
                ),
              ),
              const SizedBox(height: 22),
              Text('Category limits', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Category limits follow the calendar month.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    sharedAxisRoute(const CategoriesScreen()),
                  ),
                  icon: const Icon(Icons.pie_chart_outline_rounded, size: 18),
                  label: const Text('Spending by category'),
                ),
              ),
              for (final category in ExpenseCategory.values.where(
                (c) => c != ExpenseCategory.income,
              ))
                _CategoryLimit(
                  category: category,
                  spent: spending[category] ?? 0,
                  limit: budgets.getBudgetAmount(category.name),
                  onTap: () => _edit(
                    context,
                    budgets.getBudgetAmount(category.name),
                    category,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  void _edit(BuildContext context, double amount, [ExpenseCategory? category]) {
    final budgets = context.read<BudgetProvider>();
    showDialog<void>(
      context: context,
      builder: (_) =>
          _LimitDialog(budgets: budgets, category: category, amount: amount),
    );
  }
}

class _CategoryLimit extends StatelessWidget {
  const _CategoryLimit({
    required this.category,
    required this.spent,
    required this.limit,
    required this.onTap,
  });
  final ExpenseCategory category;
  final double spent, limit;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final configured = limit > 0;
    final over = configured && spent > limit;
    final format = CurrencyFormatter.formatPrecise;
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              children: [
                Icon(
                  category.icon,
                  size: 21,
                  color: theme.brightness == Brightness.dark
                      ? category.color
                      : cs.onSurfaceVariant,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        runSpacing: 3,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            category.label,
                            style: theme.textTheme.bodyLarge,
                          ),
                          Text(
                            configured
                                ? '${format(spent)} of ${format(limit)}'
                                : '${format(spent)} spent',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: over ? cs.error : cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      if (configured) ...[
                        const SizedBox(height: 9),
                        ProgressTrack(
                          value: (spent / limit).clamp(0.0, 1.0),
                          color: over ? cs.error : cs.primary,
                          background: cs.outlineVariant,
                          height: 5,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          over
                              ? '${format(spent - limit)} over budget'
                              : '${format(limit - spent)} remaining',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: over ? cs.error : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  configured ? Icons.edit_outlined : Icons.add_rounded,
                  size: 19,
                  color: cs.onSurfaceVariant,
                  semanticLabel: configured ? 'Edit limit' : 'Set limit',
                ),
              ],
            ),
          ),
        ),
        const Divider(indent: 35),
      ],
    );
  }
}

class _LimitDialog extends StatefulWidget {
  const _LimitDialog({
    required this.budgets,
    required this.amount,
    this.category,
  });
  final BudgetProvider budgets;
  final ExpenseCategory? category;
  final double amount;
  @override
  State<_LimitDialog> createState() => _LimitDialogState();
}

class _LimitDialogState extends State<_LimitDialog> {
  late final _amount = TextEditingController(
    text: widget.amount > 0
        ? widget.amount.toString().replaceFirst(RegExp(r'\.0$'), '')
        : '',
  );
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save({bool remove = false}) async {
    final value = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (!remove && (value == null || !value.isFinite || value <= 0)) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final category = widget.category;
    bool success = false;
    try {
      if (remove) {
        await widget.budgets.removeBudget(category!.name);
        success = true;
      } else {
        success = category == null
            ? await widget.budgets.setOverallBudget(value!)
            : await widget.budgets.setBudget(
                category: category.name,
                amount: value!,
              );
      }
    } catch (_) {
      success = false;
    }
    if (!mounted) return;
    if (success) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _busy = false;
      _error = 'Could not update the limit. Try again.';
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.category?.label ?? 'Monthly spending limit'),
    content: TextField(
      controller: _amount,
      enabled: !_busy,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: 'Monthly limit',
        prefixText: '${CurrencyFormatter.symbol} ',
        errorText: _error,
        errorMaxLines: 3,
      ),
    ),
    actions: [
      if (widget.category != null && widget.amount > 0)
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: _busy ? null : () => _save(remove: true),
          child: const Text('Remove'),
        ),
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : () => _save(),
        child: Text(_busy ? 'Saving…' : 'Save limit'),
      ),
    ],
  );
}
