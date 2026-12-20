import 'package:flutter/material.dart';
import '../utils/formatters.dart';
import 'home_privacy.dart';
import 'expense_card.dart';
import 'spending_hero.dart';

/// A stable summary of the entries currently in view.
class LedgerSummary extends StatelessWidget {
  const LedgerSummary({
    super.key,
    required this.spent,
    required this.income,
    this.activityLabel,
  });
  final double spent, income;
  final String? activityLabel;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final activity = activityLabel != null;
    String money(double value) =>
        HomePrivacy.mask(context, CurrencyFormatter.formatPrecise(value));
    Widget figure(String label, double value, IconData icon, Color color) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: color),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                money(value),
                style: TextStyle(
                  fontSize: activity ? 24 : 21,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -.5,
                ),
              ),
            ),
          ],
        );
    final incoming = figure(
      'Income',
      income,
      Icons.south_west_rounded,
      transactionColor(context, income: true),
    );
    final other = activity
        ? figure('Spent', spent, Icons.north_east_rounded, cs.primary)
        : figure(
            'Net recorded',
            income - spent,
            Icons.swap_horiz_rounded,
            cs.primary,
          );
    final left = activity ? other : incoming;
    final right = activity ? incoming : other;
    return SpendingCardSurface(
      animateWave: false,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              activityLabel ?? 'Recorded spending',
              style: TextStyle(color: cs.onSurfaceVariant),
            ),
            if (!activity)
              FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text(
                  money(spent),
                  style: const TextStyle(
                    fontSize: 44,
                    letterSpacing: -1.5,
                    height: 1.3,
                  ),
                ),
              ),
            Divider(height: 24, color: cs.onSurface.withValues(alpha: .12)),
            if (MediaQuery.textScalerOf(context).scale(14) > 19)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [left, const SizedBox(height: 12), right],
              )
            else
              Row(
                children: [
                  Expanded(child: left),
                  const SizedBox(width: 12),
                  Expanded(child: right),
                ],
              ),
            if (!activity) ...[
              const SizedBox(height: 10),
              Text(
                'Net is income minus spending for this period.',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
