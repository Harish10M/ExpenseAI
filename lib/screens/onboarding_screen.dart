import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/budget_provider.dart';
import '../providers/expense_provider.dart';
import '../services/money_plan.dart';
import '../utils/formatters.dart';
import '../widgets/budget_status_card.dart';
import '../widgets/money_form.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onComplete})
    : editing = false;
  const OnboardingScreen.editBudget({super.key})
    : editing = true,
      onComplete = null;
  final VoidCallback? onComplete;
  final bool editing;
  static const _completionKey = 'onboarding_done';
  static Future<bool> shouldShow() async =>
      !((await SharedPreferences.getInstance()).getBool(_completionKey) ??
          false);
  @override
  State<OnboardingScreen> createState() => _SetupState();
}

enum _Step { cycle, amount, savings, tracking }

class _SetupState extends State<OnboardingScreen> with WidgetsBindingObserver {
  final amount = TextEditingController();
  final target = TextEditingController();
  _Step step = _Step.cycle;
  int payday = 1;
  bool busy = false, opening = false, skipped = false;
  String? error;
  int? value(TextEditingController c) => paise(c.text.replaceAll(',', ''));
  int get budget => value(amount) ?? 0;
  int get savings => value(target) ?? 0;
  String input(int n) =>
      n == 0 ? '' : (n / 100).toStringAsFixed(n % 100 == 0 ? 0 : 2);
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.editing) {
      final plan = context.read<ExpenseProvider>().plan;
      payday = plan?.payday ?? 1;
      final monthly = (context.read<BudgetProvider>().totalMonthlyBudget * 100)
          .round();
      amount.text = input(
        payday == 1 && monthly > 0 ? monthly : plan?.limit ?? 0,
      );
      target.text = input(plan?.reserve ?? 0);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    amount.dispose();
    target.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && opening) {
      opening = false;
      unawaited(
        context.read<ExpenseProvider>().recheckNotificationPermission(),
      );
    }
  }

  void go(_Step next) {
    FocusScope.of(context).unfocus();
    setState(() {
      step = next;
      error = null;
    });
  }

  void back() {
    if (busy) return;
    if (step == _Step.cycle) {
      Navigator.maybePop(context);
      return;
    }
    go(skipped ? _Step.cycle : _Step.values[step.index - 1]);
    skipped = false;
  }

  Future<void> pickDay() async {
    final day = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            children: [
              Text(
                'Which day do you get paid?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              const Text('For shorter months, we’ll use the last day.'),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (int d = 1; d <= 31; d++)
                    SizedBox.square(
                      dimension: 48,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: d == payday
                              ? Theme.of(context).colorScheme.primaryContainer
                              : null,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () => Navigator.pop(context, d),
                        child: Text('$d'),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (day != null && mounted) {
      setState(() => payday = day);
      if (day == 1)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payday on the 1st follows the calendar month.'),
          ),
        );
    }
  }

  Future<void> next() async {
    if (busy) return;
    switch (step) {
      case _Step.cycle:
        go(_Step.amount);
        return;
      case _Step.amount:
        if (budget <= 0) {
          setState(
            () => error =
                'Enter a budget greater than zero, with up to two decimal places.',
          );
          return;
        }
        go(_Step.savings);
        return;
      case _Step.savings:
        if ((target.text.trim().isNotEmpty && value(target) == null) ||
            savings > budget) {
          setState(
            () => error =
                'Enter a target up to ${money(budget)} or leave it empty.',
          );
          return;
        }
        if (widget.editing) {
          await finish();
        } else {
          go(_Step.tracking);
        }
        return;
      case _Step.tracking:
        final expenses = context.read<ExpenseProvider>();
        if (expenses.hasNotificationPermission) {
          await finish();
          return;
        }
        setState(() {
          busy = true;
          error = null;
          opening = true;
        });
        try {
          await expenses.requestNotificationPermission();
        } catch (_) {
          opening = false;
          if (mounted)
            setState(
              () => error =
                  'Could not open Android settings. You can continue manually.',
            );
        } finally {
          if (mounted) setState(() => busy = false);
        }
    }
  }

  Future<void> finish() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    final data = context.read<ExpenseProvider>();
    final budgets = context.read<BudgetProvider>();
    try {
      if (!skipped) {
        final plan = data.plan;
        if (plan == null) {
          if (!data.isLoading) unawaited(data.loadData());
          setState(() {
            step = _Step.savings;
            error = 'Could not load your budget settings. Please retry.';
          });
          return;
        }
        final session = data.transactionImportSession;
        final assigned = plan.assignedFor(DateTime.now());
        final reset =
            assigned > 0 && (plan.payday != payday || assigned > savings);
        if (reset &&
            !await agree(
              context,
              'Reset this cycle’s goal plan?',
              'The new budget clears the amounts assigned to goals. Recorded contributions stay unchanged.',
              'Reset plan',
            ))
          return;
        if (!mounted || session != data.transactionImportSession) return;
        if (payday == 1 && !await budgets.setOverallBudget(budget / 100)) {
          if (mounted)
            setState(() {
              step = _Step.amount;
              error =
                  'Could not save your budget. Check your connection and try again.';
            });
          return;
        }
        if (!mounted || session != data.transactionImportSession) return;
        try {
          await data.changePlan((p) {
            if (reset || p.payday != payday) p.resetAssignments();
            p.payday = payday;
            p.limit = budget;
            p.reserve = savings;
          });
        } catch (_) {
          if (mounted)
            setState(() {
              step = _Step.savings;
              error = payday == 1
                  ? 'Monthly amount saved. Try again to save the reset date and target.'
                  : 'Could not save your budget. Please retry.';
            });
          return;
        }
        if (!mounted || session != data.transactionImportSession) return;
      }
      if (widget.editing) {
        Navigator.pop(context);
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      if (!await prefs.setBool(OnboardingScreen._completionKey, true))
        throw StateError('Setup incomplete');
      if (mounted) widget.onComplete!();
    } catch (_) {
      if (mounted) setState(() => error = 'Could not finish setup. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), cs = t.colorScheme;
    final data = context.watch<ExpenseProvider>();
    final tracking = step == _Step.tracking && data.hasNotificationPermission;
    final now = DateTime.now();
    final draft = MoneyPlan()
      ..payday = payday
      ..limit = budget
      ..reserve = savings;
    draft.bills.addAll(data.plan?.bills ?? const <Bill>[]);
    final p = draft.period(now, data.expenses, budget);
    final fmt = DateFormat('d MMM');
    final dates = '${fmt.format(p.start)} – ${fmt.format(p.lastDay)}';
    final count = widget.editing ? 3 : 4;
    final title = switch (step) {
      _Step.cycle => 'When should your budget reset?',
      _Step.amount => 'What’s your total budget?',
      _Step.savings => 'Want to save some of it?',
      _Step.tracking =>
        tracking ? 'Automatic tracking is on' : 'Track spending automatically?',
    };
    final hint = switch (step) {
      _Step.cycle =>
        'Choose the first day of your budget. You can change it anytime.',
      _Step.amount =>
        'Enter the total for $dates, including anything you want to save.',
      _Step.savings =>
        'Enter what you want left by ${fmt.format(p.lastDay)}, or leave it blank.',
      _Step.tracking =>
        tracking
            ? 'Kharchu can now record supported bank and UPI payments.'
            : 'Notification access lets Kharchu log supported bank and UPI payments. Saved details sync to your account. You can also enter payments yourself.',
    };
    final button = switch (step) {
      _Step.tracking => tracking ? 'Finish setup' : 'Open Android settings',
      _Step.savings when widget.editing => 'Save budget',
      _ => 'Next',
    };
    final field = step == _Step.amount ? amount : target;
    final artwork =
        MediaQuery.sizeOf(context).height >= 680 &&
        MediaQuery.viewInsetsOf(context).bottom == 0 &&
        MediaQuery.textScalerOf(context).scale(16) < 21;
    final remaining = budget - p.spent;
    final suffix = switch (payday) {
      1 || 21 || 31 => 'st',
      2 || 22 => 'nd',
      3 || 23 => 'rd',
      _ => 'th',
    };
    final canEstimate =
        !data.isLoading && data.captureError == null && data.loadError == null;
    Widget option(
      bool active,
      IconData icon,
      String label,
      String detail,
      VoidCallback tap,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        selected: active,
        child: Material(
          color: active ? cs.primary.withValues(alpha: .1) : cs.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: active ? cs.primary : cs.outlineVariant),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            leading: Icon(
              icon,
              color: active ? cs.primary : cs.onSurfaceVariant,
            ),
            title: Text(label),
            subtitle: Text(detail),
            trailing: Icon(
              active ? Icons.check_circle : Icons.circle_outlined,
              color: active ? cs.primary : cs.outline,
            ),
            onTap: tap,
          ),
        ),
      ),
    );
    return PopScope(
      canPop: step == _Step.cycle && !busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && step != _Step.cycle) back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 20, 0),
                    child: Row(
                      children: [
                        if (widget.editing || step != _Step.cycle)
                          IconButton(
                            tooltip: 'Back',
                            onPressed: busy ? null : back,
                            icon: const BackButtonIcon(),
                          )
                        else
                          const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            [
                              'Budget cycle',
                              'Budget amount',
                              'Savings target',
                              'Payment tracking',
                            ][step.index],
                            style: t.textTheme.titleSmall,
                          ),
                        ),
                        Text(
                          '${step.index + 1} of $count',
                          style: t.textTheme.labelLarge?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
                    child: LinearProgressIndicator(
                      value: (step.index + 1) / count,
                      borderRadius: BorderRadius.circular(6),
                      semanticsLabel: 'Setup progress',
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(step),
                      padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
                      children: [
                        // Keep the field at the same list index when the keyboard
                        // hides the illustration, so Flutter retains its focus.
                        Visibility(
                          visible: artwork && step != _Step.savings,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Image.asset(
                                step == _Step.tracking
                                    ? 'assets/auth/setup-tracking.png'
                                    : 'assets/auth/setup-budget.png',
                                height: step == _Step.cycle ? 78 : 96,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ),
                        ),
                        Semantics(
                          header: true,
                          liveRegion: true,
                          child: Text(
                            title,
                            style: t.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              height: 1.12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          hint,
                          style: t.textTheme.bodyLarge?.copyWith(
                            color: cs.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (step == _Step.cycle) ...[
                          option(
                            payday == 1,
                            Icons.calendar_month_outlined,
                            'Calendar month',
                            'Starts on the 1st',
                            () => setState(() => payday = 1),
                          ),
                          option(
                            payday != 1,
                            Icons.account_balance_wallet_outlined,
                            'On payday',
                            payday == 1
                                ? 'Choose a day of the month'
                                : 'Starts on the $payday$suffix',
                            pickDay,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'This budget covers $dates.',
                            style: t.textTheme.bodyMedium,
                          ),
                        ] else if (step != _Step.tracking) ...[
                          TextField(
                            controller: field,
                            enabled: !busy,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textInputAction: step == _Step.amount
                                ? TextInputAction.next
                                : TextInputAction.done,
                            onSubmitted: (_) {
                              if (step == _Step.amount)
                                next();
                              else
                                FocusScope.of(context).unfocus();
                            },
                            onChanged: (_) => setState(() => error = null),
                            style: t.textTheme.headlineMedium,
                            decoration: InputDecoration(
                              labelText: step == _Step.amount
                                  ? 'Total budget'
                                  : 'Savings target (optional)',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              prefixText: '${CurrencyFormatter.symbol} ',
                              hintText: step == _Step.amount ? '20,000' : '0',
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                          ),
                          if (step == _Step.amount &&
                              budget > 0 &&
                              canEstimate) ...[
                            const SizedBox(height: 20),
                            Text(
                              '${money(p.spent)} already spent',
                              style: t.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              remaining >= 0
                                  ? '${money(remaining)} left until ${fmt.format(p.end)}'
                                  : '${money(-remaining)} over this budget',
                              style: t.textTheme.titleLarge,
                            ),
                          ],
                          if (step == _Step.savings) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final percent in [0, 10, 20, 30])
                                  ChoiceChip(
                                    showCheckmark: false,
                                    labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    labelStyle: t.textTheme.labelLarge
                                        ?.copyWith(color: cs.onSurface),
                                    label: Text(
                                      percent == 0 ? 'None' : '$percent%',
                                    ),
                                    selected: (percent == 0
                                        ? target.text.isEmpty
                                        : savings ==
                                              (budget * percent / 100).round()),
                                    onSelected: busy
                                        ? null
                                        : (_) => setState(() {
                                            target.text = input(
                                              (budget * percent / 100).round(),
                                            );
                                            error = null;
                                          }),
                                  ),
                              ],
                            ),
                            const Divider(height: 32),
                            Text(
                              '${money(budget)} budget · ${money(p.spent)} spent',
                              style: t.textTheme.titleSmall,
                            ),
                            if (canEstimate && savings <= budget)
                              DailyAmounts(p, interactive: false)
                            else if (savings <= budget)
                              const Text(
                                'Daily amounts will appear once spending is available.',
                              ),
                            const SizedBox(height: 12),
                            Text(
                              'These amounts adjust as you spend. No money is moved.',
                              style: t.textTheme.bodySmall?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                        if (error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                error!,
                                style: TextStyle(color: cs.error),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 6, 24, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          onPressed: busy ? null : next,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 52),
                          ),
                          child: Text(
                            busy ? 'Please wait…' : button,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (!widget.editing && step == _Step.cycle)
                          TextButton(
                            onPressed: busy
                                ? null
                                : () {
                                    skipped = true;
                                    go(_Step.tracking);
                                  },
                            child: const Text('Skip budget setup'),
                          ),
                        if (step == _Step.tracking && !tracking)
                          TextButton(
                            onPressed: busy ? null : finish,
                            child: const Text('Enter payments manually'),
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
}
