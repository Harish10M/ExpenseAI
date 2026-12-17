import 'plan_screen.dart';
import '../services/transaction_sms_service.dart';
import '../data/expense_repository.dart' show PaymentCapture, ExpenseRepository;
import '../models/expense.dart';
import '../services/notification_parser_service.dart';
import 'package:intl/intl.dart';
import '../widgets/money_form.dart';
import '../utils/motion.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/budget_provider.dart';
import '../providers/app_lock_provider.dart';
import '../services/csv_export_service.dart';
import '../services/pdf_report_service.dart';
import '../services/supabase_service.dart';
import '../services/diagnostics_service.dart';
import '../utils/formatters.dart';
import '../utils/transitions.dart';
import 'budget_screen.dart';
import 'lock_screen.dart';
import 'transaction_sms_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _isExporting = false;

  bool _isSigningOut = false;

  Future<void> _generatePdfReport() async {
    setState(() => _isExporting = true);
    try {
      final expenses = context.read<ExpenseProvider>().expenses;
      if (expenses.isEmpty) {
        _showSnack('No expenses to report', isError: true);
        return;
      }
      final budgets = context.read<BudgetProvider>().budgets;
      final now = DateTime.now();
      await PdfReportService.generateAndShare(
        expenses: expenses,
        budgets: budgets,
        month: now.month,
        year: now.year,
        currency: context.read<SettingsProvider>().currencySymbol,
        healthScore: 75,
      );
    } catch (e) {
      if (mounted) _showSnack('PDF failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportCsv() async {
    setState(() => _isExporting = true);
    try {
      final expenses = context.read<ExpenseProvider>().expenses;
      if (expenses.isEmpty) {
        _showSnack('No expenses to export', isError: true);
        return;
      }
      final path = await CsvExportService.export(expenses);
      if (mounted) _showSnack('Saved to $path');
    } catch (e) {
      if (mounted) _showSnack('Export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _signOut() async {
    final pending = context.read<ExpenseProvider>().pendingSyncCount > 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: Text(
          pending
              ? 'Some changes are only saved on this device. They will stay encrypted here until you sign back into this account. Uninstalling may lose them.'
              : 'You’ll return to the sign-in screen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _isSigningOut = true);
    try {
      await SupabaseService.client.auth.signOut();
    } catch (_) {
      if (mounted)
        _showSnack('Could not sign out. Please try again.', isError: true);
    } finally {
      if (mounted) setState(() => _isSigningOut = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    final cs = Theme.of(context).colorScheme;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(
            color: isError ? cs.onErrorContainer : cs.onInverseSurface,
          ),
        ),
        backgroundColor: isError ? cs.errorContainer : cs.inverseSurface,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _chooseCurrency(SettingsProvider settings) async {
    final symbol = await _choose(context, 'Currency', settings.currencySymbol, {
      for (final currency in SettingsProvider.currencies)
        currency['symbol']!: '${currency['name']} · ${currency['symbol']}',
    }, note: 'Changes the symbol only. Amounts are not converted.');
    if (mounted && symbol != null) await settings.setCurrency(symbol);
  }

  Future<void> _chooseTheme(ThemeProvider theme) async {
    final selection = await _choose(
      context,
      'Appearance',
      theme.isDark ? AppThemeId.dark : AppThemeId.light,
      const {AppThemeId.light: 'Light', AppThemeId.dark: 'Dark'},
    );
    if (mounted && selection != null) theme.setTheme(selection);
  }

  Future<void> _export() async {
    final selection = await _sheet<String>(context, 'Export data', [
      ListTile(
        leading: const Icon(Icons.picture_as_pdf_outlined),
        title: const Text('Monthly PDF report'),
        subtitle: const Text('Share this month’s report'),
        onTap: () => Navigator.pop(context, 'pdf'),
      ),
      ListTile(
        leading: const Icon(Icons.table_view_outlined),
        title: const Text('Save CSV file'),
        subtitle: const Text('All transactions'),
        onTap: () => Navigator.pop(context, 'csv'),
      ),
    ]);
    if (!mounted) return;
    if (selection == 'pdf') await _generatePdfReport();
    if (selection == 'csv') await _exportCsv();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final theme = context.watch<ThemeProvider>();
    final lock = context.watch<AppLockProvider>();
    final budgets = context.watch<BudgetProvider>();
    final plan = context.watch<ExpenseProvider>().plan;
    final limit =
        plan != null && (plan.payday != 1 || budgets.totalMonthlyBudget == 0)
        ? plan.limit / 100
        : budgets.totalMonthlyBudget;
    final capture = context.select(
      (ExpenseProvider p) => p.hasNotificationPermission,
    );

    final cs = Theme.of(context).colorScheme;
    final symbol = settings.currencySymbol;
    final currency = SettingsProvider.currencies.firstWhere(
      (c) => c['symbol'] == symbol,
      orElse: () => {'name': symbol},
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
          children: [
            _Section('Spending', [
              _Row(
                Icons.account_balance_wallet_outlined,
                'Budget & savings',
                value: budgets.isLoading
                    ? 'Loading…'
                    : budgets.loadError != null && limit <= 0
                    ? 'Unavailable'
                    : limit > 0
                    ? CurrencyFormatter.formatPrecise(limit)
                    : 'Set limit',
                onTap: () => Navigator.push(
                  context,
                  sharedAxisRoute(const BudgetScreen()),
                ),
              ),
              _Row(
                Icons.event_note_outlined,
                'Bills & subscriptions',
                onTap: () => Navigator.push(
                  context,
                  sharedAxisRoute(const PlanScreen()),
                ),
              ),
              _Row(
                Icons.rule_outlined,
                'Merchant rules',
                onTap: () => Navigator.push(
                  context,
                  sharedAxisRoute(const PlanScreen(section: PlanSection.rules)),
                ),
              ),
              _Row(
                Icons.payments_outlined,
                'Currency',
                value: '${currency['name']} · $symbol',
                onTap: () => _chooseCurrency(settings),
              ),
              _Row(
                Icons.receipt_long_outlined,
                'Capture & SMS',
                value: capture ? 'On' : 'Off',
                onTap: () => Navigator.push(
                  context,
                  sharedAxisRoute(const CaptureScreen()),
                ),
              ),
              _Row(
                Icons.ios_share_rounded,
                'Export data',
                busy: _isExporting,
                onTap: _isExporting ? null : _export,
              ),
            ]),
            _Section('Preferences', [
              _Row(
                Icons.contrast_rounded,
                'Appearance',
                value: theme.isDark ? 'Dark' : 'Light',
                onTap: () => _chooseTheme(theme),
              ),
              _Row(
                Icons.notifications_none_rounded,
                'Daily reminder',
                subtitle: '8 PM',
                toggle: lock.dailyReminderEnabled,
                onToggle: lock.setDailyReminder,
              ),
              _Row(
                Icons.lock_outline_rounded,
                'Privacy & app lock',
                onTap: () => Navigator.push(
                  context,
                  sharedAxisRoute(const _PrivacyScreen()),
                ),
              ),
            ]),
            const SizedBox(height: 20),
            Center(
              child: TextButton.icon(
                onPressed: _isSigningOut ? null : _signOut,
                style: TextButton.styleFrom(foregroundColor: cs.error),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: Text(_isSigningOut ? 'Signing out…' : 'Sign out'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});
  @override
  State<CaptureScreen> createState() => _CaptureState();
}

class _CaptureState extends State<CaptureScreen> {
  String origin(ExpenseProvider p, Expense e) =>
      p.captureInfo['origin:${e.id}'] ??
      (e.source == ExpenseSource.sms ? 'sms' : '');

  String source(ExpenseProvider p, Expense e) {
    final app = origin(p, e);
    return ParsedTransaction.apps[app] ??
        (app.isEmpty ? 'Notification · app unavailable' : app);
  }

  Future<void> changeRule(ExpenseProvider p, String key, bool enable) async {
    try {
      await p.setReviewRule(key, enable);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enable
                  ? 'Future matches will wait for review. Existing entries are unchanged.'
                  : 'Review rule removed.',
            ),
          ),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not change review rule.')),
        );
    }
  }

  Widget correction(ExpenseProvider p, Expense e) {
    final key = ExpenseRepository.ruleKey(origin(p, e), e);
    if (key == null) return const SizedBox.shrink();
    final active = p.captureInfo.containsKey(key);
    return TextButton(
      onPressed: () => changeRule(p, key, !active),
      child: Text(
        active
            ? 'Undo review rule'
            : 'Incorrect capture? Review future matches',
      ),
    );
  }

  Future<void> decide(
    ExpenseProvider provider,
    PaymentCapture item,
    bool add,
  ) async {
    if (add &&
        await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Separate payment?'),
                content: const Text(
                  'This adds another expense. Confirm only if it is missing from Activity.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Confirm'),
                  ),
                ],
              ),
            ) !=
            true)
      return;
    if (!mounted) return;
    try {
      await provider.decidePayment(item, add);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save. Please retry.')),
        );
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<ExpenseProvider>().checkTracking();
    });
  }

  @override
  Widget build(BuildContext context) {
    final expenses = context.watch<ExpenseProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Capture & SMS')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          children: [
            if (expenses.captureError case final message?) ...[
              _Hint(message),
              TextButton.icon(
                onPressed: expenses.isLoading ? null : expenses.loadData,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry capture setup'),
              ),
            ],
            _Section('New payments', [
              _Row(
                Icons.notifications_none_rounded,
                'Notification access',
                value: expenses.hasNotificationPermission ? 'On' : 'Off',
                onTap: expenses.requestNotificationPermission,
                external: true,
              ),
            ]),
            const _Hint(
              'Manage access in Android settings to record payments from bank and UPI notifications.',
            ),
            _Section('Tracking health', [
              ListTile(
                leading: Icon(
                  expenses.listenerConnected
                      ? Icons.check_circle_outline
                      : Icons.info_outline,
                ),
                title: Text(
                  !expenses.hasNotificationPermission
                      ? 'Notification access is off'
                      : expenses.listenerConnected
                      ? 'Android listener connected'
                      : 'Waiting for Android listener',
                ),
                subtitle: Text(
                  [
                    expenses.lastCapture,
                    if (expenses.lastCheck case final time?)
                      'Last check ${DateFormat('h:mm a').format(time)}',
                    if (expenses.pendingSyncCount > 0)
                      '${expenses.pendingSyncCount} changes waiting to sync',
                    if (expenses.trackingIssue case final issue?) issue,
                  ].join('\n'),
                ),
              ),
              SwitchListTile.adaptive(
                title: const Text('SMS fallback'),
                subtitle: const Text(
                  'Allow SMS access to check new payment messages on this phone when Kharchu opens and every minute while open. Clear bank debits are added automatically. Uncertain matches wait for review.',
                ),
                value: expenses.smsFallback,
                onChanged: expenses.checking || !expenses.storageReady
                    ? null
                    : expenses.setFallback,
              ),
              TextButton.icon(
                onPressed: expenses.checking || !expenses.storageReady
                    ? null
                    : () async {
                        await expenses.checkTracking();
                        if (!mounted) return;
                        try {
                          await expenses.retrySync();
                        } catch (_) {
                          if (mounted)
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Sync retry unavailable. Check your connection.',
                                ),
                              ),
                            );
                        }
                      },
                icon: const Icon(Icons.refresh),
                label: Text(
                  expenses.checking ? 'Checking…' : 'Check now & retry',
                ),
              ),
            ]),
            if (expenses.heldPayments.isNotEmpty) ...[
              const _Hint(
                'Possible duplicates and uncertain payments are excluded from totals. Only add a payment if it is missing.',
              ),
              for (final item in expenses.heldPayments)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.expense.title} · ${money(item.expense.grossPaise)}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '${DateFormat('d MMM, h:mm a').format(item.expense.date)} · ${source(expenses, item.expense)}',
                        ),
                        correction(expenses, item.expense),
                        for (final e
                            in expenses.expenses
                                .where(
                                  (e) => TransactionMessage.matchesNearby(
                                    e,
                                    item.expense,
                                  ),
                                )
                                .take(2))
                          Text(
                            'Already recorded · ${e.title} · ${DateFormat(e.hasTime ? 'd MMM, h:mm a' : 'd MMM').format(e.date)}',
                          ),
                        Wrap(
                          children: [
                            TextButton(
                              onPressed: () => decide(expenses, item, false),
                              child: const Text('Dismiss'),
                            ),
                            TextButton(
                              onPressed: () => decide(expenses, item, true),
                              child: const Text('Add separate payment'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            ],
            ExpansionTile(
              leading: const Icon(Icons.history),
              title: const Text('Capture history'),
              subtitle: const Text('Saved payments and their sources'),
              children: [
                const _Hint(
                  'Review rules apply to the same app and merchant on this device. They leave past expenses unchanged.',
                ),
                if (!expenses.expenses.any(
                  (e) =>
                      e.source == ExpenseSource.sms ||
                      e.source == ExpenseSource.notification,
                ))
                  const _Hint('No saved captures yet.'),
                for (final e in expenses.expenses)
                  if (e.source == ExpenseSource.sms ||
                      e.source == ExpenseSource.notification)
                    ListTile(
                      title: Text('${e.title} · ${money(e.grossPaise)}'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${source(expenses, e)} · ${DateFormat(e.hasTime ? "d MMM, h:mm a" : "d MMM").format(e.date)}',
                          ),
                          correction(expenses, e),
                        ],
                      ),
                    ),
              ],
            ),
            if (expenses.captureInfo.keys.any(
              (k) => k.startsWith('review-rule:'),
            ))
              ExpansionTile(
                title: const Text('Review rules'),
                children: [
                  for (final key in expenses.captureInfo.keys.where(
                    (k) => k.startsWith('review-rule:'),
                  ))
                    ListTile(
                      title: Text(key.split(':').skip(2).join(':')),
                      subtitle: Text(
                        ParsedTransaction.apps[key.split(':')[1]] ??
                            key.split(':')[1],
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove rule',
                        icon: const Icon(Icons.close),
                        onPressed: () => changeRule(expenses, key, false),
                      ),
                    ),
                ],
              ),
            _Section('Missed payments', [
              _Row(
                Icons.sms_outlined,
                'Import transaction SMS',
                onTap: () => Navigator.push(
                  context,
                  sharedAxisRoute(const TransactionSmsScreen()),
                ),
              ),
            ]),
            const _Hint('Review messages and choose which payments to add.'),
          ],
        ),
      ),
    );
  }
}

