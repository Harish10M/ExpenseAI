import '../widgets/home_privacy.dart';
import 'dart:async';
import 'package:flutter/material.dart';

import '../models/expense.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';

// A short-lived event for mounted rows only. Sync and tab rebuilds cannot replay it.
final _savedId = ValueNotifier<String?>(null);
void highlightPayment(String id) {
  _savedId.value = id;
  _savedId.value = null;
}

Color transactionColor(BuildContext context, {required bool income}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  if (income) return dark ? AppColors.success : const Color(0xFF14664C);
  return dark ? const Color(0xFFFF8585) : const Color(0xFFB42330);
}

class ExpenseCard extends StatefulWidget {
  const ExpenseCard({
    super.key,
    required this.expense,
    this.onDelete,
    this.onLongPress,
    this.onTap,
    this.showExpandedLabels = false,
    this.showTime = false,
    this.showDivider = true,
  });

  final Expense expense;
  final FutureOr<void> Function()? onDelete;
  final VoidCallback? onTap, onLongPress;
  final bool showExpandedLabels;
  final bool showTime;
  final bool showDivider;

  @override
  State<ExpenseCard> createState() => _ExpenseCardState();
}

class _ExpenseCardState extends State<ExpenseCard> {
  Expense get expense => widget.expense;
  bool get showExpandedLabels => widget.showExpandedLabels;
  bool get showTime => widget.showTime;
  int pulse = 0;
  @override
  void initState() {
    super.initState();
    _savedId.addListener(_highlight);
  }

  @override
  void dispose() {
    _savedId.removeListener(_highlight);
    super.dispose();
  }

  void _highlight() {
    if (_savedId.value == expense.id &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context)) {
      setState(() => pulse++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final merchant = expense.merchant?.trim();
    final primaryLabel = merchant?.isNotEmpty == true
        ? merchant!
        : expense.title;
    final isIncome = expense.category.name == 'income';

    final card = TweenAnimationBuilder<double>(
      key: ValueKey((expense.id, pulse)),
      duration: const Duration(milliseconds: 550),
      tween: Tween(begin: pulse == 0 ? 0 : 1, end: 0),
      builder: (_, value, child) => ColoredBox(
        color: cs.primary.withValues(alpha: value * .14),
        child: child,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          borderRadius: BorderRadius.circular(22),
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              border: widget.showDivider
                  ? Border(bottom: BorderSide(color: cs.outlineVariant))
                  : null,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: expense.category.color.withValues(alpha: .14),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    expense.category.icon,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? expense.category.color
                        : cs.onSurface,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: Text(
                              HomePrivacy.mask(context, primaryLabel),
                              maxLines: showExpandedLabels ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: cs.onSurface,
                                fontSize: 16,
                                height: 1.25,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                HomePrivacy.mask(
                                  context,
                                  '${isIncome ? '+' : '−'}${CurrencyFormatter.formatPrecise(expense.amount)}',
                                ),
                                maxLines: 1,
                                style: TextStyle(
                                  color: transactionColor(
                                    context,
                                    income: isIncome,
                                  ),
                                  fontSize: 16,
                                  height: 1.2,
                                  letterSpacing: -.25,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        HomePrivacy.mask(
                          context,
                          '${expense.category.label}  •  ${showTime && expense.hasTime ? AppFormatters.time(expense.date.toLocal()) : DateFormatter.format(expense.date.toLocal())}',
                        ),
                        maxLines: showExpandedLabels ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 13,
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (expense.allocation case final a?)
                        Text(
                          HomePrivacy.mask(
                            context,
                            a.groupId == null
                                ? 'Refund applied'
                                : 'Your share · ${CurrencyFormatter.formatPrecise(expense.grossAmount)} paid',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      if (expense.source != ExpenseSource.manual ||
                          expense.reviewStatus ==
                              ExpenseReviewStatus.needsReview) ...[
                        const SizedBox(height: 7),
                        _SourceBadge(expense: expense),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final delete = widget.onDelete;
    if (delete == null) return card;

    return Dismissible(
      key: ValueKey(expense.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        if (await _confirmDelete(context) != true) return false;
        try {
          await delete();
          return true;
        } catch (_) {
          if (context.mounted)
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Could not delete on this device. Please retry.'),
              ),
            );
          return false;
        }
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.error.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.error.withValues(alpha: .24)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Delete',
              style: TextStyle(
                color: AppColors.error,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(width: 8),
            Icon(
              Icons.delete_outline_rounded,
              color: AppColors.error,
              size: 20,
            ),
          ],
        ),
      ),
      child: card,
    );
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            icon: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: .10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.delete_outline_rounded,
                color: AppColors.error,
              ),
            ),
            title: const Text('Delete transaction?'),
            content: Text(
              expense.allocation != null
                  ? 'This removes the original transaction and its entire split, refund or repayment history.'
                  : '“${expense.merchant ?? expense.title}” will be removed from your ledger.',
              textAlign: TextAlign.center,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                child: const Text('Delete'),
              ),
            ],
          ),
        ) ??
        false;
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    final needsReview = expense.reviewStatus == ExpenseReviewStatus.needsReview;
    final color = needsReview
        ? AppColors.warning
        : (expense.source == ExpenseSource.notification ||
              expense.source == ExpenseSource.sms)
        ? (Theme.of(context).brightness == Brightness.dark
              ? AppColors.success
              : const Color(0xFF14664C))
        : AppColors.primaryStart;
    final icon = needsReview
        ? Icons.error_outline_rounded
        : (expense.source == ExpenseSource.notification ||
              expense.source == ExpenseSource.sms)
        ? Icons.bolt_rounded
        : Icons.document_scanner_outlined;
    final label = needsReview
        ? 'Needs review'
        : (expense.source == ExpenseSource.notification ||
              expense.source == ExpenseSource.sms)
        ? (expense.source == ExpenseSource.sms ||
                  expense.notes == 'Imported from transaction SMS'
              ? 'SMS'
              : 'Auto')
        : 'Receipt scanned';

    return Semantics(
      label: label,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 11),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
