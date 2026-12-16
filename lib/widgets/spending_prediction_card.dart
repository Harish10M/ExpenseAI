import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/expense_provider.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';

/// Shows projected month-end total: daily average × days in month.
/// 100% local — no AI call needed.
class SpendingPredictionCard extends StatelessWidget {
  const SpendingPredictionCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Consumer<ExpenseProvider>(
      builder: (context, provider, _) {
        if (provider.monthlyTotal == 0) return const SizedBox.shrink();

        final now = DateTime.now();
        final daysElapsed = now.day;
        final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
        final daysLeft = daysInMonth - daysElapsed;
        final dailyAvg = provider.monthlyTotal / daysElapsed;
        final projected = dailyAvg * daysInMonth;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.primaryStart.withAlpha(20),
                AppColors.primaryEnd.withAlpha(10),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: AppColors.primaryStart.withAlpha(51)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.primaryStart.withAlpha(31),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.trending_up_rounded,
                    color: AppColors.primaryStart, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Expected this month',
                        style: TextStyle(
                            color: cs.onSurface.withAlpha(122),
                            fontSize: 11)),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        ShaderMask(
                          shaderCallback: (b) =>
                              AppColors.primaryGradient.createShader(b),
                          child: Text(
                            CurrencyFormatter.format(projected),
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('• $daysLeft day${daysLeft == 1 ? '' : 's'} left',
                            style: TextStyle(
                                color: cs.onSurface.withAlpha(97),
                                fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
