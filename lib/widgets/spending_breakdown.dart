import '../widgets/home_privacy.dart';
import '../utils/motion.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import '../screens/transactions_screen.dart';
import '../services/monthly_stats.dart';
import 'spending_hero.dart';
import '../utils/formatters.dart';
import '../utils/transitions.dart';

class SpendingBreakdown extends StatefulWidget {
  const SpendingBreakdown({
    super.key,
    required this.stats,
    this.range,
    required this.onStats,
  });
  final MonthlyStats stats;
  final DateTimeRange? range;
  final VoidCallback onStats;
  @override
  State<SpendingBreakdown> createState() => _SpendingBreakdownState();
}

class _SpendingBreakdownState extends State<SpendingBreakdown> {
  bool expanded = false;
  int _spendingRevision = 0;

  @override
  void didUpdateWidget(SpendingBreakdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.stats.month == oldWidget.stats.month &&
        widget.stats.expenseCount > oldWidget.stats.expenseCount) {
      _spendingRevision++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final stats = widget.stats;
    final entries = stats.categories.entries.where((e) => e.value > 0).toList();
    final largeType = MediaQuery.textScalerOf(context).scale(16) >= 23;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SpendingHero(
          title: widget.range == null
              ? DateFormat("'Spent in' MMMM").format(stats.month)
              : 'Spent · ${DateFormat('d MMM').format(widget.range!.start)} – ${DateFormat('d MMM').format(widget.range!.end)}',
          amount: stats.spent,
          action: widget.range == null ? 'View stats' : 'View activity',
          onAction: widget.onStats,
          spendingRevision: _spendingRevision,
        ),
        if (entries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 16),
                ChartEntrance(
                  replayOnActivation: false,
                  revision: _spendingRevision,
                  builder: (context, progress) => ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: AnimatedBuilder(
                      animation: progress,
                      builder: (context, child) => ClipRect(
                        clipper: _SpendingStripClip(
                          Curves.easeOutCubic.transform(
                            (progress.value * 2).clamp(0.0, 1.0),
                          ),
                          Directionality.of(context),
                        ),
                        child: child,
                      ),
                      child: SizedBox(
                        height: 24,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final e in entries)
                              Expanded(
                                flex: (e.value / stats.spent * 10000)
                                    .round()
                                    .clamp(1, 10000),
                                child: ColoredBox(color: e.key.color),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedSize(
                  duration: AppMotion.duration(context, AppMotion.exit),
                  alignment: Alignment.topCenter,
                  curve: AppMotion.curve,
                  child: Column(
                    children: [
                      for (final e in entries.take(
                        expanded ? entries.length : 3,
                      ))
                        InkWell(
                          onTap: () => Navigator.push(
                            context,
                            sharedAxisRoute(
                              TransactionsScreen(
                                initialCategory: e.key,
                                spendingRange: widget.range,
                              ),
                            ),
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 48),
                            child: Row(
                              children: [
                                Icon(
                                  e.key.icon,
                                  color: theme.brightness == Brightness.dark
                                      ? e.key.color
                                      : Color.alphaBlend(
                                          Colors.black38,
                                          e.key.color,
                                        ),
                                  size: 21,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        e.key.label,
                                        style: theme.textTheme.titleSmall,
                                      ),
                                      if (largeType)
                                        Text(
                                          HomePrivacy.mask(
                                            context,
                                            CurrencyFormatter.formatPrecise(
                                              e.value,
                                            ),
                                          ),
                                          style: theme.textTheme.bodyMedium,
                                        ),
                                    ],
                                  ),
                                ),
                                if (!largeType) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    HomePrivacy.mask(
                                      context,
                                      e.value / stats.spent < .01
                                          ? '<1%'
                                          : '${(100 * e.value / stats.spent).round()}%',
                                    ),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width:
                                        MediaQuery.sizeOf(context).width * .24,
                                    child: FittedBox(
                                      alignment: Alignment.centerRight,
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        HomePrivacy.mask(
                                          context,
                                          CurrencyFormatter.formatPrecise(
                                            e.value,
                                          ),
                                        ),
                                        style: theme.textTheme.titleMedium,
                                      ),
                                    ),
                                  ),
                                ],
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: cs.onSurfaceVariant,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (entries.length > 3)
                  TextButton(
                    onPressed: () => setState(() => expanded = !expanded),
                    child: Text(
                      HomePrivacy.mask(
                        context,
                        expanded
                            ? 'Show fewer categories'
                            : 'Show ${entries.length - 3} more ${entries.length == 4 ? 'category' : 'categories'}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SpendingStripClip extends CustomClipper<Rect> {
  const _SpendingStripClip(this.fraction, this.direction);

  final double fraction;
  final TextDirection direction;

  @override
  Rect getClip(Size size) {
    final width = size.width * fraction;
    final left = direction == TextDirection.ltr ? 0.0 : size.width - width;
    return Rect.fromLTWH(left, 0, width, size.height);
  }

  @override
  bool shouldReclip(_SpendingStripClip oldClipper) =>
      fraction != oldClipper.fraction || direction != oldClipper.direction;
}
