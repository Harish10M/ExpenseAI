import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../models/expense.dart';

/// Generates a CSV file from the expense list and saves it to the device
class CsvExportService {
  static Future<String> export(List<Expense> expenses) async {
    final buf = StringBuffer()
      ..writeln(
        'Date,Title,Category,Personal amount,Notes,Original amount,Outstanding,Source',
      );

    for (final e in expenses) {
      final date = '${e.date.year}-${_p(e.date.month)}-${_p(e.date.day)}';
      final title = _esc(e.title);
      final category = e.category.label;
      final amount = e.amount.toStringAsFixed(2);
      final notes = _esc(e.notes ?? '');
      buf.writeln(
        '$date,$title,$category,$amount,$notes,${e.grossAmount.toStringAsFixed(2)},${((e.allocation?.outstanding ?? 0) / 100).toStringAsFixed(2)},${e.source.name}',
      );
    }

    final ts = DateTime.now().millisecondsSinceEpoch;
    final content = buf.toString();

    // Prefer public Downloads; fall back to app documents dir
    String savedPath;
    try {
      final dlPath = '/storage/emulated/0/Download/expenses_$ts.csv';
      await File(dlPath).writeAsString(content);
      savedPath = dlPath;
    } catch (_) {
      final dir = await getApplicationDocumentsDirectory();
      savedPath = '${dir.path}/expenses_$ts.csv';
      await File(savedPath).writeAsString(content);
    }
    return savedPath;
  }

  static String _p(int n) => n.toString().padLeft(2, '0');
  static String _esc(String s) => s.contains(',') ? '"$s"' : s;
}
