import '../models/allocation.dart';
import '../models/group.dart';
import '../models/split_expense.dart';
import '../models/split_member.dart';
import 'split_service.dart';
import 'supabase_service.dart';

class GroupService {
  GroupService._();

  // ─── Fetch Groups ─────────────────────────────────────────────────────────
  static Future<List<Group>> fetchGroups() async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) return [];
    try {
      final res = await SupabaseService.client
          .from('groups')
          .select()
          .eq('created_by_user_id', userId)
          .order('created_at', ascending: false);
      return (res as List).map((g) => Group.fromMap(g)).toList();
    } catch (_) {
      return [];
    }
  }

  // ─── Create Group ─────────────────────────────────────────────────────────
  static Future<Group> createGroup({
    required String name,
    String? description,
    String? emoji,
    required List<SplitMember> members,
  }) async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId == null) throw Exception('User not authenticated');

    final group = Group(
      name: name,
      description: description,
      emoji: emoji,
      members: members,
      createdByUserId: userId,
    );

    await SupabaseService.client.from('groups').insert(group.toMap());
    return group;
  }

  // ─── Update Group ─────────────────────────────────────────────────────────
  static Future<void> updateGroup(Group group) async {
    await SupabaseService.client
        .from('groups')
        .update(group.toMap())
        .eq('id', group.id);
  }

  // ─── Delete Group ─────────────────────────────────────────────────────────
  static Future<void> deleteGroup(String id) async {
    await SupabaseService.client.from('groups').delete().eq('id', id);
  }

  // ─── Fetch Group Expenses ──────────────────────────────────────────────────
  static Future<List<SplitExpense>> fetchGroupExpenses(String groupId) async {
    try {
      final res = await SupabaseService.client
          .from('group_expenses')
          .select()
          .eq('group_id', groupId)
          .order('created_at', ascending: false);
      return (res as List).map((e) => SplitExpense.fromMap(e)).toList();
    } catch (_) {
      return [];
    }
  }

  // ─── Add Group Expense ─────────────────────────────────────────────────────
  static Future<SplitExpense> addGroupExpense({
    required String groupId,
    required String title,
    required double totalAmount,
    required String paidByMemberId,
    required List<SplitMember> members,
    Map<String, double>? customShares,
  }) async {
    final Map<String, double> shares = {};
    final Map<String, bool> settlementStatus = {};

    if (customShares != null && customShares.isNotEmpty) {
      shares.addAll(customShares);
    } else {
      final parts = Allocation.equal(
        (totalAmount * 100).round(),
        members.map((m) => m.id).toList(),
      );
      for (final entry in parts.entries) {
        shares[entry.key] = entry.value / 100;
      }
    }

    for (final member in members) {
      settlementStatus[member.id] = member.id == paidByMemberId;
    }

    final expense = SplitExpense(
      title: title,
      totalAmount: totalAmount,
      paidByMemberId: paidByMemberId,
      date: DateTime.now(),
      shares: shares,
      settlementStatus: settlementStatus,
      status: SplitStatus.pending,
    );

    final Map<String, dynamic> data = expense.toMap();
    data['group_id'] = groupId;

    await SupabaseService.client.from('group_expenses').insert(data);
    return expense;
  }

  // ─── Launch UPI Payment Only (No DB update) ─────────────────────────────────
  static Future<void> launchUPIOnly({
    required String groupId,
    required SplitExpense expense,
    required SplitMember member,
  }) async {
    final res = await SupabaseService.client
        .from('groups')
        .select('members')
        .eq('id', groupId)
        .single();

    final membersList = (res['members'] as List)
        .map((m) => SplitMember.fromMap(m as Map<String, dynamic>))
        .toList();

    final creditor = membersList.firstWhere(
      (m) => m.id == expense.paidByMemberId,
      orElse: () => throw Exception('Creditor not found in group'),
    );

    if (creditor.upiId != null && creditor.upiId!.isNotEmpty) {
      final amount = expense.shares[member.id] ?? 0.0;
      await SplitService.launchUPIPayment(
        upiId: creditor.upiId!,
        payeeName: creditor.name,
        amount: amount,
        transactionNote: 'Settling ${expense.title}',
      );
    }
  }

  // ─── Settle Member ─────────────────────────────────────────────────────────
  static Future<void> settleMember({
    required String groupId,
    required SplitExpense expense,
    required SplitMember member,
    bool launchUpi = true,
  }) async {
    if (launchUpi) {
      final res = await SupabaseService.client
          .from('groups')
          .select('members')
          .eq('id', groupId)
          .single();

      final membersList = (res['members'] as List)
          .map((m) => SplitMember.fromMap(m as Map<String, dynamic>))
          .toList();

      final creditor = membersList.firstWhere(
        (m) => m.id == expense.paidByMemberId,
        orElse: () => throw Exception('Creditor not found in group'),
      );

      if (creditor.upiId != null) {
        final amount = expense.shares[member.id] ?? 0.0;
        await SplitService.launchUPIPayment(
          upiId: creditor.upiId!,
          payeeName: creditor.name,
          amount: amount,
          transactionNote: 'Settling ${expense.title}',
        );
      }
    }

    final updatedSettlementStatus = Map<String, bool>.from(
      expense.settlementStatus,
    );
    updatedSettlementStatus[member.id] = true;

    final allSettled = updatedSettlementStatus.values.every((v) => v == true);
    final anySettled = updatedSettlementStatus.values.any((v) => v == true);

    SplitStatus newStatus = SplitStatus.pending;
    if (allSettled) {
      newStatus = SplitStatus.settled;
    } else if (anySettled) {
      newStatus = SplitStatus.partiallyPaid;
    }

    await SupabaseService.client
        .from('group_expenses')
        .update({
          'settlement_status': updatedSettlementStatus,
          'status': newStatus.name,
        })
        .eq('id', expense.id);
  }

  // ─── Settle Net Debt (preferred approach) ─────────────────────────────────
  /// Pair only debts that can be closed against actual shares.
  static List<DebtSummary> directDebts(
    List<SplitExpense> expenses,
    List<SplitMember> members,
  ) {
    final net = <(String, String), int>{};
    for (final e in expenses) {
      for (final entry in e.shares.entries) {
        final a = entry.key, b = e.paidByMemberId;
        if (a == b || e.settlementStatus[a] != false) continue;
        final forward = a.compareTo(b) < 0;
        final key = forward ? (a, b) : (b, a);
        net[key] =
            (net[key] ?? 0) + (entry.value * 100).round() * (forward ? 1 : -1);
      }
    }
    return [
      for (final entry in net.entries)
        if (entry.value != 0)
          DebtSummary(
            fromMemberId: entry.value > 0 ? entry.key.$1 : entry.key.$2,
            toMemberId: entry.value > 0 ? entry.key.$2 : entry.key.$1,
            amount: entry.value.abs() / 100,
            members: members,
          ),
    ];
  }

  static Future<void> settleNetDebt({
    required String groupId,
    required String fromMemberId, // debtor
    required String toMemberId, // creditor / recipient
    required double netAmount,
    required List<SplitExpense> allExpenses,
    required List<SplitMember> members,
    bool launchUpi = true,
  }) async {
    final creditor = members.firstWhere(
      (m) => m.id == toMemberId,
      orElse: () => throw Exception('Creditor not found in group'),
    );

    // Step 1: Launch UPI payment if creditor has UPI ID
    if (launchUpi && creditor.upiId != null && creditor.upiId!.isNotEmpty) {
      await SplitService.launchUPIPayment(
        upiId: creditor.upiId!,
        payeeName: creditor.name,
        amount: netAmount,
        transactionNote: 'Settling group expenses',
      );
    }

    if (launchUpi) return;
    await SupabaseService.client.rpc(
      'confirm_group_settlement',
      params: {
        'target_group': groupId,
        'debtor': fromMemberId,
        'creditor': toMemberId,
        'expected_paise': (netAmount * 100).round(),
      },
    );
  }

  // ─── Update Group Details (name, emoji, members / UPI IDs) ─────────────────
  static Future<void> updateGroupDetails(Group group) async {
    await SupabaseService.client
        .from('groups')
        .update(group.toMap())
        .eq('id', group.id);
  }

  // ─── Delete Group Expense ──────────────────────────────────────────────────
  static Future<void> deleteGroupExpense(String expenseId) async {
    await SupabaseService.client
        .from('group_expenses')
        .delete()
        .eq('id', expenseId);
  }

  // ─── Calculate Balances ────────────────────────────────────────────────────
  static Map<String, double> calculateBalances({
    required List<SplitMember> members,
    required List<SplitExpense> expenses,
  }) {
    final Map<String, double> balances = {};
    for (final member in members) {
      balances[member.id] = 0.0;
    }

    for (final expense in expenses) {
      final payerId = expense.paidByMemberId;
      for (final entry in expense.shares.entries) {
        final memberId = entry.key;
        final share = entry.value;

        if (memberId != payerId) {
          final isSettled = expense.settlementStatus[memberId] ?? false;
          if (!isSettled) {
            balances[memberId] = (balances[memberId] ?? 0.0) - share;
            balances[payerId] = (balances[payerId] ?? 0.0) + share;
          }
        }
      }
    }

    return balances;
  }

  // ─── Simplify Debts ────────────────────────────────────────────────────────
  static List<DebtSummary> simplifyDebts({
    required List<SplitMember> members,
    required Map<String, double> balances,
  }) {
    final List<MapEntry<String, double>> debtors = [];
    final List<MapEntry<String, double>> creditors = [];

    balances.forEach((memberId, balance) {
      if (balance < -0.01) {
        debtors.add(MapEntry(memberId, balance));
      } else if (balance > 0.01) {
        creditors.add(MapEntry(memberId, balance));
      }
    });

    debtors.sort((a, b) => a.value.compareTo(b.value));
    creditors.sort((a, b) => b.value.compareTo(a.value));

    final List<DebtSummary> result = [];
    int dIdx = 0;
    int cIdx = 0;

    final List<double> dValues = debtors.map((e) => e.value).toList();
    final List<double> cValues = creditors.map((e) => e.value).toList();

    while (dIdx < debtors.length && cIdx < creditors.length) {
      final debtorId = debtors[dIdx].key;
      final creditorId = creditors[cIdx].key;

      final double oweAmount = -dValues[dIdx];
      final double creditAmount = cValues[cIdx];

      final double settledAmount = oweAmount < creditAmount
          ? oweAmount
          : creditAmount;

      result.add(
        DebtSummary(
          fromMemberId: debtorId,
          toMemberId: creditorId,
          amount: settledAmount,
          members: members,
        ),
      );

      dValues[dIdx] += settledAmount;
      cValues[cIdx] -= settledAmount;

      if (dValues[dIdx].abs() < 0.01) {
        dIdx++;
      }
      if (cValues[cIdx].abs() < 0.01) {
        cIdx++;
      }
    }

    return result;
  }

  static Future<void> markSettlementPaid(
    String expenseId,
    String memberId,
  ) async {
    try {
      final res = await SupabaseService.client
          .from('group_expenses')
          .select('settlement_status')
          .eq('id', expenseId)
          .single();

      final updatedStatus = Map<String, bool>.from(
        res['settlement_status'] as Map? ?? {},
      );
      updatedStatus[memberId] = true;

      final allSettled = updatedStatus.values.every((v) => v == true);
      final anySettled = updatedStatus.values.any((v) => v == true);

      SplitStatus newStatus = SplitStatus.pending;
      if (allSettled) {
        newStatus = SplitStatus.settled;
      } else if (anySettled) {
        newStatus = SplitStatus.partiallyPaid;
      }

      await SupabaseService.client
          .from('group_expenses')
          .update({
            'settlement_status': updatedStatus,
            'status': newStatus.name,
          })
          .eq('id', expenseId);
    } catch (e) {
      rethrow;
    }
  }
}

// ─── Debt Summary ──────────────────────────────────────────────────────────
class DebtSummary {
  final String fromMemberId;
  final String toMemberId;
  final double amount;
  final List<SplitMember> members;

  const DebtSummary({
    required this.fromMemberId,
    required this.toMemberId,
    required this.amount,
    required this.members,
  });

  String get fromName => members
      .firstWhere(
        (m) => m.id == fromMemberId,
        orElse: () => SplitMember(name: "Former member"),
      )
      .name;
  String get toName => members
      .firstWhere(
        (m) => m.id == toMemberId,
        orElse: () => SplitMember(name: "Former member"),
      )
      .name;
}
