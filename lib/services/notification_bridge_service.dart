import 'dart:async';
import 'package:flutter/services.dart';
import '../data/local/database_key_store.dart';
import 'notification_parser_service.dart';

class NotificationBridgeService {
  static const _methodChannel = MethodChannel(
    'com.expenseai.expense_tracker/notifications',
  );
  static const _eventChannel = EventChannel(
    'com.expenseai.expense_tracker/notification_stream',
  );
  final Future<void> Function(ParsedTransaction?, String, DateTime)
  onTransaction;
  StreamSubscription<dynamic>? _subscription;
  Future<void> _processing = Future.value();
  String? _account;
  bool _processingFailed = false;
  int _generation = 0;
  NotificationBridgeService({required this.onTransaction});

  Future<void> setAccount(String? userId) async {
    final generation = ++_generation;
    final account = userId == null ? null : databaseAccountId(userId);
    await _methodChannel.invokeMethod('setAccount', {'account': account});
    if (generation == _generation) _account = account;
  }

  Future<bool> captureNeedsAttention() async {
    try {
      return _processingFailed ||
          (await _methodChannel.invokeMethod<bool>('captureHealth') ?? true);
    } catch (_) {
      return true;
    }
  }

  Future<bool> isPermissionGranted() async {
    try {
      return await _methodChannel.invokeMethod<bool>('isPermissionGranted') ??
          false;
    } catch (_) {
      return false;
    }
  }

  bool get retryNeeded => _processingFailed;
  Future<bool> connected() async =>
      await _methodChannel.invokeMethod<bool>('listenerConnected') == true;

  Future<void> retry() async {
    if (!_processingFailed || _account == null || _subscription == null) return;
    _processingFailed = false;
    try {
      await _methodChannel.invokeMethod('retryCapture');
    } catch (_) {
      _processingFailed = true;
    }
  }

  Future<void> requestPermission() =>
      _methodChannel.invokeMethod('requestPermission');
  void startListening() {
    if (_subscription != null || _account == null) return;
    _subscription = _eventChannel.receiveBroadcastStream().listen(
      (dynamic event) {
        if (event is! Map) return;
        final account = _account;
        _processing = _processing
            .then((_) async {
              if (account == null ||
                  _account != account ||
                  event['account'] != account)
                return;
              final id = event['id'] as String;
              final parsed = NotificationParserService.parse(
                title: event['title'] as String? ?? '',
                body: event['body'] as String? ?? '',
                packageName: event['package'] as String? ?? '',
              );
              await onTransaction(
                parsed,
                id,
                DateTime.fromMillisecondsSinceEpoch(event['time'] as int),
              );
              // Durable capture receipt and ledger commit precede native removal.
              await _methodChannel.invokeMethod('acknowledge', {
                'account': account,
                'id': id,
              });
            })
            .catchError((Object _) {
              _processingFailed =
                  true; // Native encrypted inbox retains failed events.
            });
      },
      onError: (Object _) {
        _processingFailed = true;
      },
      onDone: () {
        if (_account != null) {
          _subscription = null;
          _processingFailed = true;
        }
      },
    );
  }

  void stopListening() {
    _generation++;
    _processingFailed = false;
    _account = null;
    final subscription = _subscription;
    _subscription = null;
    subscription?.cancel();
  }
}
