/// A subscription the user added by hand. Nothing is detected on its own.
/// Each month its amount is reserved until it is marked paid.
class ManualSub {
  final String id;
  final String name;
  final double amount;
  final int day; // day of the month it is charged (1..31)
  final String paidMonth; // 'yyyy-MM' of the last month marked paid
  const ManualSub({
    required this.id,
    required this.name,
    required this.amount,
    required this.day,
    this.paidMonth = '',
  });

  static String monthKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  /// The charge day inside [month] (31 becomes the last day of short months).
  DateTime dueIn(int year, int month) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day > last ? last : day);
  }

  bool paidFor(DateTime now) => paidMonth == monthKey(now);

  /// The charge date that matters now: this month's while unpaid, else next month's.
  DateTime nextDue(DateTime now) {
    if (!paidFor(now)) return dueIn(now.year, now.month);
    return dueIn(now.year, now.month + 1);
  }

  ManualSub copyWith({String? name, double? amount, int? day, String? paidMonth}) =>
      ManualSub(
        id: id,
        name: name ?? this.name,
        amount: amount ?? this.amount,
        day: day ?? this.day,
        paidMonth: paidMonth ?? this.paidMonth,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'amount': amount, 'day': day, 'paid': paidMonth};

  static ManualSub? fromJson(Object? j) {
    if (j is! Map) return null;
    final amount = (j['amount'] as num?)?.toDouble();
    final day = (j['day'] as num?)?.toInt();
    if (j['id'] == null || amount == null || day == null) return null;
    return ManualSub(
      id: j['id'].toString(),
      name: (j['name'] ?? '').toString(),
      amount: amount,
      day: day.clamp(1, 31),
      paidMonth: (j['paid'] ?? '').toString(),
    );
  }
}
