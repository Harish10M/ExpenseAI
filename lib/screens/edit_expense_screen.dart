import '../services/money_plan.dart';
import '../app_theme.dart';
import '../utils/formatters.dart';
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

class _EditExpenseScreenState extends State<EditExpenseScreen>
    with TickerProviderStateMixin {
  bool? _dark;
  final _amountFocus = FocusNode();
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  late final _drift = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  );
  bool _entered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (reduce) {
      _intro.value = 1;
      _drift.stop();
    } else {
      if (!_entered) _intro.forward();
      if (!_drift.isAnimating) _drift.repeat(reverse: true);
    }
    _entered = true;
  }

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
    _amountFocus.dispose();
    _intro.dispose();
    _drift.dispose();
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: _date.isBefore(DateTime(2020)) ? _date : DateTime(2020),
      lastDate: _date.isAfter(DateTime.now()) ? _date : DateTime.now(),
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
          _date.millisecond,
          _date.microsecond,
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

  Future<void> _split() async {
    if (_titleCtrl.text != widget.expense.title ||
        double.tryParse(_amountCtrl.text) != widget.expense.grossAmount ||
        _date != widget.expense.date ||
        _category != widget.expense.category ||
        _notesCtrl.text != (widget.expense.notes ?? '') ||
        _remember) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Save your edits before managing this payment.'),
        ),
      );
      return;
    }
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AllocationScreen(widget.expense)),
    );
    if (changed == true && context.mounted) Navigator.pop(context);
  }

  Future<void> _chooseCategory(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final cs = Theme.of(context).colorScheme;
    final picked = await showModalBottomSheet<ExpenseCategory>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      backgroundColor: cs.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheet) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * .84,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('Choose category', style: _heading),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(sheet),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 20),
                  children: [
                    for (final cat in ExpenseCategory.values)
                      if (widget.expense.allocation == null ||
                          cat != ExpenseCategory.income)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                          ),
                          leading: _badge(cs, cat.icon, cat),
                          selected: cat == _category,
                          title: Text(cat.label),
                          trailing: cat == _category
                              ? Icon(Icons.check_rounded, color: cs.primary)
                              : null,
                          onTap: () => Navigator.pop(sheet, cat),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || picked == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      _category = picked;
      if (picked == ExpenseCategory.income) _remember = false;
    });
  }

  static const _heading = TextStyle(
    fontSize: 23,
    fontWeight: FontWeight.w600,
    letterSpacing: -.6,
  );
  static const _categoryColors = {
    ExpenseCategory.food: Color(0xffd04a36),
    ExpenseCategory.transport: Color(0xff3678ca),
    ExpenseCategory.entertainment: Color(0xff8851cb),
    ExpenseCategory.shopping: Color(0xff6457bd),
    ExpenseCategory.bills: Color(0xffad6911),
    ExpenseCategory.health: Color(0xffc04771),
    ExpenseCategory.education: Color(0xff278073),
    ExpenseCategory.income: Color(0xff15865e),
  };
  Widget _badge(ColorScheme cs, IconData icon, [ExpenseCategory? category]) {
    final color = _categoryColors[category] ?? const Color(0xff74748a);
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: category == null
            ? cs.primaryContainer
            : Color.alphaBlend(color.withValues(alpha: .13), cs.surface),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(
        icon,
        size: 21,
        color: category == null
            ? cs.primary
            : Color.lerp(color, cs.onSurface, .25),
      ),
    );
  }

  Widget _enter(int delay, Widget child) {
    final progress = _intro.drive(
      CurveTween(
        curve: Interval(
          delay / 600,
          (delay + 470) / 600,
          curve: const Cubic(.2, .75, .25, 1),
        ),
      ),
    );
    return FadeTransition(
      opacity: progress,
      child: AnimatedBuilder(
        animation: progress,
        child: child,
        builder: (_, child) => Transform.translate(
          offset: Offset(0, 16 * (1 - progress.value)),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = _dark ?? Theme.of(context).brightness == Brightness.dark;
    final base = dark ? AppTheme.darkTheme : AppTheme.lightTheme;
    final scheme = base.colorScheme.copyWith(
      primary: dark ? const Color(0xffc2a2ff) : const Color(0xff6136b6),
      primaryContainer: dark
          ? const Color(0xff302541)
          : const Color(0xffefe9fe),
      onSurface: dark ? const Color(0xfffaf9ff) : const Color(0xff141928),
      onSurfaceVariant: dark
          ? const Color(0xffb8b7ca)
          : const Color(0xff535e76),
      surface: dark ? const Color(0xff17171c) : Colors.white,
      outlineVariant: dark ? const Color(0xff30303b) : const Color(0xffe6e8f1),
    );
    return AnimatedTheme(
      data: base.copyWith(
        colorScheme: scheme,
        inputDecorationTheme: const InputDecorationThemeData(
          filled: false,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
        ),
        scaffoldBackgroundColor: dark
            ? const Color(0xff08080b)
            : const Color(0xfff5f7fc),
      ),
      duration: AppMotion.duration(context),
      child: Builder(builder: (context) => _screen(context, dark)),
    );
  }

  Widget _screen(BuildContext context, bool dark) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bg = theme.scaffoldBackgroundColor;
    final small = TextStyle(
      fontSize: 13,
      height: 1.5,
      color: cs.onSurfaceVariant,
    );
    final normal = TextStyle(fontSize: 16, height: 1.35, color: cs.onSurface);
    final divider = Divider(height: 1, color: cs.outlineVariant);
    Widget field(
      String label,
      TextEditingController controller, {
      bool notes = false,
    }) => Semantics(
      label: label,
      child: TextFormField(
        controller: controller,
        style: normal,
        maxLines: notes ? 3 : 1,
        minLines: 1,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration.collapsed(
          hintText: notes ? 'Add a note' : 'Enter description',
          hintStyle: normal.copyWith(color: cs.onSurfaceVariant),
        ),
        validator: notes
            ? null
            : (v) =>
                  v == null || v.trim().isEmpty ? 'Please enter a title' : null,
      ),
    );
    Widget row(
      IconData icon,
      String label,
      Widget content, {
      ExpenseCategory? category,
      IconData? trailing,
      VoidCallback? tap,
    }) => InkWell(
      onTap: tap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            _badge(cs, icon, category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: small),
                  content,
                ],
              ),
            ),
            if (trailing != null)
              Icon(trailing, size: 19, color: cs.onSurfaceVariant),
          ],
        ),
      ),
    );
    Widget panel(Widget child) => Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(21),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: child,
      ),
    );
    return Scaffold(
      appBar: AppBar(
        backgroundColor: bg,
        toolbarHeight: 68,
        titleSpacing: 0,
        leadingWidth: 70,
        systemOverlayStyle: dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.maybePop(context),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 17,
            color: cs.onSurface,
          ),
        ),
        title: Text(
          'Edit expense',
          style: _heading.copyWith(color: cs.onSurface),
        ),
        actions: [
          IconButton(
            tooltip: 'Switch theme',
            onPressed: () => setState(() => _dark = !dark),
            icon: Icon(
              dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Form(
                key: _formKey,
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _enter(0, _amount(context, small)),
                      const SizedBox(height: 14),
                      _enter(
                        70,
                        panel(
                          Column(
                            children: [
                              row(
                                Icons.storefront_outlined,
                                'Description',
                                field('Description', _titleCtrl),
                              ),
                              divider,
                              row(
                                _category.icon,
                                'Category',
                                Reveal(
                                  key: ValueKey(_category),
                                  child: Text(_category.label, style: normal),
                                ),
                                category: _category,
                                trailing: Icons.chevron_right_rounded,
                                tap: () => _chooseCategory(context),
                              ),
                              divider,
                              row(
                                Icons.calendar_today_outlined,
                                'Date',
                                Text(
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatCompactDate(_date),
                                  style: normal,
                                ),
                                trailing: Icons.calendar_month_outlined,
                                tap: () => _selectDate(context),
                              ),
                              divider,
                              row(
                                Icons.sticky_note_2_outlined,
                                'Notes',
                                field('Notes', _notesCtrl, notes: true),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_merchant.isNotEmpty &&
                          _category != ExpenseCategory.income) ...[
                        const SizedBox(height: 14),
                        _enter(
                          130,
                          panel(
                            SwitchListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 7,
                              ),
                              title: Text(
                                'Remember this category',
                                style: TextStyle(
                                  fontSize: 15,
                                  color: cs.onSurface,
                                ),
                              ),
                              subtitle: Text(
                                'Use ${_category.label} for future payments to ${widget.expense.merchant} on this device.',
                                style: small,
                              ),
                              activeTrackColor: cs.primary,
                              inactiveTrackColor: const Color(0xff999fb1),
                              activeThumbColor: cs.surface,
                              inactiveThumbColor: cs.surface,
                              trackOutlineColor: const WidgetStatePropertyAll(
                                Colors.transparent,
                              ),
                              value: _remember,
                              onChanged: _isSaving
                                  ? null
                                  : (v) => setState(() => _remember = v),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 21),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  foregroundColor: bg,
                  minimumSize: const Size(double.infinity, 56),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                onPressed: _isSaving ? null : _save,
                child: _isSaving
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Save changes',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _amount(BuildContext context, TextStyle small) {
    final cs = Theme.of(context).colorScheme;
    final locked = widget.expense.allocation != null;
    final split = widget.expense.category != ExpenseCategory.income;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [
            cs.surface,
            cs.brightness == Brightness.dark
                ? const Color(0xff372b4f)
                : const Color(0xffe2d8f7),
          ],
        ),
        border: Border.all(color: cs.primary.withValues(alpha: .22)),
        borderRadius: BorderRadius.circular(24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _EditWave(_drift, cs.primary)),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(19, 18, 19, split ? 0 : 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Amount', style: small),
                LayoutBuilder(
                  builder: (context, box) =>
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _amountCtrl,
                        builder: (context, value, _) {
                          final length =
                              value.text.length +
                              CurrencyFormatter.symbol.length;
                          final amountStyle = TextStyle(
                            fontSize:
                                ((box.maxWidth - 52) /
                                        (.63 *
                                            length *
                                            MediaQuery.textScalerOf(
                                              context,
                                            ).scale(1)))
                                    .clamp(16, 46)
                                    .toDouble(),
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                            letterSpacing: -1.7,
                            color: cs.onSurface,
                          );
                          return Row(
                            children: [
                              Text(
                                CurrencyFormatter.symbol,
                                style: amountStyle,
                              ),
                              Expanded(
                                child: TextFormField(
                                  focusNode: _amountFocus,
                                  controller: _amountCtrl,
                                  readOnly: locked,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  style: amountStyle,
                                  decoration: const InputDecoration.collapsed(
                                    hintText: '0',
                                  ),
                                  validator: (v) {
                                    final amount = double.tryParse(
                                      v?.trim() ?? '',
                                    );
                                    if (amount == null ||
                                        !amount.isFinite ||
                                        amount <= 0)
                                      return 'Enter a valid amount';
                                    return null;
                                  },
                                ),
                              ),
                              if (!locked)
                                IconButton(
                                  tooltip: 'Edit amount',
                                  onPressed: () => _amountFocus.requestFocus(),
                                  icon: Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: cs.primary,
                                  ),
                                )
                              else
                                Icon(
                                  Icons.lock_outline_rounded,
                                  size: 18,
                                  color: cs.onSurfaceVariant,
                                ),
                            ],
                          );
                        },
                      ),
                ),
                const SizedBox(height: 12),
                if (split) ...[
                  Divider(
                    height: 1,
                    color: cs.onSurface.withValues(alpha: .12),
                  ),
                  InkWell(
                    onTap: _isSaving ? null : _split,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Icon(
                            Icons.call_split_rounded,
                            color: cs.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              locked
                                  ? 'View payment and repayments'
                                  : 'Split or record a refund',
                              style: TextStyle(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: cs.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditWave extends CustomPainter {
  _EditWave(this.progress, this.color) : super(repaint: progress);
  final Animation<double> progress;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final t = Curves.easeInOut.transform(progress.value);
    final paint = Paint()
      ..color = color.withValues(alpha: .24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .65;
    canvas.save();
    canvas.scale(size.width / 350, size.height / 160);
    canvas.translate(175 + 9 * t, 80 + 6 * t);
    canvas.scale(1 + .1 * t);
    canvas.translate(-175, -80);
    for (var i = 0.0; i < 28; i++) {
      canvas.drawPath(
        Path()
          ..moveTo(136, 133)
          ..cubicTo(245, 134 + i, 254, -58 + i * 4, 385, 16 + i),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EditWave old) =>
      old.color != color || old.progress != progress;
}
