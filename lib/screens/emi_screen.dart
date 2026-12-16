import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/emi.dart';
import '../providers/emi_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/constants.dart';

class EMIScreen extends StatelessWidget {
  const EMIScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final currency = context.watch<SettingsProvider>().currencySymbol;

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
        title: Text('EMI Tracker',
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
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
            ),
            onPressed: () => _showAddEmiSheet(context, currency),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Consumer<EmiProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading) {
            return const Center(
                child: CircularProgressIndicator(
                    color: AppColors.primaryStart, strokeWidth: 2));
          }

          return ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              // ── Dashboard header ────────────────────────────────────────
              _EmiDashboard(
                activeEmis: provider.activeEmis,
                totalBurden: provider.totalMonthlyBurden,
                currency: currency,
              ),
              const SizedBox(height: 20),

              if (provider.emis.isEmpty) ...[
                _EmptyState(onAdd: () => _showAddEmiSheet(context, currency)),
              ] else ...[
                // Active EMIs
                if (provider.activeEmis.isNotEmpty) ...[
                  _sectionHeader('Active EMIs', cs),
                  ...provider.activeEmis.map((emi) => _EmiCard(
                        emi: emi,
                        currency: currency,
                        onMarkPaid: () => provider.markMonthPaid(emi.id),
                        onDelete: () =>
                            _confirmDelete(context, emi, provider),
                      )),
                ],

                // Completed EMIs
                ...() {
                  final completed =
                      provider.emis.where((e) => !e.active).toList();
                  if (completed.isEmpty) return <Widget>[];
                  return <Widget>[
                    const SizedBox(height: 12),
                    _sectionHeader('Completed', cs),
                    ...completed.map((emi) => _EmiCard(
                          emi: emi,
                          currency: currency,
                          isCompleted: true,
                          onMarkPaid: () {},
                          onDelete: () =>
                              _confirmDelete(context, emi, provider),
                        )),
                  ];
                }(),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _sectionHeader(String title, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8, top: 4),
      child: Text(title.toUpperCase(),
          style: TextStyle(
              color: cs.onSurface.withAlpha(102),
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2)),
    );
  }

  void _showAddEmiSheet(BuildContext context, String currency) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddEmiSheet(currency: currency),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, Emi emi, EmiProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          backgroundColor: cs.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20)),
          title: Text('Delete EMI?',
              style: TextStyle(
                  color: cs.onSurface, fontWeight: FontWeight.w700)),
          content: Text('Remove "${emi.name}" from your EMI tracker?',
              style: TextStyle(color: cs.onSurface.withAlpha(153))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete',
                    style: TextStyle(color: AppColors.accent))),
          ],
        );
      },
    );
    if (confirmed == true) await provider.deleteEmi(emi.id);
  }
}

// ── Dashboard ──────────────────────────────────────────────────────────────

class _EmiDashboard extends StatelessWidget {
  final List<Emi> activeEmis;
  final double totalBurden;
  final String currency;

