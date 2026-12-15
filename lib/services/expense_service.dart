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
    final userId = _account(expectedUserId);
    final result = <Expense>[];
    for (var offset = 0; ; offset += 500) {
      _account(userId);
      final res = await SupabaseService.client
          .from('transactions')
          .select()
          .eq('user_id', userId)
          .isFilter('deleted_at', null)
          .order('id')
          .range(offset, offset + 499)
          .timeout(const Duration(seconds: 8));
      _account(userId);
      result.addAll(res.map((e) => Expense.fromJson(e)));
      if (res.length < 500) return result;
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
            'payload': operation.expense?.toJson() ?? <String, dynamic>{},
          },
        )
        .timeout(const Duration(seconds: 15));
    _account(userId);
    return (result['revision'] as num).toInt();
  }
}