class _PrivacyScreen extends StatefulWidget {
  const _PrivacyScreen();
  @override
  State<_PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<_PrivacyScreen> {
  bool _busy = false;
  Future<void> _lock(bool enabled) async {
    final lock = context.read<AppLockProvider>();
    setState(() => _busy = true);
    try {
      if (enabled && !await lock.hasPin()) {
        if (!mounted) return;
        final created = await Navigator.push(
          context,
          sharedAxisRoute<bool>(const PinSetupScreen()),
        );
        if (!mounted || created != true) return;
      }
      await lock.setEnabled(enabled);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppLockProvider>();
    const delays = {
      0: 'Immediately',
      1: '1 minute',
      5: '5 minutes',
      15: '15 minutes',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & app lock')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
          children: [
            _Section('Security', [
              _Row(
                Icons.lock_outline_rounded,
                'App lock',
                toggle: lock.isEnabled,
                onToggle: _busy ? null : _lock,
              ),
              if (lock.isEnabled)
                _Row(
                  Icons.schedule_outlined,
                  'Lock after',
                  value: delays[lock.timeoutMinutes],
                  onTap: () async {
                    final value = await _choose(
                      context,
                      'Lock after',
                      lock.timeoutMinutes,
                      delays,
                    );
                    if (mounted && value != null)
                      await lock.setTimeoutMinutes(value);
                  },
                ),
            ]),
            const _Hint('Use a PIN or available biometrics to unlock Kharchu.'),
            _Section('Diagnostics', [
              _Row(
                Icons.bug_report_outlined,
                'Share diagnostics',
                toggle: DiagnosticsService.enabled,
                onToggle: (value) async {
                  await DiagnosticsService.setEnabled(value);
                  if (mounted) setState(() {});
                },
              ),
            ]),
            const _Hint(
              'Optional reports send error categories and app and device information to Firebase. They exclude expense details, notification text and account IDs.',
            ),
          ],
        ),
      ),
    );
  }
}

