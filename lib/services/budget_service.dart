import '../models/budget.dart';
import 'supabase_service.dart';

/// CRUD for the budgets table
class BudgetService {
  String? get _userId => SupabaseService.client.auth.currentUser?.id;

  Future<List<Budget>> getBudgets(
      {required int month, required int year}) async {
    final userId = _userId;
    if (userId == null) return [];
    try {
      final res = await SupabaseService.client
          .from('budgets')
          .select()
          .eq('user_id', userId)
          .eq('month', month)
          .eq('year', year);
      return res.map((b) => Budget.fromJson(b)).toList();
    } catch (_) {
      rethrow;
    }
  }

  Future<Budget?> setBudget({
    required String category,
    required double amount,
    required int month,
    required int year,
  }) async {
    final userId = _userId;
    if (userId == null) return null;
    try {
      final res = await SupabaseService.client
          .from('budgets')
          .upsert({
            'user_id': userId,
            'category': category,
            'amount': amount,
            'month': month,
            'year': year,
          }, onConflict: 'user_id,category,month,year')
          .select()
          .single();
      return Budget.fromJson(res);
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteBudget(String id) async {
    try {
      await SupabaseService.client.from('budgets').delete().eq('id', id);
    } catch (_) {}
  }
}
