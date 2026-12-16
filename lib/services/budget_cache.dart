import 'dart:convert';
import '../models/budget.dart';
import 'secure_session_storage.dart';

/// Keep one month per account. Transactions already live in the encrypted ledger.
class BudgetCache {
  static String _key(String user) => 'home_limits_v1_$user';

  static String encode(DateTime month, List<Budget> rows) => jsonEncode({
    'month': month.month,
    'year': month.year,
    'rows': [
      for (final b in rows)
        {
          ...b.toJson(),
          'id': b.id,
          'created_at': b.createdAt.toIso8601String(),
        },
    ],
  });

  static List<Budget>? decode(String? raw, String user, DateTime month) {
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw);
      if (data['month'] != month.month || data['year'] != month.year)
        return null;
      final rows = [
        for (final row in data['rows'] as List) Budget.fromJson(row),
      ];
      if (rows.any(
        (b) =>
            b.userId != user ||
            b.year != month.year ||
            b.month != month.month ||
            !b.amount.isFinite ||
            b.amount < 0,
      ))
        return null;
      return rows;
    } catch (_) {
      return null;
    }
  }

  static Future<List<Budget>?> read(String user, DateTime month) async {
    try {
      return decode(
        await SecureSessionStorage.storage.read(key: _key(user)),
        user,
        month,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(
    String user,
    DateTime month,
    List<Budget> rows,
  ) async {
    try {
      await SecureSessionStorage.storage.write(
        key: _key(user),
        value: encode(month, rows),
      );
    } catch (_) {
      /* Cache failures must never turn a successful server edit into a failed edit. */
    }
  }
}
