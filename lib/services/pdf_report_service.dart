import 'monthly_stats.dart';
import '../models/category.dart';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/expense.dart';
import '../models/budget.dart';
import '../utils/constants.dart';

class PdfReportService {
  /// Generates and shares a monthly PDF report.
  static Future<void> generateAndShare({
    required List<Expense> expenses,
    required List<Budget> budgets,
    required int month,
    required int year,
    required String currency,
    required double healthScore,
  }) async {
    final bytes = await _buildPdf(
      expenses: expenses,
      budgets: budgets,
      month: month,
      year: year,
      currency: currency,
      healthScore: healthScore,
    );

    final monthName = DateFormat('MMMM yyyy').format(DateTime(year, month));
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${AppStrings.appName}_$monthName.pdf',
    );
  }

  static Future<Uint8List> _buildPdf({
    required List<Expense> expenses,
    required List<Budget> budgets,
    required int month,
    required int year,
    required String currency,
    required double healthScore,
  }) async {
    final doc = pw.Document();
    final markBytes = await rootBundle.load(AppStrings.appMarkAsset);
    final mark = pw.MemoryImage(
      markBytes.buffer.asUint8List(
        markBytes.offsetInBytes,
        markBytes.lengthInBytes,
      ),
    );
    final monthName = DateFormat('MMMM yyyy').format(DateTime(year, month));
    final fmt = NumberFormat.currency(symbol: currency, decimalDigits: 2);

    // ── Compute analytics ────────────────────────────────────────────────
    final stats = MonthlyStats.fromExpenses(expenses, DateTime(year, month));
    final monthExpenses = expenses.where((e) {
      final local = e.date.toLocal();
      return local.month == month &&
          local.year == year &&
          e.category != ExpenseCategory.income &&
          e.amount.isFinite &&
          e.amount > 0;
    }).toList();
    final totalExpenses = stats.spent;
    final totalIncome = stats.income;
    final netSavings = stats.net;
    final savingsRate = totalIncome > 0 ? 100 * netSavings / totalIncome : 0.0;
    // Category breakdown
    final catBreakdown = <String, double>{};
    for (final e in monthExpenses) {
      final cat = e.category.label;
      catBreakdown[cat] = (catBreakdown[cat] ?? 0) + e.amount;
    }
    final sortedCats = catBreakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    // Merchant breakdown (top 5)
    final merchantBreakdown = <String, double>{};
    for (final e in monthExpenses) {
      final m = e.merchant ?? e.title;
      merchantBreakdown[m] = (merchantBreakdown[m] ?? 0) + e.amount;
    }
    final top5Merchants = merchantBreakdown.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top5 = top5Merchants.take(5).toList();

    // Daily spending
    final dailyMap = <int, double>{
      for (final (i, value) in stats.dailySpending.indexed)
        if (value > 0) i + 1: value,
    };
    final primaryColor = PdfColor.fromHex('#7C3AED');
    final accentColor = PdfColor.fromHex('#06B6D4');
    final lightGray = PdfColors.grey200;
    final darkGray = PdfColors.grey700;

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (context) => _buildHeader(monthName, primaryColor, mark),
        footer: (context) => _buildFooter(context, darkGray),
        build: (context) => [
          pw.SizedBox(height: 16),

          // ── Summary row ───────────────────────────────────────────────
          _buildSummaryRow(
            totalIncome: totalIncome,
            totalExpenses: totalExpenses,
            netSavings: netSavings,
            savingsRate: savingsRate,
            healthScore: healthScore,
            fmt: fmt,
            primaryColor: primaryColor,
            accentColor: accentColor,
            lightGray: lightGray,
          ),
          pw.SizedBox(height: 20),

          // ── Category breakdown ────────────────────────────────────────
          _sectionTitle('Category Breakdown', primaryColor),
          pw.SizedBox(height: 8),
          _buildCategoryTable(
            sortedCats,
            totalExpenses,
            fmt,
            primaryColor,
            lightGray,
            darkGray,
          ),
          pw.SizedBox(height: 20),

          // ── Budget vs Actual ──────────────────────────────────────────
          if (budgets.isNotEmpty) ...[
            _sectionTitle('Budget vs Actual', primaryColor),
            pw.SizedBox(height: 8),
            _buildBudgetTable(
              budgets,
              catBreakdown,
              fmt,
              primaryColor,
              lightGray,
              darkGray,
            ),
            pw.SizedBox(height: 20),
          ],

          // ── Top merchants ─────────────────────────────────────────────
          if (top5.isNotEmpty) ...[
            _sectionTitle('Top 5 Merchants', primaryColor),
            pw.SizedBox(height: 8),
            _buildMerchantsTable(
              top5,
              totalExpenses,
              fmt,
              primaryColor,
              lightGray,
              darkGray,
            ),
            pw.SizedBox(height: 20),
          ],

          // ── Daily spending ────────────────────────────────────────────
          if (dailyMap.isNotEmpty) ...[
            _sectionTitle('Daily Spending', primaryColor),
            pw.SizedBox(height: 8),
            _buildDailyChart(dailyMap, totalExpenses, accentColor, lightGray),
          ],
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildHeader(
    String monthName,
    PdfColor primaryColor,
    pw.ImageProvider mark,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 12),
      decoration: pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: primaryColor, width: 2)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                children: [
                  pw.Image(mark, width: 25, height: 25),
                  pw.SizedBox(width: 5),
                  pw.Text(
                    AppStrings.appName,
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                ],
              ),
              pw.Text(
                'Monthly Financial Report',
                style: pw.TextStyle(fontSize: 11, color: PdfColors.grey600),
              ),
            ],
          ),
          pw.Text(
            monthName,
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.grey800,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(pw.Context context, PdfColor gray) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      decoration: pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: PdfColors.grey300)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Generated by ${AppStrings.appName}',
            style: pw.TextStyle(fontSize: 9, color: gray),
          ),
          pw.Text(
            'Page ${context.pageNumber} of ${context.pagesCount}',
            style: pw.TextStyle(fontSize: 9, color: gray),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildSummaryRow({
    required double totalIncome,
    required double totalExpenses,
    required double netSavings,
    required double savingsRate,
    required double healthScore,
    required NumberFormat fmt,
    required PdfColor primaryColor,
    required PdfColor accentColor,
    required PdfColor lightGray,
  }) {
    return pw.Row(
      children: [
        _summaryBox(
          'Total Income',
          fmt.format(totalIncome),
          accentColor,
          lightGray,
        ),
        pw.SizedBox(width: 8),
        _summaryBox(
          'Total Expenses',
          fmt.format(totalExpenses),
          PdfColor.fromHex('#EF4444'),
          lightGray,
        ),
        pw.SizedBox(width: 8),
        _summaryBox(
          'Recorded net',
          fmt.format(netSavings),
          primaryColor,
          lightGray,
        ),
        pw.SizedBox(width: 8),
        _summaryBox(
          'Savings Rate',
          totalIncome <= 0 ? 'N/A' : '${savingsRate.toStringAsFixed(1)}%',
          PdfColor.fromHex('#10B981'),
          lightGray,
        ),
        pw.SizedBox(width: 8),
        _summaryBox(
          'Health Score',
          '${healthScore.toStringAsFixed(0)}/100',
          primaryColor,
          lightGray,
        ),
      ],
    );
  }

  static pw.Widget _summaryBox(
    String label,
    String value,
    PdfColor color,
    PdfColor bg,
  ) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(10),
        decoration: pw.BoxDecoration(
          color: bg,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _sectionTitle(String title, PdfColor color) {
    return pw.Text(
      title,
      style: pw.TextStyle(
        fontSize: 13,
        fontWeight: pw.FontWeight.bold,
        color: color,
      ),
    );
  }

  static pw.Widget _buildCategoryTable(
    List<MapEntry<String, double>> cats,
    double total,
    NumberFormat fmt,
    PdfColor headerColor,
    PdfColor lightGray,
    PdfColor textColor,
  ) {
    final rows = cats.map((e) {
      final pct = total > 0 ? (e.value / total * 100) : 0.0;
      return [e.key, fmt.format(e.value), '${pct.toStringAsFixed(1)}%'];
    }).toList();

    return _buildTable(
      headers: ['Category', 'Amount', '% of Total'],
      rows: rows,
      headerColor: headerColor,
      lightGray: lightGray,
      textColor: textColor,
    );
  }

  static pw.Widget _buildBudgetTable(
    List<Budget> budgets,
    Map<String, double> actual,
    NumberFormat fmt,
    PdfColor headerColor,
    PdfColor lightGray,
    PdfColor textColor,
  ) {
    final rows = budgets.map((b) {
      final spent = actual[b.category] ?? 0.0;
      final remaining = b.amount - spent;
      final status = spent > b.amount ? 'OVER' : 'OK';
      return [
        b.category,
        fmt.format(b.amount),
        fmt.format(spent),
        fmt.format(remaining.abs()),
        status,
      ];
    }).toList();

    return _buildTable(
      headers: ['Category', 'Budget', 'Spent', 'Remaining', 'Status'],
      rows: rows,
      headerColor: headerColor,
      lightGray: lightGray,
      textColor: textColor,
    );
  }

  static pw.Widget _buildMerchantsTable(
    List<MapEntry<String, double>> merchants,
    double total,
    NumberFormat fmt,
    PdfColor headerColor,
    PdfColor lightGray,
    PdfColor textColor,
  ) {
    final rows = merchants.map((e) {
      final pct = total > 0 ? (e.value / total * 100) : 0.0;
      return [e.key, fmt.format(e.value), '${pct.toStringAsFixed(1)}%'];
    }).toList();

    return _buildTable(
      headers: ['Merchant', 'Amount', '% of Total'],
      rows: rows,
      headerColor: headerColor,
      lightGray: lightGray,
      textColor: textColor,
    );
  }

  static pw.Widget _buildDailyChart(
    Map<int, double> dailyMap,
    double totalExpenses,
    PdfColor barColor,
    PdfColor lightGray,
  ) {
    final maxVal = dailyMap.values.isEmpty
        ? 1.0
        : dailyMap.values.reduce((a, b) => a > b ? a : b);
    final days = List.generate(31, (i) => i + 1);

    return pw.Container(
      height: 80,
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: days.map((day) {
          final val = dailyMap[day] ?? 0.0;
          final height = maxVal > 0
              ? (val / maxVal * 60).clamp(2.0, 60.0)
              : 2.0;
          return pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 0.5),
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [
                  pw.Container(
                    height: val > 0 ? height : 2,
                    color: val > 0 ? barColor : lightGray,
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  static pw.Widget _buildTable({
    required List<String> headers,
    required List<List<String>> rows,
    required PdfColor headerColor,
    required PdfColor lightGray,
    required PdfColor textColor,
  }) {
    return pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: headerColor),
          children: headers
              .map(
                (h) => pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: pw.Text(
                    h,
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        ...rows.asMap().entries.map((entry) {
          final isEven = entry.key % 2 == 0;
          return pw.TableRow(
            decoration: pw.BoxDecoration(
              color: isEven ? lightGray : PdfColors.white,
            ),
            children: entry.value
                .map(
                  (cell) => pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    child: pw.Text(
                      cell,
                      style: pw.TextStyle(fontSize: 9, color: textColor),
                    ),
                  ),
                )
                .toList(),
          );
        }),
      ],
    );
  }
}
