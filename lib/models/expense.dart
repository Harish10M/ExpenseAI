import 'allocation.dart';
import 'category.dart';

enum ExpenseSource { manual, notification, receipt, sms }

enum ExpenseReviewStatus { confirmed, needsReview }

/// Expense data model
class Expense {
  final int revision;
  final String id;
  final String title;
  final double grossAmount;
  final Allocation? allocation;
  int get grossPaise => (grossAmount * 100).round();
  double get amount =>
      allocation == null ? grossAmount : allocation!.personal(grossPaise) / 100;
  final ExpenseCategory category;
  final DateTime date;
  final bool hasTime;
  final String? notes;
  final DateTime createdAt;
  final ExpenseSource source;
  final ExpenseReviewStatus reviewStatus;

  /// Merchant name extracted from auto-detected notifications.
  /// Null for manually entered expenses.
  final String? merchant;

  /// Non-null when a custom category (not from ExpenseCategory enum) is used.
  /// [category] will be [ExpenseCategory.other] in that case.
  final String? customCategoryId;

  Expense({
    this.revision = 0,
    required this.id,
    required this.title,
    required double amount,
    this.allocation,
    required this.category,
    required this.date,
    this.hasTime = true,
    this.notes,
    DateTime? createdAt,
    this.merchant,
    this.customCategoryId,
    this.source = ExpenseSource.manual,
    this.reviewStatus = ExpenseReviewStatus.confirmed,
  }) : grossAmount = amount,
       createdAt = createdAt ?? DateTime.now() {
    if (allocation != null && category == ExpenseCategory.income)
      throw ArgumentError('Cannot split income');
    allocation?.validate(grossPaise);
  }

  factory Expense.fromJson(Map<String, dynamic> json) {
    final day = json['date'] as String;
    final clock = json['expense_time'] as String?;
    final date = day.length == 10 && clock != null ? '${day}T$clock' : day;
    return Expense(
      allocation: json['allocation'] == null
          ? null
          : Allocation.fromJson(json['allocation'] as Map),
      revision: (json['revision'] as num?)?.toInt() ?? 0,
      id: json['id'] as String,
      title: json['title'] as String,
      amount: (json['amount'] as num).toDouble(),
      category: ExpenseCategory.fromString(json['category'] as String),
      date: DateTime.parse(date),
      hasTime: date.length > 10,
      notes: json['notes'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : null,
      merchant: json['merchant'] as String?,
      customCategoryId: json['custom_category_id'] as String?,
      source: _sourceFromJson(json),
      reviewStatus: _reviewStatusFromJson(json),
    );
  }

  static ExpenseSource _sourceFromJson(Map<String, dynamic> json) {
    final value = json['source'] as String?;
    if (value != null) {
      return ExpenseSource.values.firstWhere(
        (source) => source.name == value,
        orElse: () => ExpenseSource.manual,
      );
    }
    return json['notes'] == 'Auto-detected from notification'
        ? ExpenseSource.notification
        : ExpenseSource.manual;
  }

  static ExpenseReviewStatus _reviewStatusFromJson(Map<String, dynamic> json) {
    final value = json['review_status'] as String?;
    if (value == null) {
      final isUncertainNotification =
          _sourceFromJson(json) == ExpenseSource.notification &&
          ((json['merchant'] as String?)?.toLowerCase() == 'unknown' ||
              json['category'] == ExpenseCategory.other.name);
      return isUncertainNotification
          ? ExpenseReviewStatus.needsReview
          : ExpenseReviewStatus.confirmed;
    }
    return ExpenseReviewStatus.values.firstWhere(
      (status) => status.name == value,
      orElse: () => ExpenseReviewStatus.confirmed,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'revision': revision,
      'id': id,
      'title': title,
      'amount': grossAmount,
      'allocation': allocation?.toJson(),
      'category': category.name,
      'date': hasTime
          ? date.toIso8601String()
          : date.toIso8601String().substring(0, 10),
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
      'merchant': merchant,
      'custom_category_id': customCategoryId,
      'source': source.name,
      'review_status': reviewStatus.name,
    };
  }

  Expense copyWith({
    String? id,
    String? title,
    double? amount,
    Allocation? allocation,
    bool clearAllocation = false,
    ExpenseCategory? category,
    DateTime? date,
    bool? hasTime,
    String? notes,
    String? merchant,
    String? customCategoryId,
    bool clearCustomCategory = false,
    ExpenseSource? source,
    ExpenseReviewStatus? reviewStatus,
  }) {
    return Expense(
      revision: revision,
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? grossAmount,
      allocation: clearAllocation ? null : allocation ?? this.allocation,
      category: category ?? this.category,
      date: date ?? this.date,
      hasTime: hasTime ?? (date != null || this.hasTime),
      notes: notes ?? this.notes,
      createdAt: createdAt,
      merchant: merchant ?? this.merchant,
      customCategoryId: clearCustomCategory
          ? null
          : (customCategoryId ?? this.customCategoryId),
      source: source ?? this.source,
      reviewStatus: reviewStatus ?? this.reviewStatus,
    );
  }

  @override
  String toString() =>
      'Expense(id: $id, title: $title, amount: $amount, category: ${category.name})';
}
