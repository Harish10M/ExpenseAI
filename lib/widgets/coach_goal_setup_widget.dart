import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/coach_provider.dart';
import '../services/supabase_service.dart';
import '../services/salary_service.dart';
import '../utils/constants.dart';

class CoachGoalSetupWidget extends StatefulWidget {
  final bool isEditing;
  final VoidCallback? onCancel;

  const CoachGoalSetupWidget({
    super.key,
    this.isEditing = false,
    this.onCancel,
  });

  @override
  State<CoachGoalSetupWidget> createState() => _CoachGoalSetupWidgetState();
}

class _CoachGoalSetupWidgetState extends State<CoachGoalSetupWidget> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _targetController = TextEditingController();
  final _incomeController = TextEditingController();

  final _foodController = TextEditingController();
  final _transportController = TextEditingController();
  final _entertainmentController = TextEditingController();

  DateTime? _selectedDeadline;
  double _monthlyIncome = 50000.0;
  double _foodEstimate = 10000.0;
  double _transportEstimate = 5000.0;
  double _entertainmentEstimate = 5000.0;
  bool _isLoadingLatestSalary = true;

  @override
  void initState() {
    super.initState();
    final provider = context.read<CoachProvider>();
    
    // Pre-fill fields if we have a current goal/profile
    if (provider.currentGoal != null) {
      _nameController.text = provider.currentGoal!.goalName;
      _targetController.text = provider.currentGoal!.targetAmount.toStringAsFixed(0);
      _selectedDeadline = provider.currentGoal!.deadline;
    }

    if (provider.coachProfile != null) {
      _monthlyIncome = provider.coachProfile!.monthlyIncome ?? 50000.0;
      _foodEstimate = provider.coachProfile!.foodEstimate ?? 10000.0;
      _transportEstimate = provider.coachProfile!.transportEstimate ?? 5000.0;
      _entertainmentEstimate = provider.coachProfile!.entertainmentEstimate ?? 5000.0;
      _isLoadingLatestSalary = false;
    } else {
      _loadLatestSalary();
    }

    _incomeController.text = _monthlyIncome.toStringAsFixed(0);
    _foodController.text = _foodEstimate.toStringAsFixed(0);
    _transportController.text = _transportEstimate.toStringAsFixed(0);
    _entertainmentController.text = _entertainmentEstimate.toStringAsFixed(0);

    // Track text changes to update sliders
    _incomeController.addListener(_onIncomeTextChanged);
    _foodController.addListener(_onFoodTextChanged);
    _transportController.addListener(_onTransportTextChanged);
    _entertainmentController.addListener(_onEntertainmentTextChanged);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _targetController.dispose();
    _incomeController.removeListener(_onIncomeTextChanged);
    _incomeController.dispose();
    _foodController.removeListener(_onFoodTextChanged);
    _foodController.dispose();
    _transportController.removeListener(_onTransportTextChanged);
    _transportController.dispose();
    _entertainmentController.removeListener(_onEntertainmentTextChanged);
    _entertainmentController.dispose();
    super.dispose();
  }

  Future<void> _loadLatestSalary() async {
    final userId = SupabaseService.client.auth.currentUser?.id;
    if (userId != null) {
      try {
        final salary = await SalaryService.latestSalary(userId);
        if (salary != null && mounted) {
          setState(() {
            _monthlyIncome = salary;
            _incomeController.text = salary.toStringAsFixed(0);
          });
        }
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _isLoadingLatestSalary = false;
      });
    }
  }

  void _onIncomeTextChanged() {
    final val = double.tryParse(_incomeController.text);
    if (val != null && val >= 0 && val <= 1000000) {
      if (val != _monthlyIncome) {
        setState(() {
          _monthlyIncome = val;
        });
      }
    }
  }

  void _onFoodTextChanged() {
    final val = double.tryParse(_foodController.text);
    if (val != null && val >= 0 && val <= 200000) {
      if (val != _foodEstimate) {
        setState(() {
          _foodEstimate = val;
        });
      }
    }
  }

  void _onTransportTextChanged() {
    final val = double.tryParse(_transportController.text);
    if (val != null && val >= 0 && val <= 200000) {
      if (val != _transportEstimate) {
        setState(() {
          _transportEstimate = val;
        });
      }
    }
  }

  void _onEntertainmentTextChanged() {
    final val = double.tryParse(_entertainmentController.text);
    if (val != null && val >= 0 && val <= 200000) {
      if (val != _entertainmentEstimate) {
        setState(() {
          _entertainmentEstimate = val;
        });
      }
    }
  }

  Future<void> _selectDeadline(BuildContext context) async {
    final now = DateTime.now();
    final initialDate = _selectedDeadline ?? now.add(const Duration(days: 90));
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate.isBefore(now.add(const Duration(days: 1)))
          ? now.add(const Duration(days: 1))
          : initialDate,
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 3650)), // 10 years
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: isDark
                ? const ColorScheme.dark(
                    primary: AppColors.primaryStart,
                    onPrimary: Colors.white,
                    surface: AppColors.surfaceCard,
                    onSurface: Colors.white,
                  )
                : const ColorScheme.light(
                    primary: AppColors.primaryStart,
                    onPrimary: Colors.white,
                    surface: Colors.white,
                    onSurface: AppColors.lightText,
                  ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDeadline = picked;
      });
    }
  }

  int _calculateMonthsRemaining() {
    if (_selectedDeadline == null) return 0;
    final diff = _selectedDeadline!.difference(DateTime.now()).inDays;
    return (diff / 30.0).ceil();
  }

  void _submitForm() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDeadline == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a target deadline date.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final name = _nameController.text.trim();
    final target = double.parse(_targetController.text);
    final provider = context.read<CoachProvider>();
    final messenger = ScaffoldMessenger.of(context);

    try {
      if (widget.isEditing) {
        await provider.changeGoal(
          goalName: name,
          targetAmount: target,
          deadline: _selectedDeadline!,
          monthlyIncome: _monthlyIncome,
          food: provider.dataSource == 'self_reported' ? _foodEstimate : null,
          transport: provider.dataSource == 'self_reported' ? _transportEstimate : null,
          entertainment: provider.dataSource == 'self_reported' ? _entertainmentEstimate : null,
        );
      } else {
        await provider.setupGoal(
          goalName: name,
          targetAmount: target,
          deadline: _selectedDeadline!,
          monthlyIncome: _monthlyIncome,
          food: provider.dataSource == 'self_reported' ? _foodEstimate : null,
          transport: provider.dataSource == 'self_reported' ? _transportEstimate : null,
          entertainment: provider.dataSource == 'self_reported' ? _entertainmentEstimate : null,
        );
      }

      if (mounted && widget.onCancel != null) {
        widget.onCancel!();
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Error saving savings goal: $e'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<CoachProvider>();
    final isTier3 = provider.dataSource == 'self_reported';

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryStart.withAlpha(64),
                    blurRadius: 16,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.psychology, color: Colors.white, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    widget.isEditing ? 'EDIT SAVINGS GOAL' : 'AI SAVINGS COACH',
                    style: AppTextStyles.labelCaps.copyWith(color: Colors.white70),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.isEditing
                        ? 'Update your details to adapt the AI savings plan.'
                        : 'Set a target goal. Our AI Coach will design a hyper-personalized plan to keep you on track.',
                    style: AppTextStyles.bodyStandard.copyWith(color: Colors.white.withAlpha(230)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Form Fields Box
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceCard : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark ? AppColors.surfaceBorder.withAlpha(77) : AppColors.lightBorder.withAlpha(128),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('GOAL DETAILS', style: AppTextStyles.labelCaps),
                  const SizedBox(height: 16),

                  // Goal Name
                  TextFormField(
                    controller: _nameController,
                    decoration: InputDecoration(
                      labelText: 'What are you saving for?',
                      hintText: 'e.g. Dream Wedding, New Car, Emergency Fund',
                      prefixIcon: const Icon(Icons.flag_rounded),
                      filled: true,
                      fillColor: isDark ? Colors.black.withAlpha(51) : AppColors.lightSurfaceLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter a goal name';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Target Amount
                  TextFormField(
                    controller: _targetController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Savings Target Amount',
                      hintText: '0',
                      prefixIcon: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          AppStrings.currency,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white70 : AppColors.lightTextMuted,
                          ),
                        ),
                      ),
                      filled: true,
                      fillColor: isDark ? Colors.black.withAlpha(51) : AppColors.lightSurfaceLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter a savings target';
                      }
                      final val = double.tryParse(value);
                      if (val == null || val <= 0) {
                        return 'Please enter a valid amount greater than 0';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),

                  // Deadline Date Picker Button
                  const Text('DEADLINE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey)),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () => _selectDeadline(context),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.black.withAlpha(51) : AppColors.lightSurfaceLow,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_month_rounded, color: AppColors.primaryStart),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _selectedDeadline == null
                                  ? 'Select deadline date'
                                  : '${_selectedDeadline!.day}/${_selectedDeadline!.month}/${_selectedDeadline!.year} (${_calculateMonthsRemaining()} months left)',
                              style: TextStyle(
                                color: _selectedDeadline == null
                                    ? Colors.grey
                                    : (isDark ? Colors.white : AppColors.lightText),
                              ),
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down, color: Colors.grey),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Monthly Income Section (Always fully editable)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceCard : Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: isDark ? AppColors.surfaceBorder.withAlpha(77) : AppColors.lightBorder.withAlpha(128),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('MONTHLY INCOME', style: AppTextStyles.labelCaps),
                      if (_isLoadingLatestSalary)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.5),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Pre-filled from salary history if logged, otherwise set your typical monthly take-home.',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey : AppColors.lightTextMuted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 100,
                        child: TextFormField(
                          controller: _incomeController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: InputDecoration(
                            prefixText: AppStrings.currency,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: AppColors.primaryStart,
                      inactiveTrackColor: AppColors.primaryStart.withAlpha(51),
                      thumbColor: AppColors.primaryStart,
                      overlayColor: AppColors.primaryStart.withAlpha(31),
                    ),
                    child: Slider(
                      value: _monthlyIncome.clamp(0.0, 500000.0),
                      min: 0.0,
                      max: 500000.0,
                      divisions: 100,
                      label: '${AppStrings.currency}${_monthlyIncome.toStringAsFixed(0)}',
                      onChanged: (val) {
                        setState(() {
                          _monthlyIncome = val;
                          _incomeController.text = val.toStringAsFixed(0);
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Tier 3 Category Estimates (Self reported estimates)
            if (isTier3) ...[
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceCard : Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isDark ? AppColors.surfaceBorder.withAlpha(77) : AppColors.lightBorder.withAlpha(128),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('MONTHLY SPENDING ESTIMATES', style: AppTextStyles.labelCaps),
                    const SizedBox(height: 8),
                    Text(
                      'Since you have less than a week of transaction logs, estimate your typical monthly budgets to help Gemini tailor your plan.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey : AppColors.lightTextMuted,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Food Estimate
                    _buildEstimateSlider(
                      title: '🍔 Food & Dining',
                      value: _foodEstimate,
                      controller: _foodController,
                      max: 100000,
                      onChanged: (val) {
                        setState(() {
                          _foodEstimate = val;
                          _foodController.text = val.toStringAsFixed(0);
                        });
                      },
                      color: AppColors.food,
                    ),
                    const SizedBox(height: 16),

                    // Transport Estimate
                    _buildEstimateSlider(
                      title: '🚗 Commute & Transit',
                      value: _transportEstimate,
                      controller: _transportController,
                      max: 100000,
                      onChanged: (val) {
                        setState(() {
                          _transportEstimate = val;
                          _transportController.text = val.toStringAsFixed(0);
                        });
                      },
                      color: AppColors.transport,
                    ),
                    const SizedBox(height: 16),

                    // Entertainment Estimate
                    _buildEstimateSlider(
                      title: '🍿 Leisure & Entertainment',
                      value: _entertainmentEstimate,
                      controller: _entertainmentController,
                      max: 100000,
                      onChanged: (val) {
                        setState(() {
                          _entertainmentEstimate = val;
                          _entertainmentController.text = val.toStringAsFixed(0);
                        });
                      },
                      color: AppColors.entertainment,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: provider.isLoading ? null : _submitForm,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryStart,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 4,
                  shadowColor: AppColors.primaryStart.withAlpha(102),
                ),
                child: provider.isLoading
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text('Designing Plan with AI...', style: TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(widget.isEditing ? Icons.save : Icons.auto_awesome),
                          const SizedBox(width: 10),
                          Text(
                            widget.isEditing ? 'UPDATE SAVINGS GOAL' : 'GENERATE AI SAVINGS PLAN',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, letterSpacing: 0.5),
                          ),
                        ],
                      ),
              ),
            ),

            if (widget.isEditing && widget.onCancel != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: TextButton(
                  onPressed: widget.onCancel,
                  child: const Text('Cancel & Go Back', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                ),
              ),
            ],
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _buildEstimateSlider({
    required String title,
    required double value,
    required TextEditingController controller,
    required double max,
    required ValueChanged<double> onChanged,
    required Color color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            SizedBox(
              width: 90,
              child: TextFormField(
                controller: controller,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  prefixText: AppStrings.currency,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                textAlign: TextAlign.right,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            activeTrackColor: color,
            inactiveTrackColor: color.withAlpha(51),
            thumbColor: color,
            overlayColor: color.withAlpha(31),
          ),
          child: Slider(
            value: value.clamp(0.0, max),
            min: 0.0,
            max: max,
            divisions: 50,
            label: '${AppStrings.currency}${value.toStringAsFixed(0)}',
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
