import '../services/money_plan.dart';
import 'allocation_screen.dart';
import '../utils/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/expense_provider.dart';
import '../models/expense.dart';
import '../models/category.dart';
import '../utils/constants.dart';

class EditExpenseScreen extends StatefulWidget {
  final Expense expense;

  const EditExpenseScreen({super.key, required this.expense});

  @override
  State<EditExpenseScreen> createState() => _EditExpenseScreenState();
}

class _EditExpenseScreenState extends State<EditExpenseScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _notesCtrl;

  late ExpenseCategory _category;
  late DateTime _date;
  bool _isSaving = false;
  bool _remember = false;
  String get _merchant => merchantKey(widget.expense.merchant);

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.expense.title);
    _amountCtrl = TextEditingController(
      text: widget.expense.grossAmount.toStringAsFixed(2),
    );
    _notesCtrl = TextEditingController(text: widget.expense.notes ?? '');
    _category = widget.expense.category;
    _date = widget.expense.date;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: AppColors.primaryStart),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _date.hour,
          _date.minute,
          _date.second,
        );
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.lightImpact();
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _isSaving = true);

    try {
      final updated = widget.expense.copyWith(
        title: _titleCtrl.text.trim(),
        merchant: widget.expense.merchant == null
            ? null
            : _titleCtrl.text.trim(),
        amount: double.parse(_amountCtrl.text.trim()),
        category: _category,
        date: _date,
        hasTime: widget.expense.hasTime,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        clearCustomCategory: _category != ExpenseCategory.other,
        reviewStatus: ExpenseReviewStatus.confirmed,
      );

      final data = context.read<ExpenseProvider>();
      final session = data.transactionImportSession;
      await data.updateExpense(updated);
      var ruleFailed = false;
      if (_remember &&
          _merchant.isNotEmpty &&
          _category != ExpenseCategory.income &&
          session == data.transactionImportSession) {
        try {
          await data.changePlan((p) => p.rules[_merchant] = _category.name);
        } catch (_) {
          ruleFailed = true;
        }
      }

      if (mounted) {
        HapticFeedback.heavyImpact();
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: ruleFailed
                ? const Text('Expense saved. Could not save merchant rule.')
                : const SavedMessage('Expense updated!'),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            margin: const EdgeInsets.all(16),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Could not save your changes on this device. Please retry.',
            ),
            backgroundColor: AppColors.accent,
          ),
        );
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Edit Expense',
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: IconButton(
          icon: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: cs.outline.withValues(alpha: 0.4)),
            ),
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: cs.onSurface.withValues(alpha: 0.6),
              size: 14,
            ),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          border: Border(
            top: BorderSide(color: cs.outline.withValues(alpha: 0.15)),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: _buildSaveButton(cs),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              _buildAmountInput(cs),
              if (widget.expense.category != ExpenseCategory.income)
                TextButton.icon(
                  icon: const Icon(Icons.call_split),
                  label: Text(
                    widget.expense.allocation == null
                        ? 'Split or record a refund'
                        : 'View payment and repayments',
                  ),
                  onPressed: _isSaving
                      ? null
                      : () async {
                          if (_titleCtrl.text != widget.expense.title ||
                              double.tryParse(_amountCtrl.text) !=
                                  widget.expense.grossAmount ||
                              _date != widget.expense.date ||
                              _category != widget.expense.category ||
                              _notesCtrl.text != (widget.expense.notes ?? '') ||
                              _remember) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Save your edits before managing this payment.',
                                ),
                              ),
                            );
                            return;
                          }
                          final changed = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => AllocationScreen(widget.expense),
                            ),
                          );
                          if (changed == true && context.mounted)
                            Navigator.pop(context);
                        },
                ),
              const SizedBox(height: 28),
              _buildSectionLabel('Category', cs),
              const SizedBox(height: 12),
              _buildCategoryGrid(cs),
              if (_merchant.isNotEmpty && _category != ExpenseCategory.income)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v),
                  title: Text(
                    'Use ${_category.label} for future payments to ${widget.expense.merchant}',
                  ),
                  subtitle: const Text(
                    'Exact merchant match on this device. Manage rules in Settings.',
                  ),
                ),
              const SizedBox(height: 24),
              _buildSectionLabel('What did you spend on?', cs),
              const SizedBox(height: 10),
              TextFormField(
                controller: _titleCtrl,
                style: TextStyle(color: cs.onSurface, fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'e.g. Lunch at Cafe',
                  prefixIcon: Icon(
                    _category.icon,
                    color: _category.color,
                    size: 18,
                  ),
                ),
                validator: (v) => v == null || v.trim().isEmpty
                    ? 'Please enter a title'
                    : null,
              ),
              const SizedBox(height: 20),
              _buildSectionLabel('Date', cs),
              const SizedBox(height: 10),
              _buildDatePicker(cs),
              const SizedBox(height: 20),
              _buildSectionLabel('Notes (optional)', cs),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 3,
                style: TextStyle(color: cs.onSurface, fontSize: 15),
                decoration: const InputDecoration(
                  hintText: 'Add any extra details...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAmountInput(ColorScheme cs) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          colors: [
            AppColors.surfaceCard,
            AppColors.surface,
            AppColors.background,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(
          color: AppColors.primaryStart.withValues(alpha: 0.35),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryStart.withValues(alpha: 0.2),
            blurRadius: 30,
            spreadRadius: -5,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          const Text(
            'AMOUNT',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 2,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShaderMask(
                shaderCallback: (b) => AppColors.goldGradient.createShader(b),
                child: const Text(
                  '₹',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w300,
                    color: Colors.white,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Flexible(
                child: IntrinsicWidth(
                  child: TextFormField(
                    controller: _amountCtrl,
                    readOnly: widget.expense.allocation != null,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: const TextStyle(
                      fontSize: 52,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: -2,
                    ),
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      fillColor: Colors.transparent,
                      hintText: '0',
                      hintStyle: TextStyle(
                        fontSize: 52,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textMuted,
                        letterSpacing: -2,
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Required';
                      if (double.tryParse(v) == null || double.parse(v) <= 0) {
                        return 'Enter valid amount';
                      }
                      return null;
                    },
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryGrid(ColorScheme cs) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: ExpenseCategory.values
          .where(
            (cat) =>
                widget.expense.allocation == null ||
                cat != ExpenseCategory.income,
          )
          .map((cat) {
            final selected = _category == cat;
            return GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _category = cat);
              },
              child: AnimatedContainer(
                duration: AppMotion.duration(context),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? cat.color.withValues(alpha: 0.15)
                      : cs.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? cat.color
                        : cs.outline.withValues(alpha: 0.3),
                    width: selected ? 1.5 : 0.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      cat.icon,
                      color: selected
                          ? cat.color
                          : cs.onSurface.withValues(alpha: 0.4),
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      cat.label,
                      style: TextStyle(
                        color: selected
                            ? cat.color
                            : cs.onSurface.withValues(alpha: 0.6),
                        fontSize: 12,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            );
          })
          .toList(),
    );
  }

  Widget _buildDatePicker(ColorScheme cs) {
    return GestureDetector(
      onTap: _selectDate,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: cs.outline.withValues(alpha: 0.3),
            width: 0.5,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 18,
              color: cs.onSurface.withValues(alpha: 0.5),
            ),
            const SizedBox(width: 12),
            Text(
              '${_date.day} ${_monthName(_date.month)} ${_date.year}',
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              color: cs.onSurface.withValues(alpha: 0.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSaveButton(ColorScheme cs) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: ElevatedButton(
        onPressed: _isSaving ? null : _save,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Ink(
          decoration: BoxDecoration(
            gradient: _isSaving
                ? LinearGradient(
                    colors: [
                      cs.onSurface.withValues(alpha: 0.1),
                      cs.onSurface.withValues(alpha: 0.1),
                    ],
                  )
                : AppColors.primaryGradient,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Container(
            alignment: Alignment.center,
            child: _isSaving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Save Changes',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: 0.3,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text, ColorScheme cs) {
    return Text(
      text,
      style: TextStyle(
        color: cs.onSurface.withValues(alpha: 0.55),
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      ),
    );
  }

  String _monthName(int m) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[m - 1];
  }
}
