/// All allocation math uses integer paise. The original debit stays immutable.
class Allocation {
  final String? groupId;
  final String? payer;
  final Map<String, String> names;
  final Map<String, int> shares;
  final List<({String member, int paise, DateTime at})> payments;
  final List<({String label, int paise, List<String> members})> items;
  const Allocation({
    this.groupId,
    this.payer,
    this.names = const {},
    this.shares = const {},
    this.payments = const [],
    this.items = const [],
  });
  static Map<String, int> equal(int total, List<String> people) {
    if (total <= 0 || people.isEmpty || people.toSet().length != people.length)
      throw ArgumentError('Invalid allocation');
    return {
      for (final (i, id) in people.indexed)
        id: total ~/ people.length + (i < total % people.length ? 1 : 0),
    };
  }

  int paid(String member) =>
      payments.where((p) => p.member == member).fold(0, (n, p) => n + p.paise);
  int personal(int gross) => (shares[payer] ?? gross) - paid('');
  int due(String member) => (shares[member] ?? 0) - paid(member);
  int get outstanding =>
      shares.keys.where((id) => id != payer).fold(0, (n, id) => n + due(id));
  int cash(int gross) => gross - payments.fold<int>(0, (n, p) => n + p.paise);
  void validate(int gross) {
    if (gross <= 0 || payments.any((p) => p.paise <= 0) || personal(gross) < 0)
      throw ArgumentError('Invalid amount');
    if (groupId == null) {
      if (shares.isNotEmpty ||
          items.isNotEmpty ||
          payments.any((p) => p.member != ''))
        throw ArgumentError('Invalid refund');
      return;
    }
    if (!shares.containsKey(payer) ||
        shares.length < 2 ||
        shares.values.fold<int>(0, (s, v) => s + v) != gross ||
        shares.keys.any((m) => !names.containsKey(m) || due(m) < 0) ||
        payments.any((p) => !shares.containsKey(p.member) || p.member == payer))
      throw ArgumentError('Invalid split');
    if (items.isNotEmpty) {
      final sums = {for (final m in shares.keys) m: 0};
      for (final item in items) {
        for (final entry in equal(item.paise, item.members).entries) {
          sums[entry.key] = sums[entry.key]! + entry.value;
        }
      }
      if (shares.keys.any((id) => shares[id] != sums[id]))
        throw ArgumentError('Items do not match');
    }
  }

  Allocation withPayments(
    List<({String member, int paise, DateTime at})> rows,
  ) => Allocation(
    groupId: groupId,
    payer: payer,
    names: names,
    shares: shares,
    items: items,
    payments: rows,
  );
  Map<String, dynamic> toJson() => {
    'group': groupId,
    'payer': payer,
    'names': names,
    'shares': shares,
    'items': [
      for (final i in items)
        {'label': i.label, 'paise': i.paise, 'members': i.members},
    ],
    'payments': [
      for (final p in payments)
        {
          'member': p.member,
          'paise': p.paise,
          'at': p.at.toUtc().toIso8601String(),
        },
    ],
  };
  factory Allocation.fromJson(Map data) => Allocation(
    groupId: data['group'],
    payer: data['payer'],
    names: Map<String, String>.from(data['names']),
    shares: Map<String, int>.from(data['shares']),
    items: [
      for (final i in data['items'])
        (
          label: i['label'] as String,
          paise: i['paise'] as int,
          members: List<String>.from(i['members']),
        ),
    ],
    payments: [
      for (final p in data['payments'])
        (
          member: p['member'] as String,
          paise: p['paise'] as int,
          at: DateTime.parse(p['at']).toLocal(),
        ),
    ],
  );
}
