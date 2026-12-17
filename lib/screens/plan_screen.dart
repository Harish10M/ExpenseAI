import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../providers/expense_provider.dart';
import '../providers/budget_provider.dart';
import '../services/ai_service.dart';
import '../services/money_plan.dart';
import '../services/push_notification_service.dart';
import '../services/subscription_service.dart';
import '../models/category.dart';
import '../widgets/money_form.dart';
import '../utils/transitions.dart';
import 'transactions_screen.dart';
import 'edit_expense_screen.dart';

enum PlanSection { bills, recap, rules }

class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key, this.section = PlanSection.bills});
  final PlanSection section;
  @override
  State<PlanScreen> createState() => _PlanState();
}

class _PlanState extends State<PlanScreen> {
  bool busy = false;
  bool showSkipped = false;
  String? insight;
  Future<void> change(void Function(MoneyPlan) edit) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await context.read<ExpenseProvider>().changePlan(edit);
      if (mounted && PushNotificationService.billScheduleFailed)
        message('Plan saved. Check notification access for reminders.');
    } catch (_) {
      if (mounted) message('Could not save the plan. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> editBill(
    MoneyPlan plan, {
    Bill? old,
    DetectedSubscription? suggestion,
  }) async {
    final v = await moneyForm(
      context,
      'Monthly bill',
      ['Merchant', 'Amount', 'Due day (1–31)'],
      [
        old?.name ?? suggestion?.merchant ?? '',
        old != null
            ? (old.paise / 100).toStringAsFixed(2)
            : suggestion?.amount.toStringAsFixed(2) ?? '',
        old?.day.toString() ?? '',
      ],
      (v) {
        final day = int.tryParse(v[2]) ?? 0;
        if (v[0].isEmpty || day < 1 || day > 31 || (paise(v[1]) ?? 0) <= 0)
          return 'Check the name, amount and day.';
        if (plan.bills.any(
          (b) =>
              b != old &&
              b.name.toLowerCase() == v[0].toLowerCase() &&
              b.day == day,
        ))
          return 'This bill already exists.';
        return null;
      },
      name: true,
      help:
          'A single matching payment within five days of the due date clears the reserve for this cycle.',
    );
    if (v == null || !mounted) return;
    final choice = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remind me on the due date?'),
        content: const Text('Show a private notification around 9 AM.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Save without reminder'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remind me'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    var remind = choice;
    if (remind) {
      try {
        remind = await PushNotificationService.requestReminders();
      } catch (_) {
        remind = false;
      }
      if (!mounted) return;
      if (!remind)
        message('Notifications unavailable. Saving without a reminder.');
    }
    await change((p) {
      final bill = Bill(
        v[0],
        paise(v[1])!,
        int.parse(v[2]),
        startsOn: old == null || old.day != int.parse(v[2])
            ? dayOnly(DateTime.now())
            : old.startsOn,
        remind: remind,
        skipped: old?.skipped ?? const {},
      );
      if (old == null) {
        p.bills.add(bill);
      } else {
        p.bills[plan.bills.indexOf(old)] = bill;
      }
    });
  }

  Future<void> explain(Recap recap) async {
    if (!await agree(
          context,
          'Explain this week?',
          'Send the two weekly spending totals to the configured AI service. Merchant names and individual payments stay out of this request.',
          'Explain',
        ) ||
        !mounted)
      return;
    setState(() {
      busy = true;
      insight = null;
    });
    try {
      final result = await AIService.generateText(
        'In two brief sentences explain recorded spending this week INR ${recap.current / 100} versus the same weekdays last week INR ${recap.previous / 100}. Suggest one check. Do not infer causes or income.',
      );
      if (mounted)
        setState(
          () => insight =
              result ??
              'AI is unavailable. Your local comparison is still available.',
        );
    } catch (_) {
      if (mounted)
        setState(
          () => insight =
              'AI is unavailable. Your comparison is still available.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = context.watch<ExpenseProvider>();
    final budgets = context.watch<BudgetProvider>();
    final plan = data.plan;
    final section = widget.section;
    final title = switch (section) {
      PlanSection.bills => 'Bills & subscriptions',
      PlanSection.recap => 'Weekly recap',
      PlanSection.rules => 'Merchant rules',
    };
    if (plan == null)
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: data.isLoading
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Couldn’t open your saved settings. Unlock your phone and try again. Your data hasn’t been cleared.',
                        textAlign: TextAlign.center,
                      ),
                      TextButton(
                        onPressed: data.loadData,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
        ),
      );
    final now = DateTime.now();
    final period = plan.period(
      now,
      data.expenses,
      (budgets.totalMonthlyBudget * 100).round(),
    );
    // Keep new bills accessible even if their first due date is next cycle.
    final following = section == PlanSection.bills && plan.bills.isNotEmpty
        ? plan.period(period.end, data.expenses, 0)
        : null;
    final nextBills = following?.bills ?? const <BillEntry>[];
    final current = period.bills.where((r) => !r.skipped).toList();
    final shown = current.map((r) => r.bill).toSet();
    final later = nextBills
        .where((r) => !r.skipped && shown.add(r.bill))
        .toList();
    final skipped = [
      ...period.bills,
      ...nextBills,
    ].where((r) => r.skipped).toList();
    final recap = Recap.forDate(data.expenses, now);
    final changes = recap.changes.entries.where((e) => e.value != 0).toList()
      ..sort((a, b) => b.value.abs().compareTo(a.value.abs()));
    final suggestions = SubscriptionService.detect(data.expenses).where(
      (s) =>
          !plan.dismissed.contains(merchantKey(s.merchant)) &&
          !plan.bills.any(
            (b) => merchantKey(b.name) == merchantKey(s.merchant),
          ),
    );
    final format = DateFormat('d MMM');
    final theme = Theme.of(context);
    final incomplete =
        data.captureError != null ||
        data.loadError != null ||
        data.isLoading ||
        budgets.isLoading ||
        budgets.loadError != null;
    Widget heading(String label) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8),
      child: Text(label, style: theme.textTheme.titleLarge),
    );
    void activity(DateTime start, DateTime end, [ExpenseCategory? cat]) =>
        Navigator.push(
          context,
          sharedAxisRoute(
            TransactionsScreen(
              spendingRange: DateTimeRange(start: start, end: end),
              initialCategory: cat,
            ),
          ),
        );
    final last = DateTime(
      period.end.year,
      period.end.month,
      period.end.day - 1,
    );
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: AbsorbPointer(
        absorbing: busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
          children: [
            if (busy) const LinearProgressIndicator(),
            if (plan.legacyUnavailable)
              const Text(
                'Older settings couldn’t be read. New changes will be saved separately and the original data kept.',
              ),
            if (section == PlanSection.bills) ...[
              Text(
                '${format.format(period.start)} – ${format.format(last)} · ${period.days} days left',
              ),
              if (plan.bills.isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: const Text('Subscription calendar'),
                  onPressed: () {
                    final next = following!;
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => _BillCalendar(
                        [...period.bills, ...next.bills],
                        dayOnly(now),
                        next.lastDay,
                      ),
                    );
                  },
                ),
              heading('Bills this cycle'),
              if (period.pending > 0)
                Text('${money(period.pending)} set aside in your daily budget'),
              if (current.isEmpty)
                Text(
                  plan.bills.isEmpty
                      ? 'Add a bill to reserve it before it is paid.'
                      : 'No bills due this cycle.',
                ),
              for (final row in [
                ...current,
                ...later,
                if (showSkipped) ...skipped,
              ]) ...[
                if (skipped.isNotEmpty && row == skipped.first)
                  heading('Skipped dates'),
                if (later.isNotEmpty && row == later.first)
                  heading('Next cycle'),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${row.bill.name} · ${money(row.bill.paise)}'),
                  subtitle: Text(
                    '${format.format(row.due)} · ${row.paid
                        ? "Matched"
                        : row.skipped
                        ? "Skipped"
                        : row.due.isBefore(dayOnly(now))
                        ? "Overdue"
                        : "Upcoming"}${row.bill.remind ? " · Reminder on" : ""}',
                  ),
                  onTap: () => editBill(plan, old: row.bill),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) async {
                      final i = plan.bills.indexOf(row.bill);
                      if (action == 'payment') {
                        final payment = data.expenses
                            .where((e) => e.id == row.matchedId)
                            .firstOrNull;
                        if (payment != null)
                          Navigator.push(
                            context,
                            sharedAxisRoute(
                              EditExpenseScreen(expense: payment),
                            ),
                          );
                        return;
                      }
                      if (action == 'edit') {
                        await editBill(plan, old: row.bill);
                        return;
                      }
                      if (action == 'stop') {
                        if (await agree(
                              context,
                              'Stop this bill?',
                              'This removes its reserve and reminders. Recorded payments stay in Activity.',
                              'Stop',
                            ) &&
                            mounted)
                          await change((p) => p.bills.removeAt(i));
                      } else {
                        await change(
                          (p) => p.bills[i] = p.bills[i].toggle(row.due),
                        );
                      }
                    },
                    itemBuilder: (_) => [
                      if (row.matchedId != null)
                        const PopupMenuItem(
                          value: 'payment',
                          child: Text('View matched payment'),
                        ),
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit bill'),
                      ),
                      if (!row.paid)
                        PopupMenuItem(
                          value: 'skip',
                          child: Text(
                            row.skipped
                                ? 'Restore this date'
                                : 'Skip this date',
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'stop',
                        child: Text('Stop bill'),
                      ),
                    ],
                  ),
                ),
              ],
              if (skipped.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => showSkipped = !showSkipped),
                  child: Text(
                    showSkipped ? 'Hide skipped dates' : 'Show skipped dates',
                  ),
                ),
              TextButton.icon(
                onPressed: () => editBill(plan),
                icon: const Icon(Icons.add),
                label: const Text('Add monthly bill'),
              ),
              if (suggestions.isNotEmpty) heading('Does this repeat?'),
              for (final s in suggestions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.merchant),
                  subtitle: Text(
                    '${money((s.amount * 100).round())} · Seen in ${s.monthCount} months',
                  ),
                  onTap: () => editBill(plan, suggestion: s),
                  trailing: IconButton(
                    tooltip: 'Dismiss suggestion',
                    icon: const Icon(Icons.close),
                    onPressed: () =>
                        change((p) => p.dismissed.add(merchantKey(s.merchant))),
                  ),
                ),
              if (plan.dismissed.isNotEmpty)
                TextButton(
                  onPressed: () => change((p) => p.dismissed.clear()),
                  child: const Text('Restore dismissed suggestions'),
                ),
            ],
            if (section == PlanSection.recap) ...[
              if (incomplete) const Text('Some payments may be missing.'),
              heading(
                '${format.format(recap.start)} – ${format.format(recap.end)}',
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${money(recap.current)} this week'),
                subtitle: incomplete || recap.previous == 0
                    ? null
                    : Text(
                        '${money(recap.previous)} on the same weekdays last week',
                      ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => activity(recap.start, recap.end),
              ),
              if (!incomplete && recap.previous > 0) ...[
                if (changes.isNotEmpty)
                  Text(
                    'Biggest change · ${changes.first.key.label} is ${money(changes.first.value.abs())} ${changes.first.value > 0 ? 'higher' : 'lower'} than last week.',
                  ),
                for (final change in changes.take(3))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(change.key.label),
                    subtitle: Text(
                      '${money(change.value.abs())} ${change.value > 0 ? "more" : "less"}',
                    ),
                    onTap: () => activity(recap.start, recap.end, change.key),
                  ),
                if (recap.current > 0)
                  TextButton(
                    onPressed: () => explain(recap),
                    child: const Text('Explain with AI'),
                  ),
                if (insight != null) Text('AI suggestion · $insight'),
              ],
            ],
            if (section == PlanSection.rules) ...[
              if (plan.rules.isEmpty)
                const Text(
                  'Edit a captured transaction to remember its category for future payments.',
                ),
              for (final entry in plan.rules.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.key),
                  subtitle: Text(ExpenseCategory.fromString(entry.value).label),
                  trailing: IconButton(
                    tooltip: 'Remove rule',
                    icon: const Icon(Icons.close),
                    onPressed: () => change((p) => p.rules.remove(entry.key)),
                  ),
                ),
            ],
            if (section != PlanSection.recap)
              const Padding(
                padding: EdgeInsets.only(top: 16),
                child: Text('Saved for this account on this device.'),
              ),
          ],
        ),
      ),
    );
  }
}

