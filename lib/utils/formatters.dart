import 'package:intl/intl.dart';

class CurrencyFormatter {
  static String _symbol = '₹';
  static String get symbol => _symbol;

  /// Called by SettingsProvider whenever the user changes currency
  static void updateSymbol(String symbol) => _symbol = symbol;

  static final _preciseAmount = NumberFormat('#,##0.##', 'en_IN');

  static final _fractional = NumberFormat('#,##0.00', 'en_IN');
  static String formatPrecise(double amount) {
    final formatter = (amount * 100).round() % 100 == 0
        ? _preciseAmount
        : _fractional;
    return '$_symbol${formatter.format(amount)}';
  }

  static String format(double amount) {
    if (amount >= 1000000) {
      return '$_symbol${(amount / 100000).toStringAsFixed(1)}L';
    } else if (amount >= 100000) {
      return '$_symbol${(amount / 100000).toStringAsFixed(2)}L';
    } else {
      final formatter = NumberFormat('#,##0', 'en_IN');
      return '$_symbol${formatter.format(amount)}';
    }
  }
}

class DateFormatter {
  static String format(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final dateOnly = DateTime(date.year, date.month, date.day);

    if (dateOnly == today) return 'Today';
    if (dateOnly == yesterday) return 'Yesterday';
    return DateFormat('dd MMM').format(date);
  }

  static String formatFull(DateTime date) =>
      DateFormat('dd MMM yyyy').format(date);
}

class AppFormatters {
  AppFormatters._();

  static String currency(double amount) => CurrencyFormatter.format(amount);
  static String currencyCompact(double amount) =>
      CurrencyFormatter.format(amount);
  static String date(DateTime dt) => DateFormatter.formatFull(dt);
  static String monthYear(DateTime dt) => DateFormat('MMM yyyy').format(dt);
  static String relativeDate(DateTime dt) => DateFormatter.format(dt);
  static String time(DateTime dt) => DateFormat('h:mm a').format(dt);
}
