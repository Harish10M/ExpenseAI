import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/tax_saving.dart';
import '../providers/tax_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/constants.dart';

class TaxScreen extends StatelessWidget {
  const TaxScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currency = context.watch<SettingsProvider>().currencySymbol;
    final provider = context.watch<TaxProvider>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.outline.withAlpha(102)),
            ),
            child: Icon(Icons.arrow_back_ios_new_rounded,
                color: cs.onSurface.withAlpha(153), size: 14),
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('80C Tax Savings',
            style: TextStyle(
                color: cs.onSurface,
                fontSize: 17,
                fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            icon: Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.add_rounded,
                  color: Colors.white, size: 20),
            ),
            onPressed: () => _showAddSheet(context, currency),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: provider.isLoading
          ? const Center(
              child: CircularProgressIndicator(
                  color: AppColors.primaryStart, strokeWidth: 2))
          : ListView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                // ── FY selector ────────────────────────────────────────────
                _FYSelector(provider: provider),
                const SizedBox(height: 16),

                // ── Progress card ──────────────────────────────────────────
                _ProgressCard(
                  totalInvested: provider.totalInvested,
                  remaining: provider.remainingLimit,
                  progress: provider.progressPercent,
                  currency: currency,
                ),
                const SizedBox(height: 16),

                // ── Breakdown ──────────────────────────────────────────────
                if (provider.breakdown.isNotEmpty) ...[
                  _sectionHeader('Investment Breakdown', cs),
                  ...provider.breakdown.entries.map((e) =>
                      _BreakdownRow(
                        type: e.key,
                        amount: e.value,
                        currency: currency,
                        cs: cs,
                      )),
                  const SizedBox(height: 16),
                ],

                // ── Suggestions ────────────────────────────────────────────
                if (provider.suggestedInvestments.isNotEmpty) ...[
                  _sectionHeader('Complete Your 80C Limit', cs),
                  _SuggestionsCard(
                    suggestions: provider.suggestedInvestments,
                    remaining: provider.remainingLimit,
                    currency: currency,
                    cs: cs,
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Investment history ─────────────────────────────────────
                if (provider.investments.isNotEmpty) ...[
                  _sectionHeader('Investment History', cs),
                  ...provider.investments.map((inv) => _InvestmentTile(
                        investment: inv,
                        currency: currency,
                        cs: cs,
                        onDelete: () =>
                            provider.deleteInvestment(inv.id),
                      )),
                ],

                if (provider.investments.isEmpty) ...[
                  _EmptyState(onAdd: () => _showAddSheet(context, currency)),
                ],
              ],
            ),
    );
  }

  Widget _sectionHeader(String title, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 10, top: 4),
      child: Text(title.toUpperCase(),
          style: TextStyle(
              color: cs.onSurface.withAlpha(102),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2)),
    );
  }

  void _showAddSheet(BuildContext context, String currency) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddInvestmentSheet(currency: currency),
    );
  }
}

// ── FY Selector ────────────────────────────────────────────────────────────

class _FYSelector extends StatelessWidget {
  final TaxProvider provider;
  const _FYSelector({required this.provider});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final years = _getAvailableYears();

    return Row(
      children: [
        const Icon(Icons.calendar_today_rounded,
            size: 14, color: AppColors.primaryStart),
        const SizedBox(width: 6),
        Text('Financial Year: ',
            style: TextStyle(
                color: cs.onSurface.withAlpha(153), fontSize: 13)),
        DropdownButton<String>(
          value: provider.selectedYear,
          dropdownColor: cs.surface,
          underline: const SizedBox(),
          items: years
              .map((y) => DropdownMenuItem(
                    value: y,
                    child: Text(y,
                        style: TextStyle(
                            color: cs.onSurface,
                            fontWeight: FontWeight.w600)),
                  ))
              .toList(),
          onChanged: (year) {
            if (year != null) provider.load(year: year);
          },
        ),
      ],
    );
  }

  List<String> _getAvailableYears() {
    final current = TaxSaving.currentFinancialYear();
    final currentYear = int.parse(current.split('-').first);
    return List.generate(3, (i) {
      final y = currentYear - i;
      return '$y-${(y + 1).toString().substring(2)}';
    });
  }
}

// ── Progress card ──────────────────────────────────────────────────────────

class _ProgressCard extends StatefulWidget {
  final double totalInvested;
  final double remaining;
  final double progress;
  final String currency;

  const _ProgressCard({
    required this.totalInvested,
    required this.remaining,
    required this.progress,
    required this.currency,
  });

  @override
  State<_ProgressCard> createState() => _ProgressCardState();
}