class _BillCalendar extends StatefulWidget {
  const _BillCalendar(this.entries, this.today, this.end);
  final List<BillEntry> entries;
  final DateTime today, end;
  @override
  State<_BillCalendar> createState() => _BillCalendarState();
}

class _BillCalendarState extends State<_BillCalendar> {
  late DateTime month = DateTime(widget.today.year, widget.today.month);
  DateTime? selected;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = widget.entries
        .where(
          (r) =>
              !r.paid &&
              !r.skipped &&
              !r.due.isBefore(widget.today) &&
              r.due.year == month.year &&
              r.due.month == month.month,
        )
        .toList();
    final dates = rows.map((r) => r.due.day).toSet();
    final length = DateTime(month.year, month.month + 1, 0).day;
    void step(int n) => setState(() {
      month = DateTime(month.year, month.month + n);
      selected = null;
    });
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Subscription calendar',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            ),
            Text('Upcoming through ${DateFormat('d MMM').format(widget.end)}'),
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: month.isAfter(widget.today)
                      ? () => step(-1)
                      : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat('MMMM yyyy').format(month),
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed:
                      DateTime(month.year, month.month + 1).isAfter(widget.end)
                      ? null
                      : () => step(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: [
                for (final day in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                  Expanded(child: Center(child: Text(day))),
              ],
            ),
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 7,
              mainAxisExtent: 48,
              children: [
                for (int i = 1; i < month.weekday; i++) const SizedBox.shrink(),
                for (int i = 1; i <= length; i++)
                  if (dates.contains(i))
                    Semantics(
                      label: 'Payment due',
                      selected: selected?.day == i,
                      child: Material(
                        shape: const CircleBorder(),
                        color: selected?.day == i
                            ? colors.primary
                            : colors.primaryContainer,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => setState(
                            () => selected = selected?.day == i
                                ? null
                                : DateTime(month.year, month.month, i),
                          ),
                          child: Center(
                            child: Text(
                              '$i',
                              style: TextStyle(
                                color: selected?.day == i
                                    ? colors.onPrimary
                                    : colors.onPrimaryContainer,
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Center(
                      child: Text(
                        '$i',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ),
              ],
            ),
            if (rows.isEmpty) const Text('No upcoming payments this month.'),
            for (final r in rows)
              if (selected == null || selected == r.due)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.bill.name),
                  subtitle: Text(DateFormat('EEE, d MMM').format(r.due)),
                  trailing: Text(money(r.bill.paise)),
                ),
          ],
        ),
      ),
    );
  }
}
