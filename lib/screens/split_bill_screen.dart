import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/split_member.dart';
import '../services/split_service.dart';
import '../utils/constants.dart';
import '../utils/formatters.dart';

class SplitBillScreen extends StatefulWidget {
  const SplitBillScreen({super.key});

  @override
  State<SplitBillScreen> createState() => _SplitBillScreenState();
}

class _SplitBillScreenState extends State<SplitBillScreen> {
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final List<SplitMember> _members = [];
  
  void _addMember() {
    showDialog(
      context: context,
      builder: (context) {
        String name = '';
        String upi = '';
        return AlertDialog(
          title: const Text('Add Member'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                decoration: const InputDecoration(labelText: 'Name'),
                onChanged: (v) => name = v,
              ),
              TextField(
                decoration: const InputDecoration(labelText: 'UPI ID (Optional)'),
                onChanged: (v) => upi = v,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (name.isNotEmpty) {
                  setState(() {
                    _members.add(SplitMember(name: name, upiId: upi.isEmpty ? null : upi));
                  });
                  Navigator.pop(context);
                }
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final double amount = double.tryParse(_amountController.text) ?? 0.0;
    final double splitAmount = _members.isEmpty ? amount : amount / (_members.length + 1);

    return Scaffold(
      appBar: AppBar(
        title: Text('SPLIT BILL', style: AppTextStyles.labelCaps),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bill Details Card
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: Theme.of(context).colorScheme.outline.withAlpha(26)),
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _titleController,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    decoration: const InputDecoration(
                      hintText: 'What is this for?',
                      border: InputBorder.none,
                    ),
                  ),
                  const Divider(height: 32),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('TOTAL AMOUNT', style: AppTextStyles.labelCaps),
                      SizedBox(
                        width: 150,
                        child: TextField(
                          controller: _amountController,
                          textAlign: TextAlign.right,
                          keyboardType: TextInputType.number,
                          style: AppTextStyles.dataPoint.copyWith(fontSize: 24, color: AppColors.primaryStart),
                          decoration: const InputDecoration(
                            prefixText: '₹ ',
                            border: InputBorder.none,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('MEMBERS', style: AppTextStyles.labelCaps),
                IconButton(
                  onPressed: _addMember,
                  icon: const Icon(Icons.add_circle_outline_rounded, color: AppColors.primaryStart),
                ),
              ],
            ),
            
            // Members List
            ..._members.map((member) => _MemberRow(
              member: member, 
              splitAmount: splitAmount,
              onRemove: () => setState(() => _members.remove(member)),
            )),
            
            // Current User Row (Always present)
            _MemberRow(
              member: SplitMember(name: 'You'),
              splitAmount: splitAmount,
              isMe: true,
            ),

            const SizedBox(height: 40),
            
            // Summary Card
            if (_members.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.primaryStart.withAlpha(26),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: AppColors.primaryStart.withAlpha(51)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: AppColors.primaryStart),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        'Each person owes ${CurrencyFormatter.format(splitAmount)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.all(20),
        child: ElevatedButton(
          onPressed: () {
            // Save logic
            HapticFeedback.heavyImpact();
            Navigator.pop(context);
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryStart,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 18),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: const Text('CREATE SPLIT', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  final SplitMember member;
  final double splitAmount;
  final bool isMe;
  final VoidCallback? onRemove;

  const _MemberRow({
    required this.member, 
    required this.splitAmount, 
    this.isMe = false,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: isMe ? AppColors.primaryStart : AppColors.primaryEnd.withAlpha(51),
            child: Text(member.name[0], style: TextStyle(color: isMe ? Colors.white : AppColors.primaryEnd)),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(member.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                if (member.upiId != null)
                  Text(member.upiId!, style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurface.withAlpha(128))),
              ],
            ),
          ),
          Text(CurrencyFormatter.format(splitAmount), style: const TextStyle(fontWeight: FontWeight.bold)),
          if (!isMe)
            IconButton(
              icon: const Icon(Icons.qr_code_rounded, size: 20, color: AppColors.primaryEnd),
              onPressed: () {
                if (member.upiId != null) {
                  SplitService.launchUPIPayment(
                    upiId: member.upiId!,
                    payeeName: member.name,
                    amount: splitAmount,
                    transactionNote: 'Split Bill',
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No UPI ID for this member')));
                }
              },
            ),
          if (onRemove != null)
            IconButton(
              icon: const Icon(Icons.remove_circle_outline, size: 20, color: Colors.redAccent),
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}
