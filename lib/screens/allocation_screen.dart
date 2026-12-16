import 'package:image_picker/image_picker.dart';
import '../services/ai_service.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/expense.dart';
import '../models/group.dart';
import '../models/allocation.dart';
import '../providers/expense_provider.dart';
import '../providers/group_provider.dart';
import '../widgets/money_form.dart';
import '../utils/motion.dart';
import 'groups_screen.dart';

class AllocationScreen extends StatefulWidget {
  final Expense expense;
  const AllocationScreen(this.expense, {super.key});
  @override
  State<AllocationScreen> createState() => _AllocationState();
}

class _AllocationState extends State<AllocationScreen> {
  Expense get row => widget.expense;
  Group? group;
  String? payer;
  final selected = <String>{};
  final items = <({String label, int paise, List<String> members})>[];
  Map<String, int>? custom;
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    if (row.allocation == null)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<GroupProvider>().loadGroups();
      });
  }

  Future<void> save(Allocation? allocation) async {
    if (busy) return;
    final data = context.read<ExpenseProvider>();
    if (!data.expenses.any(
      (e) =>
          e.id == row.id &&
          jsonEncode(e.toJson()..remove('revision')) ==
              jsonEncode(row.toJson()..remove('revision')),
    )) {
      setState(
        () => error = 'Transaction refreshed. Reopen it before making changes.',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await data.updateExpense(
        row.copyWith(
          allocation: allocation,
          clearAllocation: allocation == null,
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted)
        setState(() {
          busy = false;
          error = 'Could not save. Check the amounts and retry.';
        });
    }
  }

  Future<void> payment(String id, int max) async {
    final refund = id.isEmpty;
    final amounts = await moneyForm(
      context,
      refund ? 'Refund or reimbursement' : 'Record repayment',
      ['Amount received'],
      [(max / 100).toStringAsFixed(2)],
      (v) {
        final n = paise(v.first) ?? 0;
        return n > 0 && n <= max ? null : 'Enter up to ${money(max)}.';
      },
      help: refund
          ? 'Reduces the original expense. Only record money received that is not already entered as income.'
          : 'Record money already received. This does not initiate a payment.',
    );
    if (amounts == null || !mounted) return;
    final a = row.allocation ?? const Allocation();
    await save(
      a.withPayments([
        ...a.payments,
        (member: id, paise: paise(amounts.first)!, at: DateTime.now()),
      ]),
    );
  }

  final suggestions = <({String label, int amount})>[];
  Future<void> scanItems() async {
    if (!await agree(
          context,
          'Read a receipt photo?',
          'The selected image goes to the AI service. Cover private details first. Review every suggested amount before assigning it.',
          'Choose photo',
        ) ||
        !mounted)
      return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
        maxWidth: 1800,
      );
      if (!mounted || photo == null) return;
      final bytes = await photo.readAsBytes();
      if (!mounted) return;
      final result = await AIService.scanReceipt(
        bytes,
        photo.mimeType ?? 'image/jpeg',
      );
      if (!mounted) return;
      final lines = result?['items'];
      if (lines is! List) throw const FormatException();
      suggestions.clear();
      for (final line in lines.take(80)) {
        if (line is! Map || line['label'] is! String) continue;
        final label = (line['label'] as String).trim();
        final amount = paise(line['amount'].toString());
        if (label.isNotEmpty &&
            amount != null &&
            amount > 0 &&
            amount <= row.grossPaise)
          suggestions.add((label: label, amount: amount));
      }
      if (suggestions.isEmpty) throw const FormatException();
    } catch (_) {
      error = 'Unable to read items. You can still assign them manually.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> addItem(
    int left, {
    ({String label, int amount})? suggestion,
  }) async {
    final v = await moneyForm(
      context,
      'Receipt item',
      ['Item name', 'Amount'],
      [
        suggestion?.label ?? '',
        suggestion == null ? '' : (suggestion.amount / 100).toStringAsFixed(2),
      ],
      (v) =>
          v[0].isEmpty || (paise(v[1]) ?? 0) <= 0 || (paise(v[1]) ?? 0) > left
          ? 'Enter a name and up to ${money(left)}.'
          : null,
      name: true,
    );
    if (v == null || !mounted) return;
    final people = {...selected};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: Text('Who shared ${v.first}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final m in group!.members.where(
                (m) => selected.contains(m.id),
              ))
                CheckboxListTile(
                  title: Text(m.name),
                  value: people.contains(m.id),
                  onChanged: (on) => update(() {
                    if (on == true) {
                      people.add(m.id);
                    } else {
                      people.remove(m.id);
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: people.isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Assign'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted)
      setState(() {
        custom = null;
        if (suggestion != null) suggestions.remove(suggestion);
        items.add((
          label: v.first,
          paise: paise(v[1])!,
          members: people.toList(),
        ));
      });
  }

  Future<void> customSplit(
    Map<String, String> names,
    Map<String, int> shares,
  ) async {
    final ids = selected.toList();
    final v = await moneyForm(
      context,
      'Custom shares',
      [for (final id in ids) names[id]!],
      [for (final id in ids) (shares[id]! / 100).toStringAsFixed(2)],
      (v) =>
          v.any((s) => paise(s) == null) ||
              v.fold<int>(0, (n, s) => n + paise(s)!) != row.grossPaise
          ? 'Shares must add to ${money(row.grossPaise)}.'
          : null,
    );
    if (v != null && mounted)
      setState(
        () => custom = {for (final (i, id) in ids.indexed) id: paise(v[i])!},
      );
  }

  List<Widget> setup(GroupProvider groups) {
    final names = {
      if (group != null)
        for (final m in group!.members)
          if (selected.contains(m.id)) m.id: m.name,
    };
    final left = row.grossPaise - items.fold<int>(0, (n, i) => n + i.paise);
    final shares = items.isNotEmpty
        ? {for (final id in selected) id: 0}
        : custom ??
              (selected.isEmpty
                  ? <String, int>{}
                  : Allocation.equal(row.grossPaise, selected.toList()));
    for (final i in items) {
      for (final e in Allocation.equal(i.paise, i.members).entries) {
        shares[e.key] = shares[e.key]! + e.value;
      }
    }
    return [
      OutlinedButton(
        onPressed: () => payment('', row.grossPaise),
        child: const Text('Record refund or reimbursement'),
      ),
      const Divider(height: 36),
      Text('Split with a group', style: Theme.of(context).textTheme.titleLarge),
      const Text(
        'Choose who shared the payment, then identify yourself as the payer. Only your share counts toward spending. This is a private record in your Groups view.',
      ),
      if (groups.isLoading)
        const LinearProgressIndicator()
      else if (items.isEmpty)
        TextButton.icon(
          onPressed: () => showCreateGroupSheet(context),
          icon: const Icon(Icons.group_add_outlined),
          label: const Text('Create a group'),
        ),
      for (final g in groups.groups)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(g.name),
          subtitle: Text('${g.members.length} members'),
          trailing: Icon(
            group?.id == g.id ? Icons.check_circle : Icons.circle_outlined,
          ),
          onTap: items.isNotEmpty
              ? null
              : () => setState(() {
                  group = g;
                  payer = null;
                  custom = null;
                  selected
                    ..clear()
                    ..addAll(g.members.map((m) => m.id));
                }),
        ),
      if (group case final g?) ...[
        for (final m in g.members)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(m.name),
            value: selected.contains(m.id),
            onChanged: items.isNotEmpty
                ? null
                : (on) => setState(() {
                    custom = null;
                    if (on == true) {
                      selected.add(m.id);
                    } else {
                      selected.remove(m.id);
                      if (payer == m.id) payer = null;
                    }
                  }),
          ),
        if (selected.length >= 2) ...[
          DropdownButtonFormField<String>(
            key: ValueKey((g.id, payer)),
            initialValue: payer,
            decoration: const InputDecoration(labelText: 'I paid as'),
            items: [
              for (final entry in names.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (id) => setState(() => payer = id),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            Wrap(
              children: [
                TextButton(
                  onPressed: () => setState(() => custom = null),
                  child: const Text('Equal shares'),
                ),
                TextButton(
                  onPressed: () => customSplit(names, shares),
                  child: const Text('Custom shares'),
                ),
              ],
            ),
          for (final item in items)
            ListTile(
              title: Text('${item.label} · ${money(item.paise)}'),
              subtitle: Text(item.members.map((id) => names[id]).join(', ')),
              trailing: IconButton(
                tooltip: 'Remove item',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => items.remove(item)),
              ),
            ),
          if (left > 0 && suggestions.isEmpty)
            TextButton.icon(
              icon: const Icon(Icons.document_scanner_outlined),
              label: const Text('Read items from a photo'),
              onPressed: scanItems,
            ),
          if (left > 0 && suggestions.isNotEmpty) ...[
            const Text(
              'Check each amount before assigning. Only assigned items count.',
            ),
            for (final line in suggestions)
              ListTile(
                title: Text(line.label),
                subtitle: Text(money(line.amount)),
                onTap: () => addItem(left, suggestion: line),
                trailing: const Icon(Icons.add),
              ),
            TextButton(
              onPressed: () => setState(suggestions.clear),
              child: const Text('Dismiss suggestions'),
            ),
          ],
          if (left > 0)
            TextButton.icon(
              icon: const Icon(Icons.add),
              onPressed: () => addItem(left),
              label: Text(
                items.isEmpty
                    ? 'Assign receipt items'
                    : 'Assign remaining ${money(left)}',
              ),
            ),
          if (payer != null &&
              shares.containsKey(payer) &&
              (items.isEmpty || left == 0)) ...[
            Text(
              'You paid ${money(row.grossPaise)} · Your spending ${money(shares[payer]!)}',
            ),
            const SizedBox(height: 8),
            ProgressTrack(
              value: shares[payer]! / row.grossPaise,
              label: 'Your share',
              duration: const Duration(milliseconds: 240),
            ),
            const SizedBox(height: 8),
            Text('Others owe you ${money(row.grossPaise - shares[payer]!)}'),
          ],
          for (final entry in shares.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(names[entry.key]!),
              subtitle: Text(entry.key == payer ? 'Your share' : 'Owes you'),
              trailing: Text(money(entry.value)),
            ),
          FilledButton(
            onPressed: payer == null || items.isNotEmpty && left != 0
                ? null
                : () => save(
                    Allocation(
                      groupId: g.id,
                      payer: payer,
                      names: names,
                      shares: shares,
                      items: items,
                    ),
                  ),
            child: const Text('Save private split'),
          ),
        ],
      ],
    ];
  }

  List<Widget> detail(Allocation a) => [
    Text('Personal spending · ${money(a.personal(row.grossPaise))}'),
    Text('Net cash out · ${money(a.cash(row.grossPaise))}'),
    if (a.groupId != null) Text('Still owed · ${money(a.outstanding)}'),
    for (final entry in a.shares.entries)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(a.names[entry.key]!),
        subtitle: Text(
          entry.key == a.payer
              ? 'You paid'
              : '${money(a.due(entry.key))} outstanding',
        ),
        trailing: entry.key != a.payer && a.due(entry.key) > 0
            ? TextButton(
                onPressed: () => payment(entry.key, a.due(entry.key)),
                child: const Text('Record'),
              )
            : null,
      ),
    for (final item in a.items)
      ListTile(
        title: Text(item.label),
        subtitle: Text(item.members.map((id) => a.names[id]).join(', ')),
        trailing: Text(money(item.paise)),
      ),
    if (a.groupId == null && row.amount > 0)
      TextButton(
        onPressed: () => payment('', (row.amount * 100).round()),
        child: const Text('Record another refund'),
      ),
    for (final (i, p) in a.payments.indexed)
      ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('${a.names[p.member] ?? "Refund"} · ${money(p.paise)}'),
        subtitle: Text(DateFormat('d MMM yyyy, h:mm a').format(p.at)),
        trailing: TextButton(
          onPressed: () async {
            if (!await agree(
                  context,
                  'Undo this entry?',
                  'Remove the recorded ${money(p.paise)} from this transaction?',
                  'Undo',
                ) ||
                !mounted)
              return;
            final remaining = [...a.payments]..removeAt(i);
            await save(
              remaining.isEmpty && a.groupId == null
                  ? null
                  : a.withPayments(remaining),
            );
          },
          child: const Text('Undo'),
        ),
      ),
    if (a.payments.isEmpty)
      OutlinedButton(
        onPressed: () async {
          if (await agree(
                context,
                'Remove split?',
                'The full ${money(row.grossPaise)} will count toward your spending.',
                'Remove',
              ) &&
              mounted)
            await save(null);
        },
        child: const Text('Remove split'),
      ),
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Payment details')),
    body: AbsorbPointer(
      absorbing: busy,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(row.title, style: Theme.of(context).textTheme.titleLarge),
          Text(
            '${money(row.grossPaise)} paid',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          if (row.allocation case final a?)
            ...detail(a)
          else
            ...setup(context.watch<GroupProvider>()),
        ],
      ),
    ),
  );
}

class LinkedPaymentTile extends StatelessWidget {
  final Expense row;
  const LinkedPaymentTile(this.row, {super.key});
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.link),
    title: Text(row.title),
    subtitle: Text(
      '${money(row.grossPaise)} paid · ${money(row.allocation!.outstanding)} owed to you',
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AllocationScreen(row)),
    ),
  );
}
