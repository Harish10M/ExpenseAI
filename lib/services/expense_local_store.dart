import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/expense.dart';

enum ExpenseSyncOperationType { upsert, delete }

/// Only explicit server tombstones can delete local rows during delta sync.
class ExpenseChanges {
  final expenses = <Expense>[];
  final deleted = <String, int>{};
  DateTime? latest;

  void add(Map<String, dynamic> row) {
    final time = DateTime.parse(row['updated_at'] as String).toUtc();
    if (latest == null || time.isAfter(latest!)) latest = time;
    if (row['deleted_at'] == null) {
      expenses.add(Expense.fromJson(row));
    } else {
      deleted[row['id'] as String] = (row['revision'] as num).toInt();
    }
  }
}

class ExpenseSyncOperation {
  const ExpenseSyncOperation({
    required this.id,
    required this.type,
    required this.expenseId,
    required this.queuedAt,
    this.expense,
    Map<String, dynamic>? savedPayload,
  }) : _savedPayload = savedPayload;

  final String id;
  final ExpenseSyncOperationType type;
  final String expenseId;
  final DateTime queuedAt;
  final Expense? expense;
  final Map<String, dynamic>? _savedPayload;

  // Retried operation IDs must send the same JSON as their original attempt.
  Map<String, dynamic>? get expensePayload =>
      _savedPayload ?? expense?.toJson();

  factory ExpenseSyncOperation.fromJson(Map<String, dynamic> json) {
    final expenseJson = json['expense'];
    return ExpenseSyncOperation(
      id: json['id'] as String,
      type: ExpenseSyncOperationType.values.byName(json['type'] as String),
      expenseId: json['expense_id'] as String,
      queuedAt: DateTime.parse(json['queued_at'] as String),
      expense: expenseJson is Map
          ? Expense.fromJson(Map<String, dynamic>.from(expenseJson))
          : null,
      savedPayload: expenseJson is Map
          ? Map<String, dynamic>.unmodifiable(expenseJson)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'expense_id': expenseId,
    'queued_at': queuedAt.toIso8601String(),
    'expense': expensePayload,
  };
}

class ExpenseLocalState {
  const ExpenseLocalState({
    required this.expenses,
    required this.pendingOperations,
  });

  final List<Expense> expenses;
  final List<ExpenseSyncOperation> pendingOperations;
}

/// Legacy compatibility utility. Production writes use ExpenseRepository.
@Deprecated(
  'Use ExpenseRepository; retained for legacy fixture compatibility only',
)
class ExpenseLocalStore {
  static const _version = 1;

  String _key(String userId) => 'expense_local_state_v$_version:$userId';

  Future<ExpenseLocalState> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId));
    if (raw == null) {
      return const ExpenseLocalState(expenses: [], pendingOperations: []);
    }

    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final expenses =
          (json['expenses'] as List<dynamic>? ?? const [])
              .map(
                (item) =>
                    Expense.fromJson(Map<String, dynamic>.from(item as Map)),
              )
              .toList()
            ..sort((a, b) => b.date.compareTo(a.date));
      final operations =
          (json['pending_operations'] as List<dynamic>? ?? const [])
              .map(
                (item) => ExpenseSyncOperation.fromJson(
                  Map<String, dynamic>.from(item as Map),
                ),
              )
              .toList()
            ..sort((a, b) => a.queuedAt.compareTo(b.queuedAt));
      return ExpenseLocalState(
        expenses: expenses,
        pendingOperations: operations,
      );
    } catch (_) {
      // A corrupt cache must not prevent a fresh server load.
      return const ExpenseLocalState(expenses: [], pendingOperations: []);
    }
  }

  Future<void> save({
    required String userId,
    required List<Expense> expenses,
    required List<ExpenseSyncOperation> pendingOperations,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId),
      jsonEncode({
        'expenses': expenses.map((expense) => expense.toJson()).toList(),
        'pending_operations': pendingOperations
            .map((operation) => operation.toJson())
            .toList(),
      }),
    );
  }
}
