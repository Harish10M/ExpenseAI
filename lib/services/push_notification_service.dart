import '../models/expense.dart';
import 'money_plan.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import '../utils/constants.dart';

/// Top-level handler required by Firebase for background messages.
@pragma('vm:entry-point')
Future<void> _firebaseBackgroundHandler(RemoteMessage message) async {
  await PushNotificationService.handleBackgroundMessage(message);
}

class PushNotificationService {
  static Future<void>? _ready;
  static Future<void> start(Future<void> Function() setup) =>
      _ready ??= setup().catchError((Object _) {
        // Optional messaging must never block access to the local ledger.
      });
  static final _local = FlutterLocalNotificationsPlugin();
  static FirebaseMessaging? _fcm;

  // ── Channel IDs ─────────────────────────────────────────────────────────
  static const _budgetChannelId = 'budget_alerts';
  static const _goalChannelId = 'goal_milestones';
  static const _summaryChannelId = 'weekly_summary';
  static const _salaryChannelId = 'salary_detection';
  static const _subChannelId = 'subscription_reminders';
  static const _txChannelId = 'transaction_alerts';
  static const _reminderChannelId = 'daily_reminder';

  static Future<bool> requestReminders() async {
    await _ready;
    return await _local
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >()
            ?.requestNotificationsPermission() ??
        false;
  }

  static Future<void> _queue = Future.value();
  static int _generation = 0;
  static String? _scheduled;
  static bool billScheduleFailed = false;
  static Future<void> clearBills() => refreshBills(MoneyPlan(), []);
  static Future<void> refreshBills(MoneyPlan plan, List<Expense> rows) {
    final generation = ++_generation;
    return _queue = _queue
        .then((_) async {
          await _ready;
          if (generation != _generation) return;
          billScheduleFailed = false;
          final now = DateTime.now();
          final dates = <DateTime>{};
          final first = plan.period(now, [], 0).start;
          for (var i = 0; i < 12; i++) {
            final period = plan.period(
              monthDay(first.year, first.month + i, plan.payday),
              i == 0 ? rows : const <Expense>[],
              0,
            );
            for (final row in period.bills) {
              if (row.paid || row.skipped || !row.bill.remind) continue;
              final at = DateTime(row.due.year, row.due.month, row.due.day, 9);
              if (at.isAfter(now)) dates.add(at);
            }
          }
          final sorted = dates.toList()..sort();
          final signature = sorted
              .take(60)
              .map((d) => d.millisecondsSinceEpoch)
              .join(',');
          if (_scheduled == signature) return;
          _scheduled = null;
          for (final n in await _local.pendingNotificationRequests()) {
            if (n.id >= 70000 && n.id < 70100) await _local.cancel(n.id);
          }
          for (final (i, at) in sorted.take(60).indexed) {
            await _local.zonedSchedule(
              70000 + i,
              'Bill reminder',
              'Open Kharchu to review today’s bills.',
              tz.TZDateTime.from(at, tz.UTC),
              const NotificationDetails(
                android: AndroidNotificationDetails(
                  _subChannelId,
                  'Subscription Reminders',
                ),
              ),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
            );
          }
          _scheduled = signature;
        })
        .catchError((Object _) {
          billScheduleFailed = true;
        });
  }

  static Future<void> initialize() async {
    tz.initializeTimeZones();

    // ── Local notifications setup ────────────────────────────────────────
    const androidInit = AndroidInitializationSettings('kharchu_notification');
    const iosInit = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    await _local.initialize(
      const InitializationSettings(android: androidInit, iOS: iosInit),
      onDidReceiveNotificationResponse: _onTap,
    );

    // ── Create Android notification channels ────────────────────────────
    if (Platform.isAndroid) {
      await _createChannel(
        _budgetChannelId,
        'Budget Alerts',
        'Alerts when budgets are near or exceeded',
        Importance.high,
      );
      await _createChannel(
        _goalChannelId,
        'Goal Milestones',
        'Celebrate when you hit savings milestones',
        Importance.high,
      );
      await _createChannel(
        _summaryChannelId,
        'Weekly Summary',
        'Your weekly spending summary',
        Importance.defaultImportance,
      );
      await _createChannel(
        _salaryChannelId,
        'Salary Detection',
        'When your salary is credited',
        Importance.high,
      );
      await _createChannel(
        _subChannelId,
        'Subscription Reminders',
        'Upcoming subscription renewals',
        Importance.defaultImportance,
      );
      await _createChannel(
        _txChannelId,
        'Transaction Alerts',
        'Unusual or large transactions',
        Importance.high,
      );
      await _createChannel(
        _reminderChannelId,
        'Daily Reminder',
        'Daily expense logging reminder',
        Importance.low,
      );
    }

    // ── Firebase Messaging setup ─────────────────────────────────────────
    FirebaseMessaging.onBackgroundMessage(_firebaseBackgroundHandler);
    _fcm = FirebaseMessaging.instance;

    FirebaseMessaging.onMessage.listen((message) {
      _showFcmNotification(message);
    });
  }

  static Future<void> handleBackgroundMessage(RemoteMessage message) async {
    // Background handling — Firebase handles display automatically for
    // data-only messages. Override here if needed.
  }

  static void _onTap(NotificationResponse response) {
    // Navigation handled by app's own deep-link/router logic.
  }

  // ── Notification helpers ─────────────────────────────────────────────────

