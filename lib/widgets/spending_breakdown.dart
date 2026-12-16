import '../widgets/home_privacy.dart';
import '../utils/motion.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../screens/transactions_screen.dart';
import '../services/monthly_stats.dart';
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
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final stats = widget.stats;
    final entries = stats.categories.entries.where((e) => e.value > 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                HomePrivacy.mask(
                  context,
                  widget.range == null
                      ? DateFormat("'Spent in' MMMM").format(stats.month)
                      : 'Spent · ${DateFormat('d MMM').format(widget.range!.start)} – ${DateFormat('d MMM').format(widget.range!.end)}',
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: widget.onStats,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_outward_rounded, size: 17),
              label: Text(
                widget.range == null ? 'View stats' : 'View activity',
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              HomePrivacy.mask(
                context,
                CurrencyFormatter.formatPrecise(stats.spent),
              ),
              style: theme.textTheme.displayLarge?.copyWith(
                fontSize: 52,
                fontWeight: FontWeight.w500,
                letterSpacing: -1.8,
                height: 1.05,
              ),
            ),
          ),
        ),
        if (entries.isNotEmpty) ...[
          const SizedBox(height: 16),
          TweenAnimationBuilder<double>(
            duration: AppMotion.duration(context, AppMotion.chart),
            curve: AppMotion.curve,
            tween: Tween(
              begin: MediaQuery.disableAnimationsOf(context) ? 1 : 0,
              end: 1,
            ),
            builder: (context, t, child) =>
                ClipRect(clipper: _ShareClip(t), child: child),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 24,
                child: Row(
                  children: [
                    for (final e in entries)
                      Expanded(
                        flex: (e.value / stats.spent * 10000).round().clamp(
                          1,
                          10000,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: e.key.color,
                            border: e == entries.last
                                ? null
                                : Border(
                                    right: BorderSide(
                                      width: 2,
                                      color: cs.surface,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          AnimatedSize(
            duration: AppMotion.duration(context, AppMotion.exit),
            alignment: Alignment.topCenter,
            curve: AppMotion.curve,
            child: Column(
              children: [
                for (final e in entries.take(expanded ? entries.length : 3))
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
                                : Color.alphaBlend(Colors.black38, e.key.color),
                            size: 21,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              e.key.label,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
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
                          const SizedBox(width: 14),
                          SizedBox(
                            width: MediaQuery.sizeOf(context).width * .24,
                            child: FittedBox(
                              alignment: Alignment.centerRight,
                              fit: BoxFit.scaleDown,
                              child: Text(
                                HomePrivacy.mask(
                                  context,
                                  CurrencyFormatter.formatPrecise(e.value),
                                ),
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ),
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
      ],
    );
  }
}

class _ShareClip extends CustomClipper<Rect> {
  const _ShareClip(this.fraction);
  final double fraction;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * fraction, size.height);
  @override
  bool shouldReclip(_ShareClip old) => old.fraction != fraction;
}