  const _EmiDashboard({
    required this.activeEmis,
    required this.totalBurden,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Monthly EMI Burden',
              style: TextStyle(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 6),
          Text(
            '$currency${totalBurden.toStringAsFixed(0)}/month',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            '${activeEmis.length} active EMI${activeEmis.length == 1 ? '' : 's'}',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

// ── EMI card ───────────────────────────────────────────────────────────────

class _EmiCard extends StatelessWidget {
  final Emi emi;
  final String currency;
  final bool isCompleted;
  final VoidCallback onMarkPaid;
  final VoidCallback onDelete;

  const _EmiCard({
    required this.emi,
    required this.currency,
    this.isCompleted = false,
    required this.onMarkPaid,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = isCompleted
        ? AppColors.success
        : AppColors.primaryStart;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline.withAlpha(38)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withAlpha(26),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.account_balance_rounded,
                    color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(emi.name,
                        style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.w700)),
                    if (emi.lender != null)
                      Text(emi.lender!,
                          style: TextStyle(
                              color: cs.onSurface.withAlpha(128),
                              fontSize: 12)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('$currency${emi.monthlyAmount.toStringAsFixed(0)}',
                      style: TextStyle(
                          color: color,
                          fontSize: 16,
                          fontWeight: FontWeight.w800)),
                  Text('/month',
                      style: TextStyle(
                          color: cs.onSurface.withAlpha(102),
                          fontSize: 11)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: emi.progressPercent,
              minHeight: 6,
              backgroundColor: color.withAlpha(26),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 6),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${emi.paidMonths}/${emi.totalMonths} months paid',
                  style: TextStyle(
                      color: cs.onSurface.withAlpha(128), fontSize: 12)),
              Text(
                isCompleted
                    ? 'Fully Paid'
                    : '${emi.remainingMonths} months left',
                style: TextStyle(
                    color: isCompleted ? AppColors.success : color,
                    fontSize: 12,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),

          if (!isCompleted) ...[
            const SizedBox(height: 6),
            Text(
              'Remaining: $currency${emi.remainingAmount.toStringAsFixed(0)} • Ends ${DateFormat('MMM yyyy').format(emi.endDate)}',
              style: TextStyle(
                  color: cs.onSurface.withAlpha(102), fontSize: 11),
            ),
          ],

          // Action buttons
          const SizedBox(height: 10),
          Row(
            children: [
              if (!isCompleted)
                Expanded(
                  child: InkWell(
                    onTap: onMarkPaid,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: color.withAlpha(26),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Center(
                        child: Text('Mark Month Paid',
                            style: TextStyle(
                                color: color,
                                fontSize: 12,
                                fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
                ),
              if (!isCompleted) const SizedBox(width: 8),
              InkWell(
                onTap: onDelete,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withAlpha(26),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.delete_outline_rounded,
                      color: AppColors.accent, size: 16),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Add EMI sheet ──────────────────────────────────────────────────────────

class _AddEmiSheet extends StatefulWidget {
  final String currency;
  const _AddEmiSheet({required this.currency});

  @override
  State<_AddEmiSheet> createState() => _AddEmiSheetState();
}

class _AddEmiSheetState extends State<_AddEmiSheet> {
  final _nameCtrl = TextEditingController();
  final _lenderCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _monthsCtrl = TextEditingController();
  DateTime _startDate = DateTime.now();
  bool _isSaving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _lenderCtrl.dispose();
    _amountCtrl.dispose();
    _monthsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) return;
    final amount =
        double.tryParse(_amountCtrl.text.replaceAll(',', ''));
    final months = int.tryParse(_monthsCtrl.text);
    if (amount == null || amount <= 0 || months == null || months <= 0) {
      return;
    }

    setState(() => _isSaving = true);
    final provider = context.read<EmiProvider>();
    final ok = await provider.addEmi(
      Emi(
        id: '',
        userId: '',
        name: _nameCtrl.text.trim(),
        lender: _lenderCtrl.text.trim().isEmpty
            ? null
            : _lenderCtrl.text.trim(),
        monthlyAmount: amount,
        totalMonths: months,
        paidMonths: 0,
        startDate: _startDate,
        createdAt: DateTime.now(),
      ),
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
            Text('Add EMI',
                style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 20),
            _EmiTextField(controller: _nameCtrl, label: 'Loan name',
                hint: 'e.g. Home Loan', cs: cs),
            const SizedBox(height: 12),
            _EmiTextField(controller: _lenderCtrl, label: 'Lender (optional)',
                hint: 'e.g. HDFC Bank', cs: cs),
            const SizedBox(height: 12),
            _EmiTextField(
                controller: _amountCtrl,
                label: 'Monthly EMI (${widget.currency})',
                hint: 'e.g. 15000',
                keyboardType: TextInputType.number,
                cs: cs),
            const SizedBox(height: 12),
            _EmiTextField(
                controller: _monthsCtrl,
                label: 'Total months',
                hint: 'e.g. 240',
                keyboardType: TextInputType.number,
                cs: cs),
            const SizedBox(height: 12),
            Text('Start date',
                style: TextStyle(
                    color: cs.onSurface.withAlpha(153),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            InkWell(
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _startDate,
                  firstDate: DateTime(2010),
                  lastDate: DateTime.now(),
                );
                if (d != null) setState(() => _startDate = d);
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
                    Text(
                      DateFormat('d MMMM yyyy').format(_startDate),
                      style: TextStyle(color: cs.onSurface, fontSize: 14),
                    ),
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
                    : const Text('Add EMI',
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

class _EmiTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  final TextInputType? keyboardType;
  final ColorScheme cs;

  const _EmiTextField({
    required this.controller,
    required this.label,
    required this.hint,
    this.keyboardType,
    required this.cs,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                color: cs.onSurface.withAlpha(153),
                fontSize: 13,
                fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          style: TextStyle(color: cs.onSurface, fontSize: 15),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(color: cs.onSurface.withAlpha(77)),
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
      ],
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
          Icon(Icons.account_balance_rounded,
              size: 48, color: cs.onSurface.withAlpha(51)),
          const SizedBox(height: 16),
          Text('No EMIs tracked',
              style: TextStyle(
                  color: cs.onSurface, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('Add your active loans and track\npayment progress.',
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: cs.onSurface.withAlpha(128), fontSize: 13)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, color: Colors.white),
            label: const Text('Add EMI',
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
