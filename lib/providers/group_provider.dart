import '../models/allocation.dart';
// ── filename: lib/providers/group_provider.dart ──
import 'package:flutter/material.dart';
import '../models/group.dart';
import '../models/split_expense.dart';
import '../models/split_member.dart';
import '../services/group_service.dart';

class GroupProvider extends ChangeNotifier {
  List<Group> _groups = [];
  // expenses cached per group id
  final Map<String, List<SplitExpense>> _expensesByGroup = {};
  bool _isLoading = false;
  String? _error;

  List<Group> get groups => _groups;
  bool get isLoading => _isLoading;
  String? get error => _error;

  List<SplitExpense> expensesForGroup(String groupId) =>
      _expensesByGroup[groupId] ?? [];

  void reset() {
    _groups = [];
    _expensesByGroup.clear();
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  // ─── Groups ───────────────────────────────────────────────────────────────

  Future<void> loadGroups() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _groups = await GroupService.fetchGroups();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<Group?> createGroup({
    required String name,
    String? description,
    String? emoji,
    required List<SplitMember> members,
  }) async {
    final tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';
    final tempGroup = Group(
      id: tempId,
      name: name,
      description: description,
      emoji: emoji,
      createdByUserId: '', // Handled by backend
      members: members,
    );

    // Optimistic Update
    _groups.insert(0, tempGroup);
    notifyListeners();

    try {
      final group = await GroupService.createGroup(
        name: name,
        description: description,
        emoji: emoji,
        members: members,
      );
      // Replace temporary group with persisted group
      final idx = _groups.indexWhere((g) => g.id == tempId);
      if (idx != -1) {
        _groups[idx] = group;
      } else {
        _groups.insert(0, group);
      }
      notifyListeners();
      return group;
    } catch (e) {
      // Revert on failure
      _groups.removeWhere((g) => g.id == tempId);
      _error = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<void> deleteGroup(String groupId) async {
    final deletedIndex = _groups.indexWhere((g) => g.id == groupId);
    if (deletedIndex == -1) return;
    final deletedGroup = _groups[deletedIndex];
    final deletedGroupExpenses = _expensesByGroup[groupId];

    // Optimistic Update
    _groups.removeAt(deletedIndex);
    _expensesByGroup.remove(groupId);
    notifyListeners();

    try {
      await GroupService.deleteGroup(groupId);
    } catch (e) {
      // Revert on failure
      _groups.insert(deletedIndex, deletedGroup);
      if (deletedGroupExpenses != null) {
        _expensesByGroup[groupId] = deletedGroupExpenses;
      }
      _error = e.toString();
      notifyListeners();
    }
  }

  // ─── Group Expenses ───────────────────────────────────────────────────────

  Future<void> loadExpenses(String groupId) async {
    _isLoading = true;
    notifyListeners();

    try {
      _expensesByGroup[groupId] = await GroupService.fetchGroupExpenses(
        groupId,
      );
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> addExpense({
    required String groupId,
    required String title,
    required double totalAmount,
    required String paidByMemberId,
    required List<SplitMember> members,
    Map<String, double>? customShares,
  }) async {
    final sharesMap = <String, double>{};
    if (customShares != null && customShares.isNotEmpty) {
      sharesMap.addAll(customShares);
    } else {
      final parts = Allocation.equal(
        (totalAmount * 100).round(),
        members.map((m) => m.id).toList(),
      );
      for (final entry in parts.entries) {
        sharesMap[entry.key] = entry.value / 100;
      }
    }

    final settlementMap = <String, bool>{};
    for (final m in members) {
      settlementMap[m.id] = (m.id == paidByMemberId);
    }

    final tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';
    final tempExpense = SplitExpense(
      id: tempId,
      title: title,
      totalAmount: totalAmount,
      paidByMemberId: paidByMemberId,
      date: DateTime.now(),
      shares: sharesMap,
      settlementStatus: settlementMap,
      status: SplitStatus.pending,
    );

    // Optimistic Update
    _expensesByGroup.putIfAbsent(groupId, () => []);
    _expensesByGroup[groupId]!.insert(0, tempExpense);
    notifyListeners();

    try {
      final expense = await GroupService.addGroupExpense(
        groupId: groupId,
        title: title,
        totalAmount: totalAmount,
        paidByMemberId: paidByMemberId,
        members: members,
        customShares: customShares,
      );

      final list = _expensesByGroup[groupId];
      if (list != null) {
        final idx = list.indexWhere((e) => e.id == tempId);
        if (idx != -1) {
          list[idx] = expense;
        } else {
          list.insert(0, expense);
        }
      }
      notifyListeners();
    } catch (e) {
      // Revert on failure
      _expensesByGroup[groupId]?.removeWhere((e) => e.id == tempId);
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> launchUPIOnly({
    required String groupId,
    required SplitExpense expense,
    required SplitMember member,
  }) async {
    try {
      await GroupService.launchUPIOnly(
        groupId: groupId,
        expense: expense,
        member: member,
      );
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> settleMember({
    required String groupId,
    required SplitExpense expense,
    required SplitMember member,
    bool launchUpi = true,
  }) async {
    try {
      await GroupService.settleMember(
        expense: expense,
        member: member,
        groupId: groupId,
        launchUpi: launchUpi,
      );
      // Refresh expenses for this group
      await loadExpenses(groupId);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<bool> settleNetDebt({
    required String groupId,
    required String fromMemberId,
    required String toMemberId,
    required double netAmount,
    required List<SplitMember> members,
    bool launchUpi = true,
  }) async {
    try {
      final allExpenses = expensesForGroup(groupId);
      await GroupService.settleNetDebt(
        groupId: groupId,
        fromMemberId: fromMemberId,
        toMemberId: toMemberId,
        netAmount: netAmount,
        allExpenses: allExpenses,
        members: members,
        launchUpi: launchUpi,
      );
      if (!launchUpi) await loadExpenses(groupId);
      return true;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<void> updateGroup({
    required String groupId,
    required String name,
    String? description,
    required String emoji,
    required List<SplitMember> members,
  }) async {
    try {
      final index = _groups.indexWhere((g) => g.id == groupId);
      if (index != -1) {
        final existingGroup = _groups[index];
        final updatedGroup = existingGroup.copyWith(
          name: name,
          description: description,
          emoji: emoji,
          members: members,
        );
        await GroupService.updateGroupDetails(updatedGroup);
        _groups[index] = updatedGroup;
        notifyListeners();
      }
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> deleteExpense({
    required String groupId,
    required String expenseId,
  }) async {
    final list = _expensesByGroup[groupId];
    if (list == null) return;

    final deletedIndex = list.indexWhere((e) => e.id == expenseId);
    if (deletedIndex == -1) return;
    final deletedExpense = list[deletedIndex];

    // Optimistic Update
    list.removeAt(deletedIndex);
    notifyListeners();

    try {
      await GroupService.deleteGroupExpense(expenseId);
    } catch (e) {
      // Revert on failure
      list.insert(deletedIndex, deletedExpense);
      _error = e.toString();
      notifyListeners();
    }
  }

  // ─── Balances ─────────────────────────────────────────────────────────────

  Map<String, double> balancesForGroup(String groupId) {
    final group = _groups.firstWhere(
      (g) => g.id == groupId,
      orElse: () => Group(name: '', createdByUserId: '', members: []),
    );
    return GroupService.calculateBalances(
      members: group.members,
      expenses: expensesForGroup(groupId),
    );
  }

  List<DebtSummary> debtSummaryForGroup(String groupId) {
    final group = _groups.firstWhere(
      (g) => g.id == groupId,
      orElse: () => Group(name: '', createdByUserId: '', members: []),
    );
    return GroupService.directDebts(expensesForGroup(groupId), group.members);
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }
}
