import '../utils/motion.dart';
import '../models/category.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:provider/provider.dart';
import '../providers/expense_provider.dart';
import '../models/expense.dart';

import '../utils/formatters.dart';
import '../widgets/expense_card.dart';
import '../widgets/expense_sync_banner.dart';
import '../utils/transitions.dart';
import 'edit_expense_screen.dart';
import 'stats_screen.dart';

enum _Filter { all, review, today, week, month }

enum _Sort { dateDesc, dateAsc, amountDesc, amountAsc }

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({
    super.key,
    this.onStats,
    this.initialCategory,
    this.spendingRange,
    this.showReviewQueue = false,
  });

  final DateTimeRange? spendingRange;
  final bool showReviewQueue;
  final ExpenseCategory? initialCategory;
  final VoidCallback? onStats;

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _query = TextEditingController();
  ExpenseCategory? _category;
  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  late _Filter _filter;
  _Sort _sort = _Sort.dateDesc;
  ExpenseSource? _source;
  DateTimeRange? _range;
  String _type = 'All';
  bool _reviewOnly = false;
  final _saving = <String>{};

  Future<void> _confirm(
    ExpenseProvider provider,
    Expense item, {
    bool undo = false,
  }) async {
    if (!_saving.add(item.id)) return;
    final session = provider.transactionImportSession;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await provider.updateExpense(
        item.copyWith(
          reviewStatus: undo
              ? ExpenseReviewStatus.needsReview
              : ExpenseReviewStatus.confirmed,
        ),
      );
      if (!mounted || session != provider.transactionImportSession || undo)
        return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Transaction confirmed'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () {
              if (!mounted || session != provider.transactionImportSession)
                return;
              for (final current in provider.expenses) {
                if (current.id == item.id) {
                  _confirm(provider, current, undo: true);
                  return;
                }
              }
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted && session == provider.transactionImportSession) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Could not update review status. Try again.'),
          ),
        );
      }
    } finally {
      _saving.remove(item.id);
    }
  }

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
    _range = widget.spendingRange;
    if (_range != null) _type = 'Expense';
    _filter = _range != null || _category == null ? _Filter.all : _Filter.month;
    _reviewOnly = widget.showReviewQueue;
  }

  List<Expense> _applyFilter(List<Expense> expenses) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Parse smart search token once
    final smartSearch = _parseSmartSearch(_query.text);

    return expenses.where((e) {
      // ── Smart search ────────────────────────────────────────────────────
      if (_category != null && e.category != _category) return false;
      if (!smartSearch(e)) return false;
      if (_reviewOnly && e.reviewStatus != ExpenseReviewStatus.needsReview)
        return false;
      if (_source != null && e.source != _source) return false;
      if (_type == 'Shared' && e.allocation?.groupId == null) return false;
      if (_type == 'Outstanding' && (e.allocation?.outstanding ?? 0) == 0)
        return false;
      if (_type == 'Refunded' &&
          (e.allocation == null || e.allocation!.groupId != null))
        return false;
      if (_type == 'Income' && e.category.name != 'income') return false;
      if (_type == 'Expense' && e.category.name == 'income') return false;

      // ── Time filter ─────────────────────────────────────────────────────
      final local = e.date.toLocal();
      final d = DateTime(local.year, local.month, local.day);
      if (_range case final range?) {
        return !d.isBefore(range.start) && !d.isAfter(range.end);
      }
      switch (_filter) {
        case _Filter.review:
          return e.reviewStatus == ExpenseReviewStatus.needsReview;
        case _Filter.today:
          return d == today;
        case _Filter.week:
          return today.difference(d).inDays >= 0 &&
              today.difference(d).inDays < 7;
        case _Filter.month:
          return d.year == now.year && d.month == now.month;
        case _Filter.all:
          return true;
      }
    }).toList();
  }

  /// Returns a predicate that applies the smart search query [query] to an expense.
  ///
  /// Supported tokens:
  ///   `>500`        amount greater than 500
  ///   `<200`        amount less than 200
  ///   `=500`        amount exactly 500 (±1 tolerance)
  ///   `food`        matches title, merchant, or category label
  bool Function(Expense) _parseSmartSearch(String query) {
    final q = query.trim();
    if (q.isEmpty) return (_) => true;

    // Amount comparisons: >500, <200, =300
    if (q.startsWith('>') || q.startsWith('<') || q.startsWith('=')) {
      final op = q[0];
      final num = double.tryParse(q.substring(1).trim());
      if (num != null) {
        return (e) {
          switch (op) {
            case '>':
              return e.amount > num;
            case '<':
              return e.amount < num;
            case '=':
              return (e.amount - num).abs() < 1;
            default:
              return true;
          }
        };
      }
    }

    // Text search: title, merchant, category label, notes
    final lower = q.toLowerCase();
    return (e) {
      if (e.title.toLowerCase().contains(lower)) return true;
      if (e.merchant?.toLowerCase().contains(lower) == true) return true;
      if (e.category.label.toLowerCase().contains(lower)) return true;
      if (e.notes?.toLowerCase().contains(lower) == true) return true;
      return false;
    };
  }

  List<Expense> _applySort(List<Expense> expenses) {
    final list = List<Expense>.from(expenses);
    switch (_sort) {
      case _Sort.dateDesc:
        list.sort((a, b) => b.date.compareTo(a.date));
      case _Sort.dateAsc:
        list.sort((a, b) => a.date.compareTo(b.date));
      case _Sort.amountDesc:
        list.sort((a, b) => b.amount.compareTo(a.amount));
      case _Sort.amountAsc:
        list.sort((a, b) => a.amount.compareTo(b.amount));
    }
    return list;
  }

  String _filterLabel(_Filter f) {
    switch (f) {
      case _Filter.all:
        return 'All';
      case _Filter.review:
        return 'Needs review';
      case _Filter.today:
        return 'Today';
      case _Filter.week:
        return 'Last 7 days';
      case _Filter.month:
        return 'This Month';
    }
  }

  void _openEdit(BuildContext context, Expense expense) {
    Navigator.push(
      context,
      sharedAxisRoute(EditExpenseScreen(expense: expense)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Consumer<ExpenseProvider>(
          builder: (context, provider, _) {
            final sorted = _applySort(_applyFilter(provider.expenses));
            final compact =
                MediaQuery.sizeOf(context).height < 700 ||
                MediaQuery.textScalerOf(context).scale(14) > 18;
            final byAmount =
                _sort == _Sort.amountDesc || _sort == _Sort.amountAsc;
            final dateLabel = DateFormat('EEE, d MMM yyyy');
            final grouped = <String, List<Expense>>{};
            double spending = 0, income = 0;
            for (final e in sorted) {
              if (e.category == ExpenseCategory.income) {
                income += e.amount;
              } else {
                spending += e.amount;
              }
              final date = e.date.toLocal();
              final relative = DateFormatter.format(date);
              final label = relative == 'Today' || relative == 'Yesterday'
                  ? relative
                  : dateLabel.format(date);
              grouped
                  .putIfAbsent(
                    byAmount
                        ? (_sort == _Sort.amountDesc
                              ? 'Highest first'
                              : 'Lowest first')
                        : label,
                    () => [],
                  )
                  .add(e);
            }
            final filtered =
                _query.text.isNotEmpty ||
                _reviewOnly ||
                _category != null ||
                _filter != _Filter.all ||
                _type != 'All' ||
                _source != null;
            final rows = <Object>[
              for (final group in grouped.entries) ...[group, ...group.value],
            ];
            return CustomScrollView(
              key: const PageStorageKey('transactions-scroll'),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Activity',
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Stats',
                          onPressed:
                              widget.onStats ??
                              () => Navigator.push(
                                context,
                                sharedAxisRoute(const StatsScreen()),
                              ),
                          icon: const Icon(Icons.bar_chart_rounded),
                        ),
                        if (Navigator.canPop(context))
                          IconButton(
                            tooltip: 'Back',
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close_rounded),
                          ),
                      ],
                    ),
                  ),
                ),
                if (!provider.isLoading && sorted.isNotEmpty && !compact)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${sorted.length} ${sorted.length == 1 ? 'transaction' : 'transactions'} · ${filtered ? 'Filtered results' : 'All time'}',
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              for (final item in [
                                ('Spent', spending),
                                ('Income', income),
                              ])
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.$1,
                                        style: TextStyle(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          CurrencyFormatter.formatPrecise(
                                            item.$2,
                                          ),
                                          style: TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w500,
                                            color: item.$1 == 'Income'
                                                ? (Theme.of(
                                                            context,
                                                          ).brightness ==
                                                          Brightness.dark
                                                      ? const Color(0xff66d2b0)
                                                      : const Color(0xff14664c))
                                                : cs.onSurface,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (provider.isSyncing ||
                    provider.pendingSyncCount > 0 ||
                    provider.loadError != null)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    sliver: SliverToBoxAdapter(
                      child: ExpenseSyncBanner(provider: provider),
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: TextField(
                              controller: _query,
                              onChanged: (_) => setState(() {}),
                              style: TextStyle(
                                color: cs.onSurface,
                                fontSize: 14,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Search or try >500',
                                suffixIcon: _query.text.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: 'Clear search',
                                        onPressed: () => setState(_query.clear),
                                        icon: const Icon(Icons.close),
                                      ),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  size: 21,
                                  color: cs.onSurfaceVariant,
                                ),
                                filled: true,
                                fillColor: cs.surface,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: cs.primary),
                                ),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 16,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PopupMenuButton<_Sort>(
                          tooltip: 'Sort transactions',
                          initialValue: _sort,
                          onSelected: (value) => setState(() => _sort = value),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: _Sort.dateDesc,
                              child: Text('Newest first'),
                            ),
                            PopupMenuItem(
                              value: _Sort.dateAsc,
                              child: Text('Oldest first'),
                            ),
                            PopupMenuItem(
                              value: _Sort.amountDesc,
                              child: Text('Highest amount'),
                            ),
                            PopupMenuItem(
                              value: _Sort.amountAsc,
                              child: Text('Lowest amount'),
                            ),
                          ],
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: cs.surface,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.tune_rounded, size: 21),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                    child: Row(
                      children: [
                        if (filtered)
                          TextButton(
                            onPressed: () => setState(() {
                              _category = null;
                              _range = null;
                              _reviewOnly = false;
                              _source = null;
                              _type = 'All';
                              _filter = _Filter.all;
                              _query.clear();
                            }),
                            child: const Text('Clear all'),
                          ),
                        IconButton(
                          tooltip: 'Choose date range',
                          icon: const Icon(Icons.date_range_outlined),
                          onPressed: () async {
                            final picked = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(1900),
                              lastDate: DateTime(
                                DateTime.now().year + 1,
                                12,
                                31,
                              ),
                              initialDateRange: _range,
                            );
                            if (picked != null && mounted)
                              setState(() {
                                _range = picked;
                                _filter = _Filter.all;
                              });
                          },
                        ),
                        if (_range case final range?)
                          InputChip(
                            label: Text(
                              range.start == range.end
                                  ? DateFormat('d MMM yyyy').format(range.start)
                                  : '${DateFormat('d MMM').format(range.start)} – ${DateFormat('d MMM yyyy').format(range.end)}',
                            ),
                            onDeleted: () => setState(() => _range = null),
                          ),
                        if (_category != null)
                          InputChip(
                            label: Text(_category!.label),
                            onDeleted: () => setState(() => _category = null),
                          ),
                        _menu<_Filter>(
                          label: _reviewOnly ? 'Needs review' : 'Status',
                          selected: _reviewOnly,
                          options: const {
                            _Filter.all: 'All statuses',
                            _Filter.review: 'Needs review',
                          },
                          onChanged: (v) =>
                              setState(() => _reviewOnly = v == _Filter.review),
                        ),
                        _menu<_Filter>(
                          label:
                              _filter == _Filter.all ||
                                  _filter == _Filter.review
                              ? 'Date'
                              : _filterLabel(_filter),
                          selected:
                              _filter != _Filter.all &&
                              _filter != _Filter.review,
                          options: const {
                            _Filter.all: 'All dates',
                            _Filter.today: 'Today',
                            _Filter.week: 'Last 7 days',
                            _Filter.month: 'This month',
                          },
                          onChanged: (v) => setState(() {
                            _range = null;
                            _filter = v;
                          }),
                        ),
                        _menu<String>(
                          label: _source == null ? 'Source' : _source!.name,
                          selected: _source != null,
                          options: const {
                            'all': 'All sources',
                            'manual': 'Manual',
                            'notification': 'Notification',
                            'sms': 'SMS',
                            'receipt': 'Receipt',
                          },
                          onChanged: (v) => setState(
                            () => _source = v == 'all'
                                ? null
                                : ExpenseSource.values.byName(v),
                          ),
                        ),
                        _menu<String>(
                          label: _type == 'All' ? 'Type' : _type,
                          selected: _type != 'All',
                          options: const {
                            'All': 'All types',
                            'Income': 'Income',
                            'Expense': 'Expense',
                            'Shared': 'Shared',
                            'Outstanding': 'Outstanding',
                            'Refunded': 'Refunded',
                          },
                          onChanged: (v) => setState(() => _type = v),
                        ),
                      ],
                    ),
                  ),
                ),
                if (provider.isLoading)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (sorted.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(32, 60, 32, 40),
                      child: Column(
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 34,
                            color: cs.onSurfaceVariant,
                          ),
                          const SizedBox(height: 18),
                          Text(
                            provider.expenses.isEmpty
                                ? 'Your activity starts here'
                                : _reviewOnly &&
                                      provider.expensesNeedingReview.isEmpty
                                ? 'Review complete'
                                : 'No matching transactions',
                            style: TextStyle(
                              color: cs.onSurface,
                              fontSize: 21,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            provider.expenses.isEmpty
                                ? 'Add an expense to see your spending, all in one place.'
                                : _reviewOnly &&
                                      provider.expensesNeedingReview.isEmpty
                                ? 'No transactions need review.'
                                : 'Try another search or adjust your filters.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: cs.onSurfaceVariant,
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  TweenAnimationBuilder<double>(
                    key: ValueKey((
                      _sort,
                      _category,
                      _type,
                      _source,
                      _reviewOnly,
                      _filter,
                    )),
                    duration: AppMotion.duration(context),
                    tween: Tween(
                      begin: MediaQuery.disableAnimationsOf(context) ? 1 : .62,
                      end: 1,
                    ),
                    curve: AppMotion.curve,
                    builder: (_, opacity, child) =>
                        SliverOpacity(opacity: opacity, sliver: child),
                    child: SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      sliver: SliverList.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, index) {
                          final item = rows[index];
                          if (item is Expense) {
                            final card = ExpenseCard(
                              key: ValueKey(item.id),
                              expense: item,
                              showTime: !byAmount,
                              onDelete: () => provider.deleteExpense(item.id),
                              onTap: () => _openEdit(context, item),
                            );
                            if (!_reviewOnly) return card;
                            return Column(
                              key: ValueKey('review-${item.id}'),
                              children: [
                                card,
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    TextButton(
                                      onPressed: () => _openEdit(context, item),
                                      child: const Text('Edit details'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => _confirm(provider, item),
                                      icon: const Icon(Icons.check),
                                      label: const Text('Looks right'),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          }
                          final group = item as MapEntry<String, List<Expense>>;
                          final net = group.value.fold<double>(
                            0,
                            (sum, e) =>
                                sum +
                                (e.category == ExpenseCategory.income
                                    ? e.amount
                                    : -e.amount),
                          );
                          return Padding(
                            padding: const EdgeInsets.only(top: 16, bottom: 3),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              spacing: 8,
                              children: [
                                Text(
                                  group.key,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                Text(
                                  'Net ${net < 0 ? '−' : ''}${CurrencyFormatter.formatPrecise(net.abs())}',
                                  style: TextStyle(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _menu<T>({
    required String label,
    required bool selected,
    required Map<T, String> options,
    required ValueChanged<T> onChanged,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: PopupMenuButton<T>(
        tooltip: label,
        onSelected: onChanged,
        itemBuilder: (_) => options.entries
            .map((e) => PopupMenuItem<T>(value: e.key, child: Text(e.value)))
            .toList(),
        child: AnimatedContainer(
          duration: AppMotion.duration(context),
          curve: AppMotion.curve,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: selected ? cs.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(32),
          ),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  color: selected ? cs.primary : cs.onSurface,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: selected ? cs.primary : cs.onSurface,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
