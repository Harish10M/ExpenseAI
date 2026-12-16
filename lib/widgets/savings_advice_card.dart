import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/expense_provider.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';

/// Shows the top saving opportunity — AI-generated if available, else local fallback.
class SavingsAdviceCard extends StatelessWidget {
  const SavingsAdviceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Consumer<ExpenseProvider>(
      builder: (context, ep, _) {
        final advice = _localAdvice(ep);
        if (advice == null) return const SizedBox.shrink();

        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.success.withAlpha(23),
                AppColors.primaryEnd.withAlpha(13),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: AppColors.success.withAlpha(56)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.success.withAlpha(36),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.lightbulb_rounded,
                    color: AppColors.success, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SAVINGS OPPORTUNITY',
                      style: TextStyle(
                          color: AppColors.success,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8)),
                    const SizedBox(height: 5),
                    Text(advice,
                        style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 13,
                            height: 1.45,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String? _localAdvice(ExpenseProvider ep) {
    final breakdown = ep.categoryBreakdown;
    if (breakdown.isEmpty) return null;
    final top =
        breakdown.entries.reduce((a, b) => a.value > b.value ? a : b);
    final cut = top.value * 0.15;
    return 'Cut ${top.key.label} by ${CurrencyFormatter.format(cut)}/month '
        '→ save ${CurrencyFormatter.format(cut * 12)}/year';
  }
}
