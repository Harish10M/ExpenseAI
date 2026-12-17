import 'package:expense_tracker/providers/expense_provider.dart';
import 'package:expense_tracker/screens/transaction_sms_screen.dart';
import 'package:expense_tracker/services/transaction_sms_service.dart';
import 'package:expense_tracker/services/notification_parser_service.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final date = DateTime(2026, 12, 10, 14);
  test('app identity, payee and amount determine automatic capture', () {
    const gpay = 'com.google.android.apps.nbu.paisa.user';
    ParsedTransaction parse(
      String app, [
      String body = 'You paid ₹310 to Fuel',
    ]) => NotificationParserService.parse(
      title: '',
      body: body,
      packageName: app,
    )!;
    expect(parse(gpay).origin, gpay);
    expect(parse(gpay).confident, isTrue);
    expect(parse('com.google.android.gm').confident, isFalse);
    expect(parse('fake.$gpay').confident, isFalse);
    expect(
      parse(gpay, 'You paid ₹310 to Fuel. Balance ₹550').confident,
      isFalse,
    );
    expect(parse(gpay, 'Paid ₹310').confident, isFalse);
    expect(
      parse(
        'com.google.android.apps.messaging',
        'ICICI Bank debited Rs.310 at Fuel on Monday',
      ).confident,
      isTrue,
    );
  });
  test('shipping, unpaid orders and offers are not debits', () {
    for (final body in [
      'Order shipped. At the time of delivery, check code. Price ₹310. Total ₹248.24. Payment Cash on Delivery',
      'Payment mode: COD. Amount ₹310',
      'Order out for delivery. Payment ₹310',
      'Payment of ₹310 due tomorrow',
      'Save ₹310 on your next purchase',
      'Get ₹310 cashback on payment',
      'Payment details: ₹310',
      'You paid ₹310 for a previous order. Track your shipment',
    ]) {
      expect(
        NotificationParserService.parse(
          title: '',
          body: body,
          packageName: 'com.google.android.gm',
        ),
        isNull,
        reason: body,
      );
      expect(
        TransactionMessage.parse(body: body, date: date),
        isNull,
        reason: body,
      );
    }
    for (final body in [
      'Payment of ₹310 successful',
      'You paid ₹310 to AJIO',
      'ICICI Bank: ₹310 debited at Delivery Partner',
      'ICICI Bank Ac XX debited by Rs.310 at AJIO',
      '₹310 spent on your card at AJIO',
      'Payment successful. Paid ₹310 to Zomato',
    ]) {
      expect(
        TransactionMessage.parse(body: body, date: date)?.payment.amount,
        310,
        reason: body,
      );
    }
  });
  test('GPay sent alerts and ICICI debit messages parse as expenses', () {
    for (final amount in [20, 100]) {
      final gpay = NotificationParserService.parse(
        packageName: 'com.google.android.apps.nbu.paisa.user',
        title: 'Google Pay',
        body: 'You sent ₹$amount to Fuel',
      );
      expect(gpay?.amount, amount);
      expect(gpay?.isIncome, false);
      final sms = TransactionMessage.parse(
        body: 'ICICI Bank Ac XX debited by Rs.$amount.00 at Fuel on 10-Dec',
        date: date,
      );
      expect(sms?.payment.amount, amount);
      expect(sms?.date, date);
    }
  });
  const payment =
      'INR 249.50 debited from A/c X4321 towards Corner Cafe on 10-Dec. UPI Ref 123456789012';

  test(
    'Reads a debit and hashes its payment reference for cross-source matching',
    () {
      final sms = TransactionMessage.parse(
        body: payment,
        date: date,
        inboxId: '13',
      );
      expect(sms?.payment.amount, 249.5);
      expect(sms?.payment.merchant, 'Corner Cafe');
      expect(sms?.referenceKey, isNotNull);
      expect(
        sms?.referenceKey,
        TransactionMessage.referenceFor('Paid INR 249.50, UTR: 123456789012'),
      );
      expect(sms?.eventId, isNot(contains('4321')));
    },
  );

  testWidgets('Automatic scans never prompt or include pre-opt-in payments', (
    tester,
  ) async {
    const channel = MethodChannel(
      'com.expenseai.expense_tracker/notifications',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final since = date.millisecondsSinceEpoch;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'hasSmsAccess') return true;
      expect(call.method, 'scanTransactionSms');
      expect(call.arguments['since'], since);
      return {
        'messages': [
          for (final n in [-1, 1])
            {'body': payment, 'date': since + n, 'id': '$n'},
        ],
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final result = await TransactionSmsInbox.scan(since: since);
    expect(result!.messages.single.isBankDebit, isTrue);
    expect(result.messages.single.date.millisecondsSinceEpoch, since + 1);
  });

  test('Similar SMS alerts respect references and the five minute window', () {
    final first = TransactionMessage.parse(body: payment, date: date)!;
    TransactionMessage alert(int minutes, String? reference) =>
        TransactionMessage.parse(
          body: payment.replaceFirst('UPI Ref 123456789012', reference ?? ''),
          date: date.add(Duration(minutes: minutes)),
        )!;
    expect(first.resembles(alert(5, null)), isTrue);
    expect(first.resembles(alert(6, null)), isFalse);
    expect(first.resembles(alert(1, 'UPI Ref 123456789013')), isFalse);
  });
  test('Rejects verification codes, unsuccessful debits, and credits', () {
    for (final body in [
      'OTP 312390 for a purchase of INR 1100',
      'Payment of INR 90 failed',
      'INR 500 credited from Alice',
    ]) {
      expect(TransactionMessage.parse(body: body, date: date), isNull);
    }
  });

  testWidgets('Declining access does not request inbox messages', (
    tester,
  ) async {
    const channel = MethodChannel(
      'com.expenseai.expense_tracker/notifications',
    );
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return false;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    expect(await TransactionSmsInbox.scan(), isNull);
    expect(calls, ['requestSmsAccess']);
  });
  testWidgets(
    'Inbox scan previews payments and imports only after confirmation',
    (tester) async {
      const channel = MethodChannel(
        'com.expenseai.expense_tracker/notifications',
      );
      final expenses = _SmsExpenses();
      final calls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        calls.add(call.method);
        if (call.method == 'requestSmsAccess') return true;
        return {
          'messages': [
            {'id': '13', 'date': date.millisecondsSinceEpoch, 'body': payment},
            {
              'id': '14',
              'date': date.millisecondsSinceEpoch,
              'body': payment
                  .replaceAll('Corner Cafe', 'Market')
                  .replaceAll('249.50', '310.00')
                  .replaceAll('123456789012', '123456789013'),
            },
            {
              'id': '15',
              'date': date.millisecondsSinceEpoch,
              'body': payment
                  .replaceAll('Corner Cafe', 'Bakery')
                  .replaceAll('249.50', '400.00')
                  .replaceAll('123456789012', '123456789014'),
            },
          ],
          'limitReached': false,
        };
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<ExpenseProvider>.value(
          value: expenses,
          child: const MaterialApp(home: TransactionSmsScreen()),
        ),
      );
      expect(calls, isEmpty);
      await tester.tap(find.text('Scan SMS inbox'));
      await tester.pumpAndSettle();
      expect(calls, ['requestSmsAccess', 'scanTransactionSms']);
      expect(find.text('Corner Cafe'), findsOneWidget);
      expect(find.textContaining('249.50'), findsOneWidget);
      expect(expenses.imported, isEmpty);
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Import selected (0)'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      expect(expenses.imported, isEmpty);
      await tester.tap(find.text('Include all'));
      await tester.pumpAndSettle();
      expect(find.text('Import selected (3)'), findsOneWidget);
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skip flagged'));
      await tester.pumpAndSettle();
      expect(expenses.imported, isEmpty);
      await tester.tap(find.text('Import selected (2)'));
      await tester.pumpAndSettle();
      expect(
        expenses.imported.map((m) => m.payment.merchant),
        unorderedEquals(['Corner Cafe', 'Market']),
      );
      expect(find.text('Imported 2. Skipped 0.'), findsOneWidget);
    },
  );
}

class _SmsExpenses extends ChangeNotifier implements ExpenseProvider {
  final imported = <TransactionMessage>[];

  @override
  int get transactionImportSession => 3;

  @override
  bool isPossibleSmsDuplicate(TransactionMessage message) =>
      message.payment.amount == 400;

  @override
  Future<int> importTransactionSms(
    List<({TransactionMessage message, bool includePossibleDuplicate})>
    entries, {
    required int session,
  }) async {
    expect(session, transactionImportSession);
    imported.addAll(entries.map((entry) => entry.message));
    return entries.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
