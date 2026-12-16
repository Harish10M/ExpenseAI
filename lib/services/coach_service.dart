// ── filename: lib/services/coach_service.dart ──
import 'dart:async';
import 'package:timezone/timezone.dart' as tz;
import 'secure_legacy_preferences.dart';
import '../models/coach_goal.dart';
import '../models/coach_profile.dart';
import '../models/coach_manual_saving.dart';
import 'supabase_service.dart';

class CoachService {
  static final _client = SupabaseService.client;

  static String _p(int n) => n.toString().padLeft(2, '0');

  // ── Database CRUD for coach_goals ──────────────────────────────────────────

  static Future<CoachGoal?> fetchGoal(String userId) async {
    try {
      final res = await _client
          .from('coach_goals')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      if (res == null) return null;
      return CoachGoal.fromJson(res);
    } catch (_) {
      return null;
    }
  }

  static Future<CoachGoal> createGoal(CoachGoal goal) async {
    final res = await _client
        .from('coach_goals')
        .insert(goal.toJson())
        .select()
        .single()
        .timeout(const Duration(seconds: 5));
    return CoachGoal.fromJson(res);
  }

  static Future<void> updateGoal(CoachGoal goal) async {
    await _client
        .from('coach_goals')
        .update(goal.toJson())
        .eq('id', goal.id)
        .timeout(const Duration(seconds: 5));
  }

  static Future<void> deleteGoal(String goalId) async {
    await _client
        .from('coach_goals')
        .delete()
        .eq('id', goalId)
        .timeout(const Duration(seconds: 5));
  }

  // ── Database CRUD for coach_profile ────────────────────────────────────────

  static Future<int> getSalaryDay(String userId) async {
    try {
      final localVal = int.tryParse(await SecureLegacyPreferences.read('salary_day_$userId') ?? '');
      if (localVal != null) return localVal;
    } catch (_) {}
    return 31; // Default: end of month
  }

  static Future<void> saveSalaryDayLocal(String userId, int day) async {
    try {
      await SecureLegacyPreferences.write('salary_day_$userId', day.toString());
    } catch (_) {}
  }