class _ProgressCardState extends State<_ProgressCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000));
    _anim = Tween<double>(begin: 0, end: widget.progress)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(_ProgressCard old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      _anim = Tween<double>(begin: old.progress, end: widget.progress)
          .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic));
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final limit = TaxSaving.section80CLimit;
    final pct = (widget.progress * 100).toInt();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Section 80C Limit',
                  style: TextStyle(color: Colors.white70, fontSize: 12)),
              Text('${widget.currency}${limit.toStringAsFixed(0)}',
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.currency}${widget.totalInvested.toStringAsFixed(0)} invested',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          AnimatedBuilder(
            animation: _anim,
            builder: (_, __) => ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: _anim.value,
                minHeight: 10,
                backgroundColor: Colors.white.withAlpha(77),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$pct% of limit used',
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              if (widget.remaining > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(51),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${widget.currency}${widget.remaining.toStringAsFixed(0)} remaining',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600),
                  ),
                )
              else
                const Text('Limit reached! 🎉',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Breakdown row ──────────────────────────────────────────────────────────

class _BreakdownRow extends StatelessWidget {
  final String type;
  final double amount;
  final String currency;
  final ColorScheme cs;

  const _BreakdownRow({
    required this.type,
    required this.amount,
    required this.currency,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withAlpha(38)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.primaryStart.withAlpha(26),
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(Icons.account_balance_wallet_rounded,
                color: AppColors.primaryStart, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Text(type,
                  style: TextStyle(
                      color: cs.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w600))),
          Text('$currency${amount.toStringAsFixed(0)}',
              style: TextStyle(
                  color: AppColors.primaryStart,
                  fontSize: 14,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ── Suggestions card ───────────────────────────────────────────────────────

class _SuggestionsCard extends StatelessWidget {
  final List<String> suggestions;
  final double remaining;
  final String currency;
  final ColorScheme cs;

  const _SuggestionsCard({
    required this.suggestions,
    required this.remaining,
    required this.currency,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryStart.withAlpha(15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: AppColors.primaryStart.withAlpha(51)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('💡 ', style: TextStyle(fontSize: 14)),
              Text(
                'Save $currency${remaining.toStringAsFixed(0)} more via:',
                style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: suggestions
                .map((s) => Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primaryStart.withAlpha(31),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(s,
                          style: const TextStyle(
                              color: AppColors.primaryStart,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }
}

// ── Investment tile ────────────────────────────────────────────────────────

class _InvestmentTile extends StatelessWidget {
  final TaxSaving investment;
  final String currency;
  final ColorScheme cs;
  final VoidCallback onDelete;

  const _InvestmentTile({
    required this.investment,
    required this.currency,
    required this.cs,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withAlpha(38)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(investment.type,
                    style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                Text(
                  DateFormat('d MMM yyyy').format(investment.date),
                  style: TextStyle(
                      color: cs.onSurface.withAlpha(128), fontSize: 12),
                ),
                if (investment.note != null)
                  Text(investment.note!,
                      style: TextStyle(
                          color: cs.onSurface.withAlpha(102),
                          fontSize: 11)),
              ],
            ),
          ),
          Text('$currency${investment.amount.toStringAsFixed(0)}',
              style: const TextStyle(
                  color: AppColors.success,
                  fontSize: 15,
                  fontWeight: FontWeight.w700)),
          const SizedBox(width: 10),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded,
                color: AppColors.accent, size: 18),
            onPressed: onDelete,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
        ],
      ),
    );
  }
}

// ── Add investment sheet ───────────────────────────────────────────────────

class _AddInvestmentSheet extends StatefulWidget {
  final String currency;
  const _AddInvestmentSheet({required this.currency});

  @override
  State<_AddInvestmentSheet> createState() => _AddInvestmentSheetState();
}

class _AddInvestmentSheetState extends State<_AddInvestmentSheet> {
  String _selectedType = TaxSaving.investmentTypes.first;
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  bool _isSaving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount =
        double.tryParse(_amountCtrl.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) return;

    setState(() => _isSaving = true);
    final provider = context.read<TaxProvider>();
    final ok = await provider.addInvestment(
      type: _selectedType,
      amount: amount,
      date: _date,
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
    );
    if (mounted) {
      if (ok) Navigator.pop(context);
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      margin: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
                child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: cs.outline.withAlpha(102),
                        borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Text('Add 80C Investment',
                style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),

            Text('Investment type',
                style: TextStyle(
                    color: cs.onSurface.withAlpha(153),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: TaxSaving.investmentTypes
                  .map((t) => InkWell(
                        onTap: () => setState(() => _selectedType = t),
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: _selectedType == t
                                ? AppColors.primaryStart
                                : cs.onSurface.withAlpha(15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(t,
                              style: TextStyle(
                                  color: _selectedType == t
                                      ? Colors.white
                                      : cs.onSurface.withAlpha(179),
                                  fontSize: 13,
                                  fontWeight: _selectedType == t
                                      ? FontWeight.w600
                                      : FontWeight.w400)),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 14),

            Text('Amount (${widget.currency})',
                style: TextStyle(
                    color: cs.onSurface.withAlpha(153),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: TextStyle(color: cs.onSurface, fontSize: 15),
              decoration: InputDecoration(
                hintText: 'e.g. 25000',
                hintStyle:
                    TextStyle(color: cs.onSurface.withAlpha(77)),
                filled: true,
                fillColor: cs.onSurface.withAlpha(13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),

            Text('Note (optional)',
                style: TextStyle(
                    color: cs.onSurface.withAlpha(153),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _noteCtrl,
              style: TextStyle(color: cs.onSurface, fontSize: 15),
              decoration: InputDecoration(
                hintText: 'e.g. PPF deposit Apr 2025',
                hintStyle:
                    TextStyle(color: cs.onSurface.withAlpha(77)),
                filled: true,
                fillColor: cs.onSurface.withAlpha(13),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 12),

            Text('Date',
                style: TextStyle(
                    color: cs.onSurface.withAlpha(153),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            InkWell(
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (d != null) setState(() => _date = d);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: cs.onSurface.withAlpha(13),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_rounded,
                        size: 16,
                        color: cs.onSurface.withAlpha(128)),
                    const SizedBox(width: 8),
                    Text(DateFormat('d MMMM yyyy').format(_date),
                        style:
                            TextStyle(color: cs.onSurface, fontSize: 14)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryStart,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : const Text('Save Investment',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 15)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 40),
          Icon(Icons.account_balance_wallet_rounded,
              size: 48, color: cs.onSurface.withAlpha(51)),
          const SizedBox(height: 16),
          Text('No investments logged',
              style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 18,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('Log your 80C investments to\ntrack your tax savings.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: cs.onSurface.withAlpha(128), fontSize: 13)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, color: Colors.white),
            label: const Text('Add Investment',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryStart,
              padding: const EdgeInsets.symmetric(
                  horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }
}
