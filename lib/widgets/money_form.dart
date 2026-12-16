import 'package:flutter/material.dart';
import '../utils/formatters.dart';

String money(int paise) => CurrencyFormatter.formatPrecise(paise / 100);
int? paise(String input, {bool decimalComma = false}) {
  var text = input.trim();
  if (RegExp(
    r'^(?:\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})+,\d{3})(?:\.\d{1,2})?$',
  ).hasMatch(text)) {
    text = text.replaceAll(',', '');
  } else if (decimalComma && RegExp(r'^\d+,\d{1,2}$').hasMatch(text)) {
    text = text.replaceAll(',', '.');
  }
  if (!RegExp(r'^\d{1,10}(?:\.\d{0,2})?$').hasMatch(text)) return null;
  final parts = text.split('.');
  return int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts.last.padRight(2, '0')));
}

Future<List<String>?> moneyForm(
  BuildContext context,
  String title,
  List<String> labels,
  List<String> initial,
  String? Function(List<String>) validate, {
  bool name = false,
  String? help,
}) async {
  final values = [...initial];
  String? error;
  return showDialog<List<String>>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (help != null) Text(help),
            for (final (i, label) in labels.indexed)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: TextFormField(
                  initialValue: initial[i],
                  onChanged: (v) => values[i] = v.trim(),
                  keyboardType: name && i == 0
                      ? TextInputType.text
                      : const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: label),
                ),
              ),
            if (error != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final issue = validate(values);
              if (issue != null) {
                update(() => error = issue);
                return;
              }
              Navigator.pop(context, values);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    ),
  );
}

Future<bool> agree(
  BuildContext context,
  String title,
  String detail,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(detail),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
