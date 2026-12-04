import '../utils.dart';
import '../models/models.dart';
import 'sms_parser.dart';
import 'installment_schedule.dart';
import 'notification_service.dart' show ReminderSettings, daysWord, installmentsWord;

class Goal {
  final String id;
  final String name;
  final double target;
  final double saved;
  /// Optional monthly automatic transfer from the main savings.
  final bool autoOn;
  final double autoAmount;
  final int autoDay; // 1..28, chosen by the user
  final String lastAutoMonth; // yyyy-MM of the last successful transfer
  final String lastFailMonth; // yyyy-MM of the last "not enough savings" alert
  /// active | done (completed and withdrawn) | kept (completed, money kept)
  final String status;
  final bool half; // 50% alert already sent
  final bool threeQ; // 75% alert already sent

  const Goal(
      {required this.id,
      required this.name,
      required this.target,
      required this.saved,
      this.autoOn = false,
      this.autoAmount = 0,
      this.autoDay = 1,
      this.lastAutoMonth = '',
      this.lastFailMonth = '',
      this.status = 'active',
      this.half = false,
      this.threeQ = false});

  Goal copyWith(
          {String? name,
          double? target,
          double? saved,
          bool? autoOn,
          double? autoAmount,
          int? autoDay,
          String? lastAutoMonth,
          String? lastFailMonth,
          String? status,
          bool? half,
          bool? threeQ}) =>
      Goal(
          id: id,
          name: name ?? this.name,
          target: target ?? this.target,
          saved: saved ?? this.saved,
          autoOn: autoOn ?? this.autoOn,
          autoAmount: autoAmount ?? this.autoAmount,
          autoDay: autoDay ?? this.autoDay,
          lastAutoMonth: lastAutoMonth ?? this.lastAutoMonth,
          lastFailMonth: lastFailMonth ?? this.lastFailMonth,
          status: status ?? this.status,
          half: half ?? this.half,
          threeQ: threeQ ?? this.threeQ);

  double get progress => target <= 0 ? 0 : (saved / target).clamp(0, 1);

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'target': target,
        'saved': saved,
        'autoOn': autoOn,
        'autoAmount': autoAmount,
        'autoDay': autoDay,
        'lastAutoMonth': lastAutoMonth,
        'lastFailMonth': lastFailMonth,
        'status': status,
        'half': half,
        'threeQ': threeQ,
      };

  factory Goal.fromJson(Map<String, dynamic> j) => Goal(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        target: (j['target'] as num?)?.toDouble() ?? 0,
        saved: (j['saved'] as num?)?.toDouble() ?? 0,
        autoOn: j['autoOn'] == true,
        autoAmount: (j['autoAmount'] as num?)?.toDouble() ?? 0,
        autoDay: ((j['autoDay'] as num?)?.toInt() ?? 1).clamp(1, 28),
        lastAutoMonth: (j['lastAutoMonth'] ?? '').toString(),
        lastFailMonth: (j['lastFailMonth'] ?? '').toString(),
        status: (j['status'] ?? 'active').toString(),
        half: j['half'] == true,
        threeQ: j['threeQ'] == true,
      );
}

class Insight {
  final String icon; // material icon key used by the UI
  final String text;
  final String tone; // good | warn | info
  final int? installmentId; // installment alerts get a "تم السداد" button
  final String? monthKey;
  const Insight(this.icon, this.text, this.tone,
      {this.installmentId, this.monthKey});
}

class Subscription {
  final String name;
  final double amount;
  final DateTime last;
  final DateTime next;
  final int months;
  final String key; // merchantKey, used to confirm or dismiss
  const Subscription(this.name, this.amount, this.last, this.next, this.months,
      [this.key = '']);
}

class WeeklySummary {
  final double spent;
  final double previous;
  final int count;
  final String? topCategory;
  final double topAmount;
  const WeeklySummary(
      this.spent, this.previous, this.count, this.topCategory, this.topAmount);
}