  static Future<void> _createChannel(
    String id,
    String name,
    String description,
    Importance importance,
  ) async {
    final channel = AndroidNotificationChannel(
      id,
      name,
      description: description,
      importance: importance,
    );
    await _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  static Future<void> _show({
    required int id,
    required String title,
    required String body,
    required String channelId,
    String? payload,
  }) async {
    await _ready;
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelId,
      importance: Importance.high,
      priority: Priority.high,
      icon: 'kharchu_notification',
    );
    await _local.show(
      id,
      title,
      body,
      NotificationDetails(
        android: androidDetails,
        iOS: const DarwinNotificationDetails(),
      ),
      payload: payload,
    );
  }

  // ── Budget alerts ────────────────────────────────────────────────────────

  static Future<void> sendBudgetAlert({
    required String category,
    required double percent,
    required double spent,
    required double budget,
    required String currency,
  }) async {
    final exceeded = percent >= 1.0;
    await _show(
      id: category.hashCode & 0x7FFFFFFF,
      title: exceeded
          ? '$category Budget Exceeded!'
          : '$category Budget Warning',
      body: exceeded
          ? 'You\'ve spent $currency${spent.toStringAsFixed(0)} of your $currency${budget.toStringAsFixed(0)} budget.'
          : '${(percent * 100).toInt()}% of $category budget used — $currency${(budget - spent).toStringAsFixed(0)} remaining.',
      channelId: _budgetChannelId,
    );
  }

  static Future<void> sendDailySpendAlert(
    double amount,
    String currency,
  ) async {
    await _show(
      id: 1001,
      title: 'Daily Spending Update',
      body: 'You\'ve spent $currency${amount.toStringAsFixed(0)} today.',
      channelId: _txChannelId,
    );
  }

  // ── Goal milestones ──────────────────────────────────────────────────────

  static Future<void> sendGoalMilestone({
    required String goalTitle,
    required double percent,
  }) async {
    final isComplete = percent >= 1.0;
    await _show(
      id: goalTitle.hashCode & 0x7FFFFFFF,
      title: isComplete ? 'Goal Achieved! 🎉' : 'Goal Milestone Reached!',
      body: isComplete
          ? 'Congratulations! You\'ve completed your "$goalTitle" goal!'
          : 'You\'re ${(percent * 100).toInt()}% of the way to "$goalTitle"!',
      channelId: _goalChannelId,
    );
  }

  // ── Salary detection ─────────────────────────────────────────────────────

  static Future<void> sendSalaryDetected(double amount, String currency) async {
    await _show(
      id: 2001,
      title: 'Salary Received 🎉',
      body:
          '$currency${amount.toStringAsFixed(0)} credited to your account. Time to plan this month!',
      channelId: _salaryChannelId,
    );
  }

  // ── Subscription reminders ───────────────────────────────────────────────

  static Future<void> sendSubscriptionReminder({
    required String name,
    required double amount,
    required int daysUntil,
    required String currency,
  }) async {
    await _show(
      id: name.hashCode & 0x7FFFFFFF,
      title: 'Subscription Reminder',
      body:
          '$name renews in $daysUntil day${daysUntil == 1 ? '' : 's'} — $currency${amount.toStringAsFixed(0)}',
      channelId: _subChannelId,
    );
  }

  // ── Large transaction alert ──────────────────────────────────────────────

  static Future<void> sendLargeTransactionAlert({
    required double amount,
    required String merchant,
    required String currency,
  }) async {
    await _show(
      id: (amount * 1000).toInt() & 0x7FFFFFFF,
      title: 'Large Transaction Detected',
      body: 'You spent $currency${amount.toStringAsFixed(0)} at $merchant.',
      channelId: _txChannelId,
    );
  }

  // ── Weekly summary (scheduled) ───────────────────────────────────────────

  static Future<void> scheduleWeeklySummary({
    required double weeklyTotal,
    required String topCategory,
    required double vsLastWeek,
    required String currency,
  }) async {
    await _ready;
    final now = tz.TZDateTime.now(tz.local);
    // Find next Sunday at 9 AM
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      9,
    );
    while (scheduledDate.weekday != DateTime.sunday) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    final diff = vsLastWeek;
    final diffText = diff > 0
        ? '+$currency${diff.abs().toStringAsFixed(0)} vs last week'
        : '-$currency${diff.abs().toStringAsFixed(0)} vs last week';

    await _local.zonedSchedule(
      3001,
      'Weekly Spending Summary',
      'Spent $currency${weeklyTotal.toStringAsFixed(0)} this week. Top: $topCategory. $diffText',
      scheduledDate,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _summaryChannelId,
          'Weekly Summary',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
          icon: 'kharchu_notification',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
    );
  }

  // ── Daily reminder (optional) ────────────────────────────────────────────

  static Future<void> scheduleDailyReminder(TimeOfDay time) async {
    await _ready;
    final now = tz.TZDateTime.now(tz.local);
    var scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      time.hour,
      time.minute,
    );
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }

    await _local.zonedSchedule(
      4001,
      'Log Today\'s Expenses',
      'Don\'t forget to track your spending for today!',
      scheduledDate,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _reminderChannelId,
          'Daily Reminder',
          importance: Importance.low,
          icon: 'kharchu_notification',
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  static Future<void> cancelDailyReminder() async {
    await _ready;
    await _local.cancel(4001);
  }

  // ── FCM display helper ───────────────────────────────────────────────────

  static void _showFcmNotification(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    _show(
      id: notification.hashCode,
      title: notification.title ?? AppStrings.appName,
      body: notification.body ?? '',
      channelId: _txChannelId,
    );
  }

  static Future<String?> getFcmToken() async {
    return await _fcm?.getToken();
  }
}
