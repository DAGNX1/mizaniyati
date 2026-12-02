import '../models/models.dart';

/// When the next installment of a plan is due, worked out from the dates
/// the earlier payments were really made (bank SMS dates).
class NextDue {
  final DateTime date;

  /// 'monthly': same day every month (1/10 then 1/11).
  /// 'days30': a fixed 30 days between payments.
  final String cadence;

  /// True when the cadence is a default because there is not enough
  /// history (zero or one dated payment) to compare.
  final bool assumed;

  /// The first month of the plan that is still unpaid ("yyyy-MM").
  final String monthKey;

  /// How many installments are still unpaid (including this one).
  final int remaining;

  const NextDue(this.date, this.cadence, this.assumed, this.monthKey,
      this.remaining);

  String get cadenceLabel => cadence == 'days30' ? 'كل 30 يوم' : 'شهري';
}

DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// [d] plus [n] calendar months, keeping the day (clamped to month end).
DateTime addMonthsKeepDay(DateTime d, int n, {int? day}) {
  final want = day ?? d.day;
  final first = DateTime(d.year, d.month + n, 1);
  final last = DateTime(first.year, first.month + 1, 0).day;
  return DateTime(first.year, first.month, want > last ? last : want);
}

/// Dates of the payments really made (bank message dates), oldest first.
List<DateTime> realPaymentDates(
    Installment inst, List<InstallmentPayment> payments, List<Txn> txns) {
  final byKey = <String, DateTime>{
    for (final t in txns)
      if (t.smsKey != null) t.smsKey!: t.date,
  };
  final out = <DateTime>[];
  for (final p in payments) {
    if (p.installmentId != inst.id || p.source != 'sms') continue;
    final d = (p.smsKey != null ? byKey[p.smsKey] : null) ?? p.paidAt;
    out.add(_dayOnly(d));
  }
  out.sort();
  return out;
}

/// Decides monthly versus every-30-days by comparing the dates.
(String cadence, bool assumed) detectCadence(List<DateTime> dates) {
  if (dates.length < 2) return ('monthly', true);
  final sameDay = dates.map((d) => d.day).toSet().length == 1;
  final endOfMonth = dates.every(
      (d) => d.day >= 28 && d.day == DateTime(d.year, d.month + 1, 0).day);
  if (sameDay || endOfMonth) return ('monthly', false);
  final gaps = <int>[];
  for (var i = 1; i < dates.length; i++) {
    gaps.add(dates[i].difference(dates[i - 1]).inDays);
  }
  if (gaps.every((g) => g == 30)) return ('days30', false);
  return ('monthly', false);
}

NextDue? nextDueFor(
    Installment inst, List<InstallmentPayment> payments, List<Txn> txns) {
  if (inst.id == null || inst.months <= 0) return null;
  final paid = payments
      .where((p) => p.installmentId == inst.id)
      .map((p) => p.month)
      .toSet();
  final unpaid = inst.monthKeys().where((k) => !paid.contains(k)).toList();
  if (unpaid.isEmpty) return null;

  final dates = realPaymentDates(inst, payments, txns);
  final (cadence, assumed) = detectCadence(dates);

  DateTime due;
  if (dates.isNotEmpty) {
    final last = dates.last;
    if (cadence == 'days30') {
      due = last.add(const Duration(days: 30));
    } else {
      final count = <int, int>{};
      for (final d in dates) {
        count[d.day] = (count[d.day] ?? 0) + 1;
      }
      var best = last.day;
      var bestN = 0;
      count.forEach((k, v) {
        if (v > bestN || (v == bestN && k == last.day)) {
          best = k;
          bestN = v;
        }
      });
      due = addMonthsKeepDay(last, 1, day: best);
    }
  } else {
    due = addMonthsKeepDay(inst.startDate, paid.length);
  }
  return NextDue(_dayOnly(due), cadence, assumed, unpaid.first, unpaid.length);
}

String shortDate(DateTime d) => '${d.day}/${d.month}/${d.year}';
String dayMonth(DateTime d) => '${d.day}/${d.month}';