String _mk(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

WeeklySummary weeklySummary(List<Txn> txns, DateTime now) {
  final start = now.subtract(const Duration(days: 7));
  final prevStart = now.subtract(const Duration(days: 14));
  var spent = 0.0, prev = 0.0;
  var count = 0;
  final byCat = <String, double>{};
  for (final t in txns) {
    if (!t.countsExpense) continue;
    if (t.date.isAfter(start) && !t.date.isAfter(now)) {
      spent += t.amount;
      count++;
      byCat[t.category] = (byCat[t.category] ?? 0) + t.amount;
    } else if (t.date.isAfter(prevStart) && !t.date.isAfter(start)) {
      prev += t.amount;
    }
  }
  String? top;
  var topAmt = 0.0;
  byCat.forEach((k, v) {
    if (v > topAmt) {
      top = k;
      topAmt = v;
    }
  });
  return WeeklySummary(spent, prev, count, top, topAmt);
}

int _daysLeft(DateTime target, DateTime now) {
  final a = DateTime(now.year, now.month, now.day);
  final b = DateTime(target.year, target.month, target.day);
  return b.difference(a).inDays;
}

String _fmt(double v) {
  final r = v.round();
  final s = r.toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

List<Insight> buildInsights({
  required List<Txn> txns,
  required List<Installment> installments,
  required List<InstallmentPayment> payments,
  required List<Goal> goals,
  required DateTime now,
  ReminderSettings reminder = const ReminderSettings(),
}) {
  final out = <Insight>[];
  final cur = _mk(now);
  final prevMonth = DateTime(now.year, now.month - 1, 1);

  // Installments: last one, due soon, just finished.
  for (final i in installments) {
    final paid = payments
        .where((p) => p.installmentId == i.id)
        .map((p) => p.month)
        .toSet();
    if (paid.length >= i.months && i.months > 0) {
      final lastPaid = payments
          .where((p) => p.installmentId == i.id)
          .map((p) => p.paidAt)
          .fold<DateTime?>(
              null, (a, b) => a == null || b.isAfter(a) ? b : a);
      if (lastPaid != null && now.difference(lastPaid).inDays <= 30) {
        out.add(Insight('celebrate',
            'الحمد لله، خلصت قسط ${i.name}. مبروك عليك!', 'good'));
      }
      continue;
    }
    final nd = nextDueFor(i, payments, txns);
    if (nd == null) continue;
    final left = _daysLeft(nd.date, now);
    final d = dayMonth(nd.date);
    final amt = '${_fmt(i.monthlyAmount)} ${curLabel()}';
    final rest = nd.remaining - 1;
    final tail = rest > 0 ? ' باقي ${installmentsWord(rest)}.' : ' ده آخر قسط.';
    final startDay = nd.date.subtract(Duration(days: reminder.daysBefore));
    final startAt = DateTime(startDay.year, startDay.month, startDay.day,
        reminder.hour, reminder.minute);
    if (left < 0) {
      out.add(Insight(
          'alarm',
          'قسط ${i.name} $amt متأخر ${daysWord(-left)} (من $d). تم سداده؟',
          'warn',
          installmentId: i.id,
          monthKey: nd.monthKey));
    } else if (left == 0) {
      out.add(Insight('alarm', 'النهاردة قسط ${i.name} $amt.$tail', 'warn',
          installmentId: i.id, monthKey: nd.monthKey));
    } else if (reminder.on &&
        !now.isBefore(startAt) &&
        left <= reminder.daysBefore) {
      out.add(Insight('alarm',
          'قسط ${i.name} $amt يوم $d (بعد ${daysWord(left)}).$tail', 'warn',
          installmentId: i.id, monthKey: nd.monthKey));
    }
  }

  // Thursday: next week's installments in one line.
  if (reminder.on && now.weekday == DateTime.thursday) {
    var n = 0;
    var sum = 0.0;
    for (final i in installments) {
      final nd = nextDueFor(i, payments, txns);
      if (nd == null) continue;
      final left = _daysLeft(nd.date, now);
      if (left >= 1 && left <= 7) {
        n++;
        sum += i.monthlyAmount;
      }
    }
    if (n >= 2) {
      out.add(Insight('alarm',
          'الأسبوع الجاي: ${installmentsWord(n)} بإجمالي ${_fmt(sum)} ${curLabel()}.',
          'info'));
    }
  }

  // Month spending versus last month (same day range) and income.
  double sumRange(DateTime from, DateTime to, {String? cat}) {
    var s = 0.0;
    for (final t in txns) {
      if (!t.countsExpense) continue;
      if (t.date.isBefore(from) || !t.date.isBefore(to)) continue;
      if (cat != null && t.category != cat) continue;
      s += t.amount;
    }
    return s;
  }

  final monthStart = DateTime(now.year, now.month, 1);
  final dayNow = now.day;
  final prevSame = DateTime(prevMonth.year, prevMonth.month, 1);
  final prevSameEnd = DateTime(prevMonth.year, prevMonth.month, dayNow + 1);
  final spentNow = sumRange(monthStart, now.add(const Duration(days: 1)));
  final spentPrev = sumRange(prevSame, prevSameEnd);
  if (dayNow >= 5 && spentPrev > 200 && spentNow > spentPrev * 1.2) {
    final pct = ((spentNow - spentPrev) / spentPrev * 100).round();
    out.add(Insight(
        'trend_up',
        'انت بتصرف كتير الشهر ده: أعلى بـ $pct% من نفس الفترة الشهر اللي فات (${_fmt(spentNow)} ${curLabel()}).',
        'warn'));
  } else if (dayNow >= 10 && spentPrev > 200 && spentNow < spentPrev * 0.8) {
    out.add(const Insight('trend_down',
        'مصروفك الشهر ده أقل من الشهر اللي فات. كمّل كده!', 'good'));
  }

  var income = 0.0;
  for (final t in txns) {
    if (t.type == 'income' && _mk(t.date) == cur && t.category != 'استرجاع') {
      income += t.amount;
    }
  }
  if (income > 0 && spentNow > income) {
    out.add(const Insight('warning',
        'مصروف الشهر ده عدّى دخلك. راجع المصاريف الكبيرة.', 'warn'));
  }

  // Eating out.
  final foodNow = sumRange(monthStart, now.add(const Duration(days: 1)),
      cat: 'مطاعم وكافيهات');
  final foodPrev = sumRange(prevSame, prevSameEnd, cat: 'مطاعم وكافيهات');
  if (foodNow > 0 &&
      ((spentNow > 0 && foodNow / spentNow >= 0.25 && foodNow > 150) ||
          (foodPrev > 100 && foodNow > foodPrev * 1.3))) {
    out.add(Insight(
        'restaurant',
        'على فكرة، انت بتاكل برة كتير: ${_fmt(foodNow)} ${curLabel()} على المطاعم والكافيهات الشهر ده.',
        'warn'));
  }

  // Goals.
  for (final g in goals) {
    if (g.target <= 0) continue;
    if (g.progress >= 1) {
      out.add(Insight('flag', 'وصلت لهدفك "${g.name}"! ألف مبروك.', 'good'));
    } else if (g.progress >= 0.8) {
      out.add(Insight(
          'flag',
          'قربت تحقق هدفك "${g.name}": فاضل ${_fmt(g.target - g.saved)} ${curLabel()} بس.',
          'good'));
    } else if (g.progress >= 0.5) {
      out.add(Insight('flag',
          'عديت نص الطريق لهدفك "${g.name}" (${(g.progress * 100).round()}%).',
          'good'));
    }
  }

  return out;
}


const _bnplWords = ['tabby', 'تابي', 'tamara', 'تمارا'];

/// The installment plan to create for an installment payment SMS that
/// matches no existing plan, or null when it is not an installment (or the
/// plan finished long ago). Buy-now-pay-later (Tabby, Tamara) = 4 months;
/// anything else is assumed 12 months.
Installment? autoInstallmentPlan(ParsedSms p, String? cat, DateTime now) {
  if (p.amount == null || p.isExpense != true) return null;
  final merchant = (p.merchant ?? '').trim();
  final lower = merchant.toLowerCase();
  final bnpl = _bnplWords.any(lower.contains);
  final isInst = p.kind == SmsKind.loanInstallment ||
      p.category == 'أقساط' ||
      cat == 'أقساط' ||
      bnpl;
  if (!isInst) return null;
  final months = bnpl ? 4 : 12;
  final start = DateTime(p.sms.date.year, p.sms.date.month, 1);
  final end = DateTime(start.year, start.month + months, 1);
  if (end.isBefore(DateTime(now.year, now.month - 1, 1))) return null;
  final amt = p.amount!;
  final amtText = amt % 1 == 0 ? amt.toStringAsFixed(0) : amt.toString();
  return Installment(
    name: merchant.isEmpty ? 'قسط $amtText' : '$merchant $amtText',
    totalAmount: amt * months,
    monthlyAmount: amt,
    months: months,
    startDate: start,
    keyword: merchant.isNotEmpty ? lower : '',
  );
}
