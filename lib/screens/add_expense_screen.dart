import 'dart:async';
import '../utils/motion.dart';
import '../widgets/money_form.dart';
import '../widgets/expense_card.dart';
import '../utils/transitions.dart';
import 'allocation_screen.dart';
import 'edit_expense_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import '../providers/expense_provider.dart';
import '../models/category.dart';
import '../models/expense.dart';
import '../services/ai_service.dart';
import '../services/merchant_category_matcher.dart';
import '../utils/formatters.dart';

class AddExpenseScreen extends StatefulWidget {
  const AddExpenseScreen({super.key, this.initialCategory});
  final ExpenseCategory? initialCategory;
  @override
  State<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends State<AddExpenseScreen> {
  final _amount = TextEditingController();
  final _merchant = TextEditingController();
  final _notes = TextEditingController();
  final _amountFocus = FocusNode();
  final _merchantFocus = FocusNode();
  Animation<double>? _sheetAnimation;
  bool _initialFocusScheduled = false;
  bool _confirmingDiscard = false;
  late ExpenseCategory _category =
      widget.initialCategory ?? ExpenseCategory.uncategorized;
  late bool _categoryChosen = widget.initialCategory != null;
  ExpenseCategory _lastExpenseCategory = ExpenseCategory.uncategorized;
  bool _lastExpenseCategoryChosen = false;
  bool _details = false;
  bool _saving = false;
  bool _waiting = false;
  bool _retry = false;
  bool _scanning = false;
  bool _receipt = false;
  bool _allowPop = false;
  bool _dateEdited = false;
  DateTime _date = DateTime.now();
  String? _error;
  Duration get _motion => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 240);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialFocusScheduled) return;
    _initialFocusScheduled = true;
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) {
      _requestInitialFocus();
    } else {
      _sheetAnimation = animation;
      animation.addStatusListener(_onSheetStatus);
    }
  }

  void _onSheetStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _sheetAnimation?.removeStatusListener(_onSheetStatus);
    _sheetAnimation = null;
    _requestInitialFocus();
  }

  void _requestInitialFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          (ModalRoute.of(context)?.isCurrent ?? true) &&
          !_merchantFocus.hasFocus &&
          !_details) {
        _amountFocus.requestFocus();
      }
    });
  }

  void _setIncome(bool income) {
    setState(() {
      if (income) {
        _lastExpenseCategory = _category;
        _lastExpenseCategoryChosen = _categoryChosen;
        _category = ExpenseCategory.income;
        _categoryChosen = true;
      } else {
        _categoryChosen = _lastExpenseCategoryChosen;
        _category = _categoryChosen
            ? _lastExpenseCategory
            : MerchantCategoryMatcher.match(_merchant.text);
      }
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    _notes.dispose();
    _sheetAnimation?.removeStatusListener(_onSheetStatus);
    _amountFocus.dispose();
    _merchantFocus.dispose();
    super.dispose();
  }

  void _merchantChanged(String value) {
    if (!_categoryChosen)
      setState(() => _category = MerchantCategoryMatcher.match(value));
  }

  Future<void> _pickCategory() async {
    FocusScope.of(context).unfocus();
    final selected = await showModalBottomSheet<ExpenseCategory>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => _CategoryPicker(selected: _category),
    );
    if (selected != null && mounted) {
      HapticFeedback.selectionClick();
      setState(() {
        _category = selected;
        _categoryChosen = true;
      });
    }
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _date.isAfter(now) ? now : _date,
      firstDate: DateTime(2020),
      lastDate: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (!mounted) return;
    _dateEdited = true;
    setState(
      () => _date = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _date.hour,
        time?.minute ?? _date.minute,
      ),
    );
  }

  Future<void> _scan() async {
    FocusScope.of(context).unfocus();
    if (!AIService.isConfigured) {
      setState(
        () => _error =
            'Receipt scanning is not available yet. You can still enter this expense.',
      );
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'The selected image goes to the AI service for receipt scanning. Cover any private details before choosing a photo.',
              ),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() {
      _scanning = true;
      _error = null;
    });
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
      );
      if (image == null) return;
      final result = await AIService.scanReceipt(
        await image.readAsBytes(),
        'image/jpeg',
      );
      if (!mounted) return;
      if (result == null) {
        setState(
          () =>
              _error = 'Could not read the receipt. Your entry is still here.',
        );
        return;
      }
      setState(() {
        _receipt = true;
        _details = true;
        final amount = result['amount'];
        if (amount is num && amount.isFinite && amount > 0)
          _amount.text = amount.toStringAsFixed(2);
        final merchant = result['merchant'];
        if (merchant is String && merchant.trim().isNotEmpty)
          _merchant.text = merchant;
        if (!_categoryChosen) {
          final suggested = result['category'];
          _category =
              ExpenseCategory.values
                  .where((c) => c.name == suggested)
                  .firstOrNull ??
              MerchantCategoryMatcher.match(_merchant.text);
        }
        final date = DateTime.tryParse(result['date']?.toString() ?? '');
        if (date != null && date.year >= 2020 && !date.isAfter(DateTime.now()))
          _date = date;
      });
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Could not scan the receipt. Try again or enter it manually.',
        );
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _scanning) return;
    final amount = paise(_amount.text, decimalComma: true);
    if (amount == null || amount <= 0) {
      setState(
        () => _error = amount == null && _amount.text.trim().isNotEmpty
            ? 'Check the amount. Use up to two decimal places.'
            : 'Enter an amount greater than zero.',
      );
      _amountFocus.requestFocus();
      return;
    }
    setState(() {
      _saving = true;
      _retry = false;
      _error = null;
    });
    final timer = Timer(const Duration(milliseconds: 150), () {
      if (mounted && _saving && !_allowPop) setState(() => _waiting = true);
    });
    try {
      final data = context.read<ExpenseProvider>();
      final saved = await data.addExpense(
        title: _merchant.text.trim().isEmpty
            ? _category.label
            : _merchant.text.trim(),
        amount: amount / 100,
        category: _category,
        date: _date,
        merchant: _merchant.text.trim().isEmpty ? null : _merchant.text.trim(),
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        source: _receipt ? ExpenseSource.receipt : ExpenseSource.manual,
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      final income = saved.category == ExpenseCategory.income;
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pop(context);
          highlightPayment(saved.id);
        }
      });
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: SavedMessage(income ? 'Income saved' : 'Expense saved'),
          action: SnackBarAction(
            label: income ? 'View payment' : 'Split',
            onPressed: () {
              if (!navigator.mounted) return;
              final current = data.expenses
                  .where((e) => e.id == saved.id)
                  .firstOrNull;
              if (current == null) return;
              navigator.push(
                sharedAxisRoute(
                  income
                      ? EditExpenseScreen(expense: current)
                      : AllocationScreen(current),
                ),
              );
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted)
        setState(() {
          _saving = false;
          _waiting = false;
          _retry = true;
          _error = 'Could not save. Your entry is still here; please retry.';
        });
    } finally {
      timer.cancel();
    }
  }

  bool get _hasDraft =>
      _amount.text.isNotEmpty ||
      _merchant.text.isNotEmpty ||
      _notes.text.isNotEmpty ||
      (_categoryChosen && _category != widget.initialCategory) ||
      _dateEdited ||
      _receipt;

  Future<void> _close() async {
    if (_saving || _scanning || _confirmingDiscard || _allowPop) return;
    if (_hasDraft) {
      _confirmingDiscard = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Discard this entry?'),
          content: const Text('Your unsaved amount and details will be lost.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      _confirmingDiscard = false;
      if (discard != true || !mounted) return;
    }
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final income = _category == ExpenseCategory.income;
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _close();
      },
      child: Material(
        color: cs.surface,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 10, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SegmentedButton<bool>(
                          showSelectedIcon: false,
                          style: SegmentedButton.styleFrom(
                            selectedBackgroundColor: cs.primary,
                            selectedForegroundColor: cs.onPrimary,
                            foregroundColor: cs.onSurface,
                            side: BorderSide(color: cs.outlineVariant),
                          ),
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('Expense'),
                              ),
                            ),
                            ButtonSegment(
                              value: true,
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text('Income'),
                              ),
                            ),
                          ],
                          selected: {income},
                          onSelectionChanged: _saving || _scanning
                              ? null
                              : (v) => _setIncome(v.first),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Scan receipt with AI',
                      onPressed: _saving || _scanning ? null : _scan,
                      icon: const Icon(Icons.document_scanner_outlined),
                    ),
                    IconButton(
                      tooltip: 'Close entry',
                      onPressed: _saving || _scanning ? null : _close,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        key: const ValueKey('entry-amount'),
                        controller: _amount,
                        focusNode: _amountFocus,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        onSubmitted: (_) => _merchantFocus.requestFocus(),
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                        readOnly: _saving,
                        style: TextStyle(
                          fontSize: 50,
                          fontWeight: FontWeight.w500,
                          color: cs.onSurface,
                          letterSpacing: -1.5,
                        ),
                        decoration: InputDecoration(
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          labelText: 'Amount',
                          prefixStyle: TextStyle(
                            color: cs.primary,
                            fontSize: 36,
                          ),
                          prefixText: '${CurrencyFormatter.symbol} ',
                          hintText: '0',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                      TextField(
                        key: const ValueKey('entry-merchant'),
                        controller: _merchant,
                        readOnly: _saving,
                        focusNode: _merchantFocus,
                        onChanged: _merchantChanged,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _save(),
                        textCapitalization: TextCapitalization.words,
                        decoration: InputDecoration(
                          labelText: income
                              ? 'From (optional)'
                              : 'Merchant (optional)',
                          prefixIcon: const Icon(Icons.storefront_outlined),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ActionChip(
                            key: const ValueKey('category-chip'),
                            labelStyle: Theme.of(context).textTheme.labelLarge,
                            avatar: AnimatedSwitcher(
                              duration: AppMotion.duration(context),
                              transitionBuilder: (child, animation) =>
                                  ScaleTransition(
                                    scale: animation,
                                    child: child,
                                  ),
                              child: Icon(
                                _category.icon,
                                key: ValueKey(_category),
                                color: _category.color,
                                size: 18,
                              ),
                            ),
                            label: Text(
                              '${!_categoryChosen && !income && _category != ExpenseCategory.uncategorized ? 'Suggested: ' : ''}${_category.label}',
                            ),
                            onPressed: income || _saving ? null : _pickCategory,
                          ),
                          TextButton(
                            style: TextButton.styleFrom(
                              foregroundColor: cs.primary,
                            ),
                            onPressed: () =>
                                setState(() => _details = !_details),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _details ? 'Less details' : 'More details',
                                ),
                                AnimatedRotation(
                                  turns: _details ? .5 : 0,
                                  duration: _motion,
                                  child: const Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      AnimatedSize(
                        duration: _motion,
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: _details
                            ? Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Column(
                                  children: [
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: const Icon(
                                        Icons.calendar_today_outlined,
                                      ),
                                      title: const Text('Date & time'),
                                      subtitle: Text(
                                        DateFormat(
                                          'd MMM yyyy · HH:mm',
                                        ).format(_date),
                                      ),
                                      onTap: _pickDate,
                                    ),
                                    const SizedBox(height: 12),
                                    TextField(
                                      key: const ValueKey('entry-notes'),
                                      controller: _notes,
                                      readOnly: _saving,
                                      minLines: 2,
                                      maxLines: 4,
                                      decoration: const InputDecoration(
                                        labelText: 'Notes (optional)',
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    if (_receipt)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 8),
                                        child: Text(
                                          'Receipt imported. Review before saving.',
                                        ),
                                      ),
                                  ],
                                ),
                              )
                            : const SizedBox(width: double.infinity),
                      ),
                      if (_error != null)
                        Reveal(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(
                                _error!,
                                style: TextStyle(color: cs.error),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: PressFeedback(
                  child: FilledButton(
                    onPressed: _saving || _scanning ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: cs.primary,
                      foregroundColor: cs.onPrimary,
                      disabledBackgroundColor: cs.surfaceContainerHighest,
                      disabledForegroundColor: cs.onSurfaceVariant,
                      minimumSize: const Size(double.infinity, 54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: AnimatedSwitcher(
                      duration: _motion,
                      child: Text(
                        _scanning
                            ? 'Reading receipt…'
                            : _waiting
                            ? 'Saving…'
                            : _retry
                            ? 'Retry'
                            : (income ? 'Save income' : 'Save expense'),
                        key: ValueKey((_waiting, income, _retry)),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryPicker extends StatefulWidget {
  const _CategoryPicker({required this.selected});
  final ExpenseCategory selected;
  @override
  State<_CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<_CategoryPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final categories =
        [
              ExpenseCategory.uncategorized,
              ...ExpenseCategory.values.where(
                (c) =>
                    c != ExpenseCategory.uncategorized &&
                    c != ExpenseCategory.income,
              ),
            ]
            .where((c) => c.label.toLowerCase().contains(query.toLowerCase()))
            .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .64,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 12, 8),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Choose category',
                      style: TextStyle(fontSize: 20),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close category picker',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Search categories',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) => setState(() => query = value),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: categories.isEmpty
                  ? const Center(child: Text('No matching categories'))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      children: [
                        for (final category in categories)
                          ListTile(
                            key: ValueKey('category-${category.name}'),
                            selected: category == widget.selected,
                            leading: CircleAvatar(
                              backgroundColor: category.color.withValues(
                                alpha: .15,
                              ),
                              child: Icon(category.icon, color: category.color),
                            ),
                            title: Text(category.label),
                            trailing: category == widget.selected
                                ? const Icon(Icons.check_rounded)
                                : null,
                            onTap: () => Navigator.pop(context, category),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
