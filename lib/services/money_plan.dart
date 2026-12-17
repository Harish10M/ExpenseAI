import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'dart:convert';
import '../models/expense.dart';
import '../models/category.dart';
import 'secure_session_storage.dart';

String merchantKey(String? name) {
  final key = (name ?? '').trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return key.length < 3 ||
          {
            'unknown',
            'upi',
            'paytm',
            'phonepe',
            'google pay',
            'gpay',
            'bank',
            'payment',
          }.contains(key)
      ? ''
      : key;
}

DateTime monthDay(int year, int month, int day) =>
    DateTime(year, month, day.clamp(1, DateTime(year, month + 1, 0).day));
DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
int daysBetween(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

class Bill {
  final String name;
  final int paise, day;
  // Legacy bills have no reliable creation date. Keep their history intact.
  final DateTime? startsOn;
  final bool remind;
  final Set<String> skipped;
  const Bill(
    this.name,
    this.paise,
    this.day, {
    this.startsOn,
    this.remind = false,
    this.skipped = const {},
  });
  String key(DateTime due) => '${due.year}-${due.month}';
  Bill toggle(DateTime due) {
    final next = {...skipped};
    if (!next.remove(key(due))) next.add(key(due));
    return Bill(
      name,
      paise,
      day,
      startsOn: startsOn,
      remind: remind,
      skipped: next,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'paise': paise,
    'day': day,
    if (startsOn != null) 'startsOn': dayOnly(startsOn!).toIso8601String(),
    'remind': remind,
    'skipped': skipped.toList(),
  };
  factory Bill.fromJson(Map m) => Bill(
    m['name'],
    m['paise'],
    m['day'],
    startsOn: DateTime.tryParse(m['startsOn'] ?? ''),
    remind: m['remind'] ?? false,
    skipped: Set<String>.from(m['skipped'] ?? const []),
  );
}

class MoneyPlan {
  int payday = 1;
  int limit = 0;
  int reserve = 0;
  // Assignments are local plans, never recorded contributions.
  String? _assignmentCycle;
  final _assigned = <String, int>{};
  String cycleKey(DateTime date) =>
      '$payday/${cycleStart(date).toIso8601String()}';
  DateTime cycleStart(DateTime date) {
    final start = monthDay(date.year, date.month, payday);
    return start.isAfter(date)
        ? monthDay(date.year, date.month - 1, payday)
        : start;
  }

  Map<String, int> assignments(DateTime date, Set<String> active) {
    if (_assignmentCycle != cycleKey(date)) return {};
    return {
      for (final e in _assigned.entries)
        if (active.contains(e.key)) e.key: e.value,
    };
  }

  void assign(DateTime date, Set<String> active, String goal, int amount) {
    if (amount < 0 || !active.contains(goal)) throw StateError('Invalid goal');
    final next = assignments(date, active);
    if (amount == 0) {
      next.remove(goal);
    } else {
      next[goal] = amount;
    }
    if (next.values.fold<int>(0, (a, b) => a + b) > reserve)
      throw StateError('Reserve exceeded');
    _assigned
      ..clear()
      ..addAll(next);
    _assignmentCycle = cycleKey(date);
  }

  void resetAssignments() {
    _assigned.clear();
    _assignmentCycle = null;
  }

  int assignedFor(DateTime now) => _assignmentCycle == cycleKey(now)
      ? _assigned.values.fold<int>(0, (a, b) => a + b)
      : 0;
  final rules = <String, String>{};
  final bills = <Bill>[];
  final dismissed = <String>{};
  MoneyPlan();
  MoneyPlan.fromJson(Map data) {
    payday = data['payday'] ?? 1;
    limit = data['limit'] ?? 0;
    reserve = data['reserve'] ?? 0;
    _assignmentCycle = data['assignmentCycle'];
    _assigned.addAll(
      Map<String, int>.from(data['goalAssignments'] ?? const {}),
    );
    rules.addAll(Map<String, String>.from(data['rules'] ?? const {}));
    bills.addAll(
      (data['bills'] as List? ?? const []).map((m) => Bill.fromJson(m)),
    );
    dismissed.addAll(List<String>.from(data['dismissed'] ?? const []));
  }
  Map<String, dynamic> toJson() => {
    'payday': payday,
    'limit': limit,
    'reserve': reserve,
    'assignmentCycle': _assignmentCycle,
    'goalAssignments': _assigned,
    'rules': rules,
    'bills': bills.map((b) => b.toJson()).toList(),
    'dismissed': dismissed.toList(),
  };
  // Keep plan writes independent of legacy Android keystore failures.
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(
      resetOnError: false,
      migrateWithBackup: true,
      storageNamespace: 'expenseai_plan_v2',
    ),
  );
  bool legacyUnavailable = false;
  static Future<MoneyPlan> read(String user) async {
    final current = await _storage.read(key: 'money_plan_v2_$user');
    if (current != null) return MoneyPlan.fromJson(jsonDecode(current));
    // Never overwrite an unreadable legacy plan. Only create v2 on explicit save.
    try {
      final raw = await SecureSessionStorage.storage.read(
        key: 'money_plan_v1_$user',
      );
      return raw == null ? MoneyPlan() : MoneyPlan.fromJson(jsonDecode(raw));
    } on PlatformException catch (e) {
      final detail = '${e.message} ${e.details}';
      if (detail.contains('UserNotAuthenticated') ||
          detail.toLowerCase().contains('locked'))
        rethrow;
      return MoneyPlan()..legacyUnavailable = true;
    } on FormatException {
      return MoneyPlan()..legacyUnavailable = true;
    } on TypeError {
      return MoneyPlan()..legacyUnavailable = true;
    }
  }

  Future<void> save(String user) =>
      _storage.write(key: 'money_plan_v2_$user', value: jsonEncode(toJson()));
  ExpenseCategory categoryFor(String merchant, ExpenseCategory fallback) {
    final key = merchantKey(merchant);
    if (key.isEmpty ||
        fallback == ExpenseCategory.income ||
        !rules.containsKey(key))
      return fallback;
    final cat = ExpenseCategory.fromString(rules[key]!);
    return cat == ExpenseCategory.income ? fallback : cat;
  }

  PlanPeriod period(DateTime date, List<Expense> rows, int monthlyBudget) {
    final today = dayOnly(date);
    final start = cycleStart(today);
    final end = monthDay(start.year, start.month + 1, payday);
    final expenses = rows
        .where(
          (e) =>
              e.category != ExpenseCategory.income &&
              !e.date.toLocal().isBefore(start) &&
              e.date.toLocal().isBefore(end),
        )
        .toList();
    final matches = <String>{};
    final entries = <BillEntry>[];
    for (final bill in bills) {
      for (var i = 0; i <= 1; i++) {
        final due = monthDay(start.year, start.month + i, bill.day);
        if (due.isBefore(start) || !due.isBefore(end)) continue;
        if (bill.startsOn != null && due.isBefore(dayOnly(bill.startsOn!)))
          continue;
        final skipped = bill.skipped.contains(bill.key(due));
        final candidates = expenses
            .where(
              (e) =>
                  !matches.contains(e.id) &&
                  e.allocation == null &&
                  e.grossPaise == bill.paise &&
                  merchantKey(bill.name).isNotEmpty &&
                  merchantKey(e.merchant ?? e.title) ==
                      merchantKey(bill.name) &&
                  daysBetween(e.date.toLocal(), due).abs() <= 5,
            )
            .toList();
        final paid = !skipped && candidates.length == 1;
        if (paid) matches.add(candidates.single.id);
        entries.add((
          bill: bill,
          due: due,
          paid: paid,
          skipped: skipped,
          matchedId: paid ? candidates.single.id : null,
        ));
      }
    }
    entries.sort((a, b) => a.due.compareTo(b.due));
    return PlanPeriod(
      start,
      end,
      daysBetween(today, end),
      payday == 1 && monthlyBudget > 0 ? monthlyBudget : limit,
      reserve,
      expenses.fold<int>(0, (sum, e) => sum + (e.amount * 100).round()),
      entries,
    );
  }
}

typedef BillEntry = ({
  Bill bill,
  DateTime due,
  bool paid,
  bool skipped,
  String? matchedId,
});

class PlanPeriod {
  final DateTime start, end;
  final int days, budget, reserve, spent;
  final List<BillEntry> bills;
  const PlanPeriod(
    this.start,
    this.end,
    this.days,
    this.budget,
    this.reserve,
    this.spent,
    this.bills,
  );
  int get pending => bills
      .where((r) => !r.paid && !r.skipped)
      .fold(0, (s, r) => s + r.bill.paise);
  int get left => budget - spent - reserve - pending;
  int get spendable => budget - spent - pending;
  int get dailyFull => spendable > 0 ? spendable ~/ days : 0;
  DateTime get lastDay => DateTime(end.year, end.month, end.day - 1);
  int dailyAfter(int purchase) =>
      left > purchase ? (left - purchase) ~/ days : 0;
  int get daily => dailyAfter(0);

  // Project only variable expenses. Paid bills already count in spent and
  // upcoming bills in pending. The reserve is part of the projected savings.
  int? get forecast {
    final elapsed = daysBetween(start, end) - days + 1;
    if (budget <= 0 || elapsed < 3 || days < 1) return null;
    final paid = bills
        .where((r) => r.paid)
        .fold<int>(0, (s, r) => s + r.bill.paise);
    final variable = (spent - paid).clamp(0, spent);
    return spendable - (variable * (days - 1) / elapsed).round();
  }
}

class Recap {
  final int current, previous;
  final DateTime start, end;
  final Map<ExpenseCategory, int> changes;
  Recap(this.current, this.previous, this.start, this.end, this.changes);
  factory Recap.forDate(List<Expense> records, DateTime now) {
    final start = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final changes = <ExpenseCategory, int>{};
    int current = 0, previous = 0;
    for (final row in records) {
      if (row.category == ExpenseCategory.income) continue;
      final day = daysBetween(start, row.date.toLocal());
      final amount = (row.amount * 100).round();
      if (day >= 0 && day < now.weekday) {
        current += amount;
      } else if (day >= -7 && day < now.weekday - 7) {
        previous += amount;
      } else {
        continue;
      }
      changes[row.category] =
          (changes[row.category] ?? 0) + (day < 0 ? -amount : amount);
    }
    return Recap(current, previous, start, dayOnly(now), changes);
  }
}

int contributionCount(DateTime now, DateTime deadline, String frequency) {
  final days = daysBetween(now, deadline);
  if (days < 0) return 0;
  if (frequency == 'weekly') return days ~/ 7 + 1;
  final months = (deadline.year - now.year) * 12 + deadline.month - now.month;
  return months +
      (monthDay(now.year, now.month + months, now.day).isAfter(deadline)
          ? 0
          : 1);
}