Future<T?> _sheet<T>(BuildContext context, String title, List<Widget> items) =>
    showModalBottomSheet<T>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (ctx) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            ...items,
          ],
        ),
      ),
    );

Future<T?> _choose<T>(
  BuildContext context,
  String title,
  T current,
  Map<T, String> options, {
  String? note,
}) => _sheet<T>(context, title, [
  for (final entry in options.entries)
    ListTile(
      title: Text(entry.value),
      selected: entry.key == current,
      trailing: entry.key == current ? const Icon(Icons.check_rounded) : null,
      onTap: () => Navigator.pop(context, entry.key),
    ),
  if (note != null) _Hint(note),
]);

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.items);
  final String title;
  final List<Widget> items;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 20, 6, 10),
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
        Material(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: AnimatedSize(
            duration: AppMotion.duration(context, AppMotion.exit),
            curve: AppMotion.curve,
            alignment: Alignment.topCenter,
            child: Column(
              children: [
                for (final (i, item) in items.indexed) ...[
                  if (i > 0)
                    const Divider(indent: 52, endIndent: 16, height: 1),
                  item,
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(
    this.icon,
    this.title, {
    this.value,
    this.subtitle,
    this.toggle,
    this.onToggle,
    this.onTap,
    this.external = false,
    this.busy = false,
  });
  final IconData icon;
  final String title;
  final String? value, subtitle;
  final bool? toggle;
  final ValueChanged<bool>? onToggle;
  final VoidCallback? onTap;
  final bool external, busy;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final stacked =
        MediaQuery.sizeOf(context).width < 370 ||
        MediaQuery.textScalerOf(context).scale(14) > 16 ||
        (value?.length ?? 0) > 12;
    final detail = subtitle ?? (stacked ? value : null);
    return MergeSemantics(
      child: InkWell(
        onTap: toggle == null
            ? onTap
            : onToggle == null
            ? null
            : () => onToggle!(!toggle!),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 61),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                Icon(icon, size: 21, color: cs.onSurfaceVariant),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.bodyLarge),
                      if (detail != null)
                        Text(
                          detail,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (busy)
                  const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (toggle != null)
                  Switch(value: toggle!, onChanged: onToggle)
                else ...[
                  if (!stacked && value != null)
                    Text(
                      value!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    external
                        ? Icons.open_in_new_rounded
                        : Icons.chevron_right_rounded,
                    size: external ? 18 : 20,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
