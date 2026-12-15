import '../models/expense.dart';
import '../models/category.dart';

/// A recurring payment detected from transaction history.
class DetectedSubscription {
  final String merchant;
  final double amount;
  final int monthCount; // distinct calendar months it appeared in
  final ExpenseCategory category;

  const DetectedSubscription({
    required this.merchant,
    required this.amount,
    required this.monthCount,
    required this.category,
  });
}

/// Detects recurring (subscription-like) payments by scanning expense history.
class SubscriptionService {
  /// Scans [expenses] and returns subscriptions detected.
  ///
  /// Detection logic:
  ///  - Group by merchant (case-insensitive, non-empty) + exact amount.
  ///  - Count distinct calendar months each group appears in.
  ///  - If a group spans 2+ distinct months → report as subscription.
  static List<DetectedSubscription> detect(List<Expense> expenses) {
    // Only consider expenses with a known merchant or auto-detected title
    final candidates = expenses.where((e) {
      if (e.category == ExpenseCategory.income ||
          e.amount <= 0 ||
          e.allocation != null)
        return false;
      final key = e.merchant ?? e.title;
      return key.trim().isNotEmpty && key.trim().toLowerCase() != 'unknown';
    }).toList();

    // key = "merchant|amount"
    final groups = <String, List<Expense>>{};
    for (final e in candidates) {
      final merchant = (e.merchant ?? e.title).trim().toLowerCase();
      final key = '$merchant|${e.amount.toStringAsFixed(2)}';
      groups.putIfAbsent(key, () => []).add(e);
    }

    final subscriptions = <DetectedSubscription>[];
    for (final entry in groups.entries) {
      final items = entry.value;
      // Collect distinct year-month combos
      final months = <String>{};
      for (final e in items) {
        months.add('${e.date.year}-${e.date.month}');
      }
      if (months.length >= 2) {
        // Use most recent expense for category/merchant
        items.sort((a, b) => b.date.compareTo(a.date));
        final sample = items.first;
        subscriptions.add(
          DetectedSubscription(
            merchant: sample.merchant ?? sample.title,
            amount: sample.amount,
            monthCount: months.length,
            category: sample.category,
          ),
        );
      }
    }

    // Sort by amount descending
    subscriptions.sort((a, b) => b.amount.compareTo(a.amount));
    return subscriptions;
  }
}