  static Future<CoachProfile?> fetchProfile(String userId) async {
    try {
      final res = await _client
          .from('coach_profile')
          .select()
          .eq('user_id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      
      final localDay = await getSalaryDay(userId);
      if (res == null) return null;

      final profile = CoachProfile.fromJson(res);
      final supabaseDay = res['salary_day'] as int?;
      if (supabaseDay != null) {
        await saveSalaryDayLocal(userId, supabaseDay);
        return profile;
      } else {
        return profile.copyWith(salaryDay: localDay);
      }
    } catch (_) {
      return null;
    }
  }

  static Future<CoachProfile> saveProfile(CoachProfile profile) async {
    // Save to SharedPreferences first for bulletproof local resilience
    await saveSalaryDayLocal(profile.userId, profile.salaryDay);

    try {
      final res = await _client
          .from('coach_profile')
          .upsert(profile.toJson(), onConflict: 'user_id')
          .select()
          .single()
          .timeout(const Duration(seconds: 5));
      return CoachProfile.fromJson(res);
    } catch (e) {
      // If the column 'salary_day' does not exist in the remote DB yet,
      // fallback to saving without it, ensuring no app crash/failure.
      if (e.toString().contains('salary_day') || e.toString().contains('Could not find column')) {
        final Map<String, dynamic> fallbackJson = profile.toJson()..remove('salary_day');
        final res = await _client
            .from('coach_profile')
            .upsert(fallbackJson, onConflict: 'user_id')
            .select()
            .single()
            .timeout(const Duration(seconds: 5));
        
        final returnedProfile = CoachProfile.fromJson(res);
        return returnedProfile.copyWith(salaryDay: profile.salaryDay);
      }
      rethrow;
    }
  }

  // ── Database CRUD for coach_manual_savings ───────────────────────────────

  static Future<List<CoachManualSaving>> fetchManualSavings(String goalId) async {
    try {
      final res = await _client
          .from('coach_manual_savings')
          .select()
          .eq('goal_id', goalId)
          .order('date', ascending: false)
          .timeout(const Duration(seconds: 5));
      return (res as List).map((e) => CoachManualSaving.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<CoachManualSaving> addManualSaving(CoachManualSaving saving) async {
    final res = await _client
        .from('coach_manual_savings')
        .insert(saving.toJson())
        .select()
        .single()
        .timeout(const Duration(seconds: 5));
    return CoachManualSaving.fromJson(res);
  }

  static Future<void> deleteManualSaving(String id) async {
    await _client
        .from('coach_manual_savings')
        .delete()
        .eq('id', id)
        .timeout(const Duration(seconds: 5));
  }

  // ── Data Tier Classification Logic ────────────────────────────────────────

  /// Classifies the user's spending data context into:
  /// - 'actual' (Tier 1): 3+ months of transaction data exists (90+ days span)
  /// - 'partial' (Tier 2): 1 week to 3 months of data (7 to 90 days span)
  /// - 'self_reported' (Tier 3): less than 1 week of data OR no transactions
  static Future<Map<String, dynamic>> classifyDataTier(String userId) async {
    try {
      final res = await _client
          .from('transactions')
          .select('date')
          .eq('user_id', userId)
          .order('date', ascending: true)
          .timeout(const Duration(seconds: 5));

      if (res.isEmpty) {
        return {'tier': 'self_reported', 'weeks': 0};
      }

      final dates = res.map((e) => DateTime.parse(e['date'] as String)).toList();
      final oldest = dates.first;
      final newest = dates.last;
      final spanDays = newest.difference(oldest).inDays;

      if (spanDays >= 90) {
        return {'tier': 'actual', 'weeks': (spanDays / 7).floor()};
      } else if (spanDays >= 7) {
        return {'tier': 'partial', 'weeks': (spanDays / 7).floor()};
      } else {
        return {'tier': 'self_reported', 'weeks': 0};
      }
    } catch (_) {
      return {'tier': 'self_reported', 'weeks': 0};
    }
  }

  // ── Auto-Upgrade and Deletion Revert Logics ────────────────────────────────

  /// Checks if a self_reported user can be upgraded to actual/partial spending data.
  /// If yes, flips upgraded_to_actual = true, and updates the goal's data_source.
  /// Returns true if an upgrade occurred.
  static Future<bool> checkAutoUpgrade(
    String userId,
    CoachProfile? profile,
    CoachGoal? goal,
  ) async {
    if (profile == null || profile.upgradedToActual) return false;

    final classification = await classifyDataTier(userId);
    final tier = classification['tier'] as String;

    if (tier == 'actual' || (tier == 'partial' && classification['weeks'] as int >= 4)) {
      // Flip profile flag
      final updatedProfile = profile.copyWith(upgradedToActual: true);
      await saveProfile(updatedProfile);

      // Update goal source
      if (goal != null) {
        final updatedGoal = goal.copyWith(dataSource: 'actual');
        await updateGoal(updatedGoal);
      }
      return true;
    }
    return false;
  }

  /// Edge Case: When a user deletes all transactions, reverts upgraded_to_actual
  /// to false and goal data_source to 'self_reported'.
  /// Returns true if a reversion occurred.
  static Future<bool> checkTransactionDeletionRevert(
    String userId,
    CoachProfile? profile,
    CoachGoal? goal,
  ) async {
    if (profile == null || !profile.upgradedToActual) return false;

    try {
      final res = await _client
          .from('transactions')
          .select('id')
          .eq('user_id', userId)
          .limit(1)
          .timeout(const Duration(seconds: 5));

      if (res.isEmpty) {
        // All transactions deleted! Revert profile
        final revertedProfile = profile.copyWith(upgradedToActual: false);
        await saveProfile(revertedProfile);

        // Revert goal datasource
        if (goal != null) {
          final revertedGoal = goal.copyWith(dataSource: 'self_reported');
          await updateGoal(revertedGoal);
        }
        return true;
      }
    } catch (_) {}
    return false;
  }

  // ── Timezone-Aware Streak Check Logic ──────────────────────────────────────

  /// Checks the user's savings streak and updates it if starting a new week.
  /// Returns the updated goal if updated, or null if no update was performed.
  static Future<CoachGoal?> evaluateSavingsStreak(
    String userId,
    CoachGoal goal,
    double monthlyIncome,
  ) async {
    // 1. Idempotency Guard: Find start of this week in user local timezone
    final nowLocal = tz.TZDateTime.now(tz.local);
    final daysSinceMonday = nowLocal.weekday - 1;
    final startOfThisWeek = tz.TZDateTime(
      tz.local,
      nowLocal.year,
      nowLocal.month,
      nowLocal.day,
    ).subtract(Duration(days: daysSinceMonday));

    // If checked this week, exit idempotently
    if (goal.lastStreakCheckedAt != null) {
      final checkedLocal = tz.TZDateTime.from(goal.lastStreakCheckedAt!, tz.local);
      if (checkedLocal.isAfter(startOfThisWeek)) {
        return null;
      }
    }

    // 2. Define the last week's boundary
    final startOfLastWeek = startOfThisWeek.subtract(const Duration(days: 7));
    final endOfLastWeek = startOfThisWeek.subtract(const Duration(microseconds: 1));

    // 3. Query actual expenses in last week range
    double totalExpenses = 0.0;
    try {
      final res = await _client
          .from('transactions')
          .select('amount, category')
          .eq('user_id', userId)
          .gte('date', '${startOfLastWeek.year}-${_p(startOfLastWeek.month)}-${_p(startOfLastWeek.day)}')
          .lte('date', '${endOfLastWeek.year}-${_p(endOfLastWeek.month)}-${_p(endOfLastWeek.day)}')
          .timeout(const Duration(seconds: 5));

      for (final item in res) {
        final cat = item['category'] as String?;
        if (cat != 'income') {
          totalExpenses += (item['amount'] as num).toDouble();
        }
      }
    } catch (_) {}

    // 4. Calculate actual savings in last week
    // Prorate monthly income into a weekly baseline
    final weeklyIncomeBaseline = monthlyIncome / 4.0;
    final weeklySavings = weeklyIncomeBaseline - totalExpenses;

    // Weekly savings target is a fourth of the monthly target
    final weeklySavingsTarget = (goal.monthlySavingsTarget ?? 0.0) / 4.0;

    // 5. Evaluate and update streak
    bool savedEnough = weeklySavings >= weeklySavingsTarget && weeklySavingsTarget > 0;
    int newStreak = savedEnough ? goal.currentStreak + 1 : 0;

    final updatedGoal = goal.copyWith(
      currentStreak: newStreak,
      lastStreakCheckedAt: DateTime.now().toUtc(),
    );

    await updateGoal(updatedGoal);
    return updatedGoal;
  }

  static Future<Map<String, dynamic>> buildWeeklySpendingContext(
      String userId) async {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));
    final weekStartMidnight = DateTime(
        weekStart.year, weekStart.month, weekStart.day);

    // Fetch this week's transactions
    final response = await _client
        .from('transactions')
        .select('amount, category, merchant, created_at')
        .eq('user_id', userId)
        .gte('created_at', weekStartMidnight.toIso8601String())
        .timeout(const Duration(seconds: 5));

    // Fetch last month's category averages for comparison
    final monthAgo = now.subtract(const Duration(days: 30));
    final lastMonthResponse = await _client
        .from('transactions')
        .select('amount, category')
        .eq('user_id', userId)
        .gte('created_at', monthAgo.toIso8601String())
        .lt('created_at', weekStartMidnight.toIso8601String())
        .timeout(const Duration(seconds: 5));

    // Aggregate this week by category + merchant
    final Map<String, Map<String, dynamic>> spending = {};

    for (final tx in response as List) {
      final category = (tx['category'] as String?) ?? 'Other';
      final merchant = (tx['merchant'] as String?) ?? 'Unknown';
      final amount = (tx['amount'] as num).toDouble();

      spending.putIfAbsent(category, () => {
        'total': 0.0,
        'transactions': <Map<String, dynamic>>[],
        'last_4wk_weekly_average': 0.0,
      });

      spending[category]!['total'] =
          (spending[category]!['total'] as double) + amount;

      // Find or create merchant entry
      final txList = spending[category]!['transactions']
          as List<Map<String, dynamic>>;
      final existing = txList.where(
          (t) => t['merchant'] == merchant).toList();

      if (existing.isEmpty) {
        txList.add({
          'merchant': merchant,
          'amount': amount,
          'count': 1,
        });
      } else {
        existing[0]['amount'] =
            (existing[0]['amount'] as double) + amount;
        existing[0]['count'] =
            (existing[0]['count'] as int) + 1;
      }
    }

    // Compute last 4-week weekly average per category
    final Map<String, double> lastMonthTotals = {};
    for (final tx in lastMonthResponse as List) {
      final category = (tx['category'] as String?) ?? 'Other';
      final amount = (tx['amount'] as num).toDouble();
      lastMonthTotals[category] =
          (lastMonthTotals[category] ?? 0.0) + amount;
    }

    for (final category in spending.keys) {
      spending[category]!['last_4wk_weekly_average'] =
          ((lastMonthTotals[category] ?? 0.0) / 4)
              .roundToDouble();
    }

    // Remove categories with no merchant data (empty weeks)
    spending.removeWhere(
        (_, v) => (v['transactions'] as List).isEmpty);

    return spending;
  }
}
