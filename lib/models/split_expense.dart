// ── filename: lib/models/split_expense.dart ──
import 'package:uuid/uuid.dart';

enum SplitStatus { pending, partiallyPaid, settled }

class SplitExpense {
  final String id;
  final String title;
  final double totalAmount;
  final String paidByMemberId;
  final DateTime date;
  final Map<String, double> shares; // memberId -> amount
  final Map<String, bool> settlementStatus; // memberId -> isSettled
  final SplitStatus status;

  SplitExpense({
    String? id,
    required this.title,
    required this.totalAmount,
    required this.paidByMemberId,
    required this.date,
    required this.shares,
    required this.settlementStatus,
    this.status = SplitStatus.pending,
  }) : id = id ?? const Uuid().v4();

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'total_amount': totalAmount,
      'paid_by_member_id': paidByMemberId,
      'date': date.toIso8601String(),
      'shares': shares,
      'settlement_status': settlementStatus,
      'status': status.name,
    };
  }

  static SplitStatus _parseStatus(dynamic statusVal) {
    if (statusVal == null) return SplitStatus.pending;
    if (statusVal is int) {
      if (statusVal >= 0 && statusVal < SplitStatus.values.length) {
        return SplitStatus.values[statusVal];
      }
      return SplitStatus.pending;
    }
    final statusStr = statusVal.toString().toLowerCase().replaceAll('_', '');
    if (statusStr == '0' || statusStr == 'pending') return SplitStatus.pending;
    if (statusStr == '1' || statusStr == 'partiallypaid') return SplitStatus.partiallyPaid;
    if (statusStr == '2' || statusStr == 'settled') return SplitStatus.settled;

    try {
      return SplitStatus.values.firstWhere(
        (e) => e.name.toLowerCase().replaceAll('_', '') == statusStr,
        orElse: () => SplitStatus.pending,
      );
    } catch (_) {
      return SplitStatus.pending;
    }
  }

  factory SplitExpense.fromMap(Map<String, dynamic> map) {
    // Robustly convert keys/values to double
    final rawShares = map['shares'] as Map? ?? {};
    final parsedShares = <String, double>{};
    rawShares.forEach((k, v) {
      parsedShares[k.toString()] = (v as num).toDouble();
    });

    final rawSettlement = map['settlement_status'] as Map? ?? {};
    final parsedSettlement = <String, bool>{};
    rawSettlement.forEach((k, v) {
      parsedSettlement[k.toString()] = v == true;
    });

    return SplitExpense(
      id: map['id'],
      title: map['title'],
      totalAmount: (map['total_amount'] as num).toDouble(),
      paidByMemberId: map['paid_by_member_id'],
      date: DateTime.parse(map['date']),
      shares: parsedShares,
      settlementStatus: parsedSettlement,
      status: _parseStatus(map['status']),
    );
  }
}
