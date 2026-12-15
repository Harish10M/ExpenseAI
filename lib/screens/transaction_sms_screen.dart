import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/expense_provider.dart';
import '../services/transaction_sms_service.dart';
import '../utils/constants.dart';

class TransactionSmsScreen extends StatefulWidget {
  const TransactionSmsScreen({super.key});

  @override
  State<TransactionSmsScreen> createState() => _TransactionSmsScreenState();
}

class _TransactionSmsScreenState extends State<TransactionSmsScreen> {
  List<TransactionMessage> _messages = [];
  final _selected = <String>{};
  final _possibleDuplicates = <String>{};
  bool _busy = false;
  int? _session;
  String? _status;

  Future<void> _scan() async {
    final session = context.read<ExpenseProvider>().transactionImportSession;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final scan = await TransactionSmsInbox.scan();
      if (!mounted) return;
      if (scan == null) {
        setState(
          () => _status =
              'Inbox access is unavailable. You can paste a transaction SMS instead.',
        );
        return;
      }
      _showMessages(
        scan.messages,
        session,
        status: scan.limitReached
            ? 'Showing the most recent 400 transaction alerts.'
            : null,
      );
    } on PlatformException {
      if (mounted) {
        setState(
          () => _status =
              'Could not scan the inbox. Try again or paste a transaction SMS.',
        );
      }
    } on MissingPluginException {
      if (mounted) {
        setState(
          () => _status =
              'Inbox scanning is available on Android. You can paste a transaction SMS here.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _paste() async {
    final session = context.read<ExpenseProvider>().transactionImportSession;
    setState(() => _busy = true);
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final body = data?.text?.trim() ?? '';
      final now = DateTime.now();
      if (body.length > 4000 ||
          TransactionMessage.parse(body: body, date: now) == null) {
        setState(
          () => _status = 'Copy a bank or UPI payment SMS, then try again.',
        );
        return;
      }
      final day = await showDatePicker(
        context: context,
        initialDate: now,
        firstDate: DateTime(2000),
        lastDate: now,
        helpText: 'Choose the payment date',
      );
      if (!mounted || day == null) return;
      final clock = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(now),
        helpText: 'Choose the payment time',
      );
      if (!mounted || clock == null) return;
      final message = TransactionMessage.parse(
        body: body,
        date: DateTime(day.year, day.month, day.day, clock.hour, clock.minute),
      );
      if (message != null) _showMessages([message], session);
    } on PlatformException {
      if (mounted)
        setState(
          () => _status =
              'Could not read the clipboard. Try copying the message again.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessages(
    List<TransactionMessage> messages,
    int session, {
    String? status,
  }) {
    final expenses = context.read<ExpenseProvider>();
    if (session != expenses.transactionImportSession) {
      setState(
        () => _status = 'The account changed. Scan or paste the message again.',
      );
      return;
    }
    final seen = <String>{};
    final unique = messages
        .where((message) => seen.add(message.referenceKey ?? message.eventId))
        .toList();
    setState(() {
      _messages = unique;
      _session = session;
      _possibleDuplicates.clear();
      _selected.clear();
      final suggested = <TransactionMessage>[];
      for (final message in unique) {
        if (expenses.isPossibleSmsDuplicate(message) ||
            suggested.any(message.resembles)) {
          _possibleDuplicates.add(message.eventId);
        } else {
          suggested.add(message);
          _selected.add(message.eventId);
        }
      }
      _status = unique.isEmpty
          ? 'No supported outgoing payments found.'
          : status;
    });
  }

  Future<void> _selectAll() async {
    final session = _session;
    final pending = _messages
        .where(
          (m) =>
              _possibleDuplicates.contains(m.eventId) &&
              !_selected.contains(m.eventId),
        )
        .length;
    if (pending > 0) {
      final include = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Include possible duplicates?'),
          content: Text(
            'Flagged payments ($pending) may already be recorded. Including them could count spending twice.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Include all'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Skip flagged'),
            ),
          ],
        ),
      );
      if (!mounted ||
          include == null ||
          session != context.read<ExpenseProvider>().transactionImportSession)
        return;
      if (!include) {
        setState(
          () => _selected.addAll(
            _messages
                .map((m) => m.eventId)
                .where((id) => !_possibleDuplicates.contains(id)),
          ),
        );
        return;
      }
    }
    setState(() => _selected.addAll(_messages.map((m) => m.eventId)));
  }

  Future<void> _import() async {
    final selection = [
      for (final message in _messages)
        if (_selected.contains(message.eventId))
          (
            message: message,
            includePossibleDuplicate: _possibleDuplicates.contains(
              message.eventId,
            ),
          ),
    ];
    setState(() => _busy = true);
    try {
      final added = await context.read<ExpenseProvider>().importTransactionSms(
        selection,
        session: _session!,
      );
      if (!mounted) return;
      final skipped = selection.length - added;
      setState(() {
        _status = 'Imported $added. Skipped $skipped.';
        _messages = _messages
            .where((message) => !_selected.contains(message.eventId))
            .toList();
        _selected.clear();
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _status =
              'Could not save these payments. Your selection is still here.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.select(
      (ExpenseProvider provider) => provider.transactionImportSession,
    );
    final showCandidates = _session == session && _messages.isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Import transaction SMS')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
                itemCount: showCandidates ? _messages.length + 1 : 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _buildIntro(context, showCandidates: showCandidates);
                  }
                  final message = _messages[index - 1];
                  final reduceMotion = MediaQuery.disableAnimationsOf(context);
                  return TweenAnimationBuilder<double>(
                    key: ValueKey(message.eventId),
                    tween: Tween(begin: reduceMotion ? 1 : .72, end: 1),
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    builder: (context, opacity, child) =>
                        Opacity(opacity: opacity, child: child),
                    child: _buildMessage(message),
                  );
                },
              ),
            ),
            if (showCandidates) ...[
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                children: [
                  TextButton(
                    onPressed: _busy || _selected.length == _messages.length
                        ? null
                        : _selectAll,
                    child: const Text('Select all'),
                  ),
                  TextButton(
                    onPressed: _busy || _selected.isEmpty
                        ? null
                        : () => setState(_selected.clear),
                    child: const Text('Clear all'),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
                child: FilledButton(
                  onPressed: _busy || _selected.isEmpty ? null : _import,
                  child: Text('Import selected (${_selected.length})'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildIntro(BuildContext context, {required bool showCandidates}) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Find missed bank and UPI payments from the last 30 days. Review the results before adding them. Message text stays on this device. Saved payment details sync to your account.',
          style: TextStyle(color: colors.onSurfaceVariant, height: 1.45),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonal(
              onPressed: _busy ? null : _scan,
              child: const Text('Scan SMS inbox'),
            ),
            TextButton(
              onPressed: _busy ? null : _paste,
              style: TextButton.styleFrom(foregroundColor: colors.primary),
              child: const Text('Paste a message'),
            ),
          ],
        ),
        if (_busy) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(semanticsLabel: 'Working'),
        ],
        if (_status case final status?) ...[
          const SizedBox(height: 12),
          Semantics(liveRegion: true, child: Text(status)),
        ],
        if (showCandidates) ...[const SizedBox(height: 16), const Divider()],
      ],
    );
  }

  Widget _buildMessage(TransactionMessage message) {
    final possible = _possibleDuplicates.contains(message.eventId);
    final date = DateFormat('d MMM, h:mm a').format(message.date);
    final amount = NumberFormat.currency(
      locale: 'en_IN',
      symbol: AppStrings.currency,
      decimalDigits: 2,
    ).format(message.payment.amount);
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        message.payment.merchant == 'Unknown'
            ? 'Unknown merchant'
            : message.payment.merchant,
      ),
      subtitle: Text(
        '$amount · $date'
        '${possible ? '\nPossible duplicate · Select only if this was a separate payment.' : ''}',
      ),
      value: _selected.contains(message.eventId),
      onChanged: _busy
          ? null
          : (checked) {
              setState(() {
                if (checked == true) {
                  _selected.add(message.eventId);
                } else {
                  _selected.remove(message.eventId);
                }
              });
            },
    );
  }
}
