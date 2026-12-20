import '../models/expense.dart';
import 'supabase_service.dart';
import 'expense_local_store.dart';

/// Expense CRUD via Supabase
class ExpenseService {
  String? get _userId => SupabaseService.client.auth.currentUser?.id;

  // ── Read ─────────────────────────────────────────────────────────────────

  String _account(String? expected) {
    final id = _userId;
    if (id == null || (expected != null && expected != id)) {
      throw StateError('Account changed');
    }
    return id;
  }

  Future<List<Expense>> getExpenses({String? expectedUserId}) async {
    final changes = await getChanges(_account(expectedUserId), null);
    return changes.expenses;
  }

  /// Page by immutable ID so concurrent deletes cannot shift later pages.
  Future<ExpenseChanges> getChanges(String userId, DateTime? since) async {
    final changes = ExpenseChanges();
    String? after;
    while (true) {
      _account(userId);
      var query = SupabaseService.client
          .from('transactions')
          .select()
          .eq('user_id', userId);
      if (since != null) {
        query = query.gte('updated_at', since.toUtc().toIso8601String());
      }
      if (after != null) query = query.gt('id', after);
      final page = await query
          .order('id')
          .limit(500)
          .timeout(const Duration(seconds: 8));
      _account(userId);
      if (page.isEmpty) return changes;
      for (final row in page) {
        changes.add(row);
      }
      after = page.last['id'] as String;
      if (page.length < 500) return changes;
    }
  }

  Future<int> applyOperation(
    ExpenseSyncOperation operation,
    int expectedRevision,
    String userId,
  ) async {
    _account(userId);
    final result = await SupabaseService.client
        .rpc(
          'apply_expense_operation_v2',
          params: {
            'operation_id': operation.id,
            'entity_id': operation.expenseId,
            'expected_revision': expectedRevision,
            'operation_kind': operation.type.name,
            'payload': operation.expensePayload ?? <String, dynamic>{},
          },
        )
        .timeout(const Duration(seconds: 15));
    _account(userId);
    return (result['revision'] as num).toInt();
  }
}
