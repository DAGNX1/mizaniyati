import '../models/models.dart';
import 'insights.dart' show Goal;

/// Numbers for the analytics page. Reports never include international
/// transfers, balance adjustments or moves between the user's own accounts.
class PeriodStats {
  final double spent;
  final double income;
  final double prevSpent;
  final double prevIncome;
  final Map<String, double> byCategory;
  const PeriodStats(this.spent, this.income, this.prevSpent, this.prevIncome,
      this.byCategory);

  /// Percent of income not spent. Null when there is no income.
  double? get savingsRate =>
      income <= 0 ? null : ((income - spent) / income * 100);
  double? get prevSavingsRate =>
      prevIncome <= 0 ? null : ((prevIncome - prevSpent) / prevIncome * 100);

  /// Change of spending vs the previous period in percent. Null if none.
  double? get spentChange =>
      prevSpent <= 0 ? null : (spent - prevSpent) / prevSpent * 100;
}

DateTime monthStartOf(DateTime d, int offset) =>
    DateTime(d.year, d.month + offset, 1);

double _sum(List<Txn> txns, DateTime from, DateTime to, bool Function(Txn) f) {
  var v = 0.0;
  for (final t in txns) {
    if (!t.date.isBefore(from) && t.date.isBefore(to) && f(t)) v += t.amount;
  }
  return v;
}

double spentIn(List<Txn> txns, DateTime from, DateTime to) =>
    _sum(txns, from, to, (t) => t.countsExpense);

double incomeIn(List<Txn> txns, DateTime from, DateTime to) =>
    _sum(txns, from, to, (t) => t.type == 'income');

/// [from, to) against the period of the same length just before it.
PeriodStats periodStats(List<Txn> txns, DateTime from, DateTime to) {
  final months = (to.year - from.year) * 12 + to.month - from.month;
  final prevFrom = DateTime(from.year, from.month - months, 1);
  final cats = <String, double>{};
  for (final t in txns) {
    if (!t.date.isBefore(from) && t.date.isBefore(to) && t.countsExpense) {
      cats[t.category] = (cats[t.category] ?? 0) + t.amount;
    }
  }
  return PeriodStats(spentIn(txns, from, to), incomeIn(txns, from, to),
      spentIn(txns, prevFrom, from), incomeIn(txns, prevFrom, from), cats);
}

/// Spending of the last [n] months ending with [now]'s month, oldest first.
List<MapEntry<DateTime, double>> trend(List<Txn> txns, DateTime now, int n) {
  return [
    for (var i = n - 1; i >= 0; i--)
      MapEntry(monthStartOf(now, -i),
          spentIn(txns, monthStartOf(now, -i), monthStartOf(now, -i + 1)))
  ];
}

const _days = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// Plain sentences about the period. Only says what the data supports.
List<String> smartInsights(List<Txn> txns, DateTime from, DateTime to,
    List<Goal> goals, double Function(String) savedOf, DateTime now) {
  final out = <String>[];
  // Restaurants vs the average of the 3 months before.
  const food = 'مطاعم وكافيهات';
  double foodIn(DateTime a, DateTime b) =>
      _sum(txns, a, b, (t) => t.countsExpense && t.category == food);
  final foodNow = foodIn(from, to);
  var prev = 0.0;
  var prevMonths = 0;
  for (var i = 1; i <= 3; i++) {
    final a = DateTime(from.year, from.month - i, 1);
    final v = foodIn(a, DateTime(a.year, a.month + 1, 1));
    if (v > 0) {
      prev += v;
      prevMonths++;
    }
  }
  final months = (to.year - from.year) * 12 + to.month - from.month;
  if (foodNow > 0 && prevMonths > 0 && months == 1) {
    final avg = prev / prevMonths;
    final pct = ((foodNow - avg) / avg * 100).round();
    if (pct >= 10) {
      out.add('مصروف المطاعم أعلى $pct% من متوسطك.');
    } else if (pct <= -10) {
      out.add('مصروف المطاعم أقل ${-pct}% من متوسطك.');
    }
  }
  // Busiest weekday.
  final byDay = List<double>.filled(7, 0);
  for (final t in txns) {
    if (!t.date.isBefore(from) && t.date.isBefore(to) && t.countsExpense) {
      byDay[t.date.weekday - 1] += t.amount;
    }
  }
  var best = -1;
  for (var i = 0; i < 7; i++) {
    if (byDay[i] > 0 && (best < 0 || byDay[i] > byDay[best])) best = i;
  }
  if (best >= 0) out.add('أكتر يوم صرف: ${_days[best]}.');
  // Goal ETA from the automatic transfer.
  for (final g in goals) {
    if (g.status != 'active' || g.target <= 0) continue;
    final left = g.target - savedOf(g.id);
    if (left > 0 && g.autoOn && g.autoAmount > 0) {
      out.add(
          'بمعدلك الحالي هتوصل لهدف ${g.name} بعد ${(left / g.autoAmount).ceil()} شهر.');
      break;
    }
  }
  return out;
}
