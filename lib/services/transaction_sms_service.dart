import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../models/expense.dart';
import 'notification_parser_service.dart';

class TransactionMessage {
  const TransactionMessage({
    required this.payment,
    required this.date,
    required this.eventId,
    required this.referenceKey,
  });

  final ParsedTransaction payment;
  final DateTime date;
  final String eventId;
  final String? referenceKey;

  bool get isBankDebit =>
      payment.confident &&
      referenceKey != null &&
      payment.merchant != 'Unknown' &&
      RegExp(
        r'\b(debited|spent|withdrawn|deducted)\b',
        caseSensitive: false,
      ).hasMatch(payment.rawText);

  bool resembles(TransactionMessage other) {
    // Two different bank references identify separate purchases.
    if (referenceKey != null && other.referenceKey != null) {
      return referenceKey == other.referenceKey;
    }
    return (payment.amount * 100).round() ==
            (other.payment.amount * 100).round() &&
        date.difference(other.date).abs() <= const Duration(minutes: 5);
  }

  static final _paymentReference = RegExp(
    r'\b(?:upi(?:\s+(?:ref(?:erence)?|rrn|utr|txn(?:\s+id)?))|rrn|utr)\s*(?:no\.?|number|id)?\s*[:#-]?\s*(\d{12})\b',
    caseSensitive: false,
  );

  static TransactionMessage? parse({
    required String body,
    required DateTime date,
    String? inboxId,
  }) {
    final payment = NotificationParserService.parse(
      title: '',
      body: body,
      packageName: 'com.android.mms',
    );
    if (payment == null ||
        payment.isIncome ||
        !payment.amount.isFinite ||
        payment.amount >= 1000000000) {
      return null;
    }

    // Keep a digest for re-imports. Message text stays out of the ledger.
    final normalized = body
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
    return TransactionMessage(
      payment: payment,
      date: date,
      eventId:
          'sms:${_digest('${inboxId ?? 'paste'}|${date.millisecondsSinceEpoch}|$normalized')}',
      referenceKey: referenceFor(body),
    );
  }

  static String? referenceFor(String text) {
    final reference = _paymentReference.firstMatch(text)?.group(1);
    return reference == null ? null : _digest('upi:$reference');
  }

  static String _digest(String input) =>
      sha256.convert(utf8.encode(input)).toString();

  static bool matchesNearby(Expense existing, Expense candidate) {
    if (existing.category.name == 'income' ||
        (existing.grossAmount * 100).round() !=
            (candidate.amount * 100).round()) {
      return false;
    }
    final local = existing.date.toLocal();
    final incoming = candidate.date.toLocal();
    if (!existing.hasTime &&
        local.year == incoming.year &&
        local.month == incoming.month &&
        local.day == incoming.day)
      return true;
    final gap = local.difference(incoming).abs();
    if (gap > const Duration(minutes: 5)) {
      // A delayed SMS may arrive after the app alert. Keep it for review.
      return gap <= const Duration(hours: 1) &&
          (existing.source != ExpenseSource.manual &&
              candidate.source != ExpenseSource.manual);
    }
    // Bank alerts and UPI apps often use unrelated names for one payee.
    if (candidate.source != ExpenseSource.manual ||
        existing.source != ExpenseSource.manual)
      return true;
    final existingMerchant = _merchantKey(existing.merchant ?? existing.title);
    final candidateMerchant = _merchantKey(
      candidate.merchant ?? candidate.title,
    );
    return existingMerchant.isNotEmpty &&
        existingMerchant != 'unknown' &&
        existingMerchant == candidateMerchant;
  }

  static String _merchantKey(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[\s.,_-]+'), '');
}

class TransactionSmsInbox {
  static const _platform = MethodChannel(
    'com.expenseai.expense_tracker/notifications',
  );

  static Future<bool> request() async =>
      await _platform.invokeMethod<bool>('requestSmsAccess') == true;
  static Future<({List<TransactionMessage> messages, bool limitReached})?>
  scan({int? since}) async {
    final granted = await _platform.invokeMethod<bool>(
      since == null ? 'requestSmsAccess' : 'hasSmsAccess',
    );
    if (granted != true) return null;
    final response = await _platform.invokeMapMethod<String, dynamic>(
      'scanTransactionSms',
      since == null ? null : {'since': since},
    );
    if (response == null) throw StateError('SMS scan returned no result.');
    final messages = <TransactionMessage>[];
    for (final row in response['messages'] as List) {
      if (since != null && (row['date'] as int) < since) continue;
      final message = TransactionMessage.parse(
        body: row['body'] as String,
        date: DateTime.fromMillisecondsSinceEpoch(row['date'] as int),
        inboxId: row['id'] as String,
      );
      if (message != null) messages.add(message);
    }
    return (messages: messages, limitReached: response['limitReached'] == true);
  }
}
