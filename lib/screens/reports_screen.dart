import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/bars_chart.dart';
import '../widgets/common.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  int _mode = 1; // 0 week, 1 month, 2 year
  late DateTime _weekStart;
  late DateTime _month;
  late int _year;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _year = now.year;
    _weekStart = _startOfWeek(now);
  }

  static DateTime _startOfWeek(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    return day.subtract(Duration(days: (d.weekday + 1) % 7));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Center(
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('أسبوعي')),
                  ButtonSegment(value: 1, label: Text('شهري')),
                  ButtonSegment(value: 2, label: Text('سنوي')),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
                style: ButtonStyle(
                  textStyle: WidgetStateProperty.all(const TextStyle(
                      fontFamily: 'Cairo', fontWeight: FontWeight.w600)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_mode == 2)
              _buildYearly()
            else if (_mode == 1)
              _buildMonthly()
            else
              _buildWeekly(),
          ],
        );
      },
    );
  }

  Widget _periodSelector({
    required String label,
    required VoidCallback onPrev,
    required VoidCallback? onNext,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
            onPressed: onPrev, icon: const Icon(Icons.chevron_right_rounded)),
        Text(label,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        IconButton(
            onPressed: onNext, icon: const Icon(Icons.chevron_left_rounded)),
      ],
    );
  }

  Widget _catCard(
      List<MapEntry<String, double>> sorted, double expense, double maxCat) {
    return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('المصاريف حسب التصنيف',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 12),
                if (sorted.isEmpty)
                  Text('مفيش مصاريف في الفترة دي',
                      style: TextStyle(
                          color: AppColors.textMuted, fontSize: 13))
                else
                  for (final e in sorted)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Icon(categoryIcon(e.key),
                                  size: 18, color: categoryColor(e.key)),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: Text(e.key,
                                      style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600))),
                              Text(
                                  '${money(e.value)} • ${(e.value / (expense == 0 ? 1 : expense) * 100).toStringAsFixed(0)}%',
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textMuted)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: e.value / maxCat,
                              minHeight: 6,
                              backgroundColor: AppColors.track,
                              valueColor: AlwaysStoppedAnimation(
                                  categoryColor(e.key)),
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        );
  }

  Widget _buildWeekly() {
    final now = DateTime.now();
    final from = _weekStart;
    final to = from.add(const Duration(days: 7));
    final prevFrom = from.subtract(const Duration(days: 7));
    final isCurrent = !_startOfWeek(now).isAfter(from);
    final (income, expense) = AppState.I.rangeSummary(from, to);
    final (prevIncome, prevExpense) = AppState.I.rangeSummary(prevFrom, from);
    final transfers = AppState.I.transfersTotal(from, to);
    final cats = AppState.I.categoryTotalsRange(from, to);
    final sorted = cats.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxCat = sorted.isEmpty ? 1.0 : sorted.first.value;
    final days = <(double, double)>[];
    const dn = ['سبت', 'أحد', 'اثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة'];
    for (var i = 0; i < 7; i++) {
      days.add(AppState.I.rangeSummary(
          from.add(Duration(days: i)), from.add(Duration(days: i + 1))));
    }
    String d(DateTime x) => '${x.day}/${x.month}';
    final last = to.subtract(const Duration(days: 1));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _periodSelector(
          label: '${d(from)} - ${d(last)}',
          onPrev: () => setState(
              () => _weekStart = _weekStart.subtract(const Duration(days: 7))),
          onNext: isCurrent
              ? null
              : () => setState(
                  () => _weekStart = _weekStart.add(const Duration(days: 7))),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _StatCard(
                label: 'الدخل',
                value: money(income),
                color: AppColors.income),
            const SizedBox(width: 10),
            _StatCard(
                label: 'المصاريف',
                value: money(expense),
                color: AppColors.expense),
            const SizedBox(width: 10),
            _StatCard(
                label: 'الصافي',
                value: money(income - expense),
                color: income - expense >= 0
                    ? AppColors.primary
                    : AppColors.expense),
          ],
        ),
        if (transfers > 0) ...[
          const SizedBox(height: 6),
          Text('تحويلات بين حساباتك (${money(transfers)}) مش محسوبة دخل ولا مصروف',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        ],
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الأسبوع يوم بيوم',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 14),
                GroupedBars(data: days, labels: dn, height: 150),
                const SizedBox(height: 10),
                Text(
                  'مقارنة بالأسبوع اللي فات: مصاريفك ${changeLabel(expense, prevExpense)} • دخلك ${changeLabel(income, prevIncome)}',
                  style:
                      TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _catCard(sorted, expense, maxCat),
      ],
    );
  }

  Widget _buildMonthly() {
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    final prev = DateTime(_month.year, _month.month - 1);
    final (income, expense) =
        AppState.I.monthSummary(_month.year, _month.month);
    final (prevIncome, prevExpense) =
        AppState.I.monthSummary(prev.year, prev.month);
    final cats = AppState.I.categoryTotals(_month.year, _month.month);
    final sorted = cats.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxCat = sorted.isEmpty ? 1.0 : sorted.first.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _periodSelector(
          label: monthLabel(_month),
          onPrev: () =>
              setState(() => _month = DateTime(_month.year, _month.month - 1)),
          onNext: isCurrent
              ? null
              : () => setState(
                  () => _month = DateTime(_month.year, _month.month + 1)),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _StatCard(
                label: 'الدخل',
                value: money(income),
                color: AppColors.income),
            const SizedBox(width: 10),
            _StatCard(
                label: 'المصاريف',
                value: money(expense),
                color: AppColors.expense),
            const SizedBox(width: 10),
            _StatCard(
                label: 'الصافي',
                value: money(income - expense),
                color: income - expense >= 0
                    ? AppColors.primary
                    : AppColors.expense),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('مقارنة بالشهر اللي فات',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 14),
                GroupedBars(
                  data: [(prevIncome, prevExpense), (income, expense)],
                  labels: [monthName(prev.month), monthName(_month.month)],
                  height: 140,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _LegendDot(color: AppColors.income, label: 'دخل'),
                    const SizedBox(width: 14),
                    _LegendDot(color: AppColors.primary, label: 'مصاريف'),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'مصاريفك ${changeLabel(expense, prevExpense)} • دخلك ${changeLabel(income, prevIncome)}',
                  style: TextStyle(
                      fontSize: 12.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _catCard(sorted, expense, maxCat),
      ],
    );
  }

  Widget _buildYearly() {
    final now = DateTime.now();
    final series = AppState.I.yearSeries(_year);
    final yearExpense = AppState.I.yearTotal(_year, type: 'expense');
    final yearIncome = AppState.I.yearTotal(_year, type: 'income');
    final prevExpense = AppState.I.yearTotal(_year - 1, type: 'expense');
    final prevIncome = AppState.I.yearTotal(_year - 1, type: 'income');

    var topMonth = 0, lowMonth = 0;
    for (var i = 0; i < 12; i++) {
      if (series[i].$2 > series[topMonth].$2) topMonth = i;
      if (series[i].$2 < series[lowMonth].$2) lowMonth = i;
    }

    const shortMonths = [
      'ينا', 'فبر', 'مار', 'أبر', 'ماي', 'يون',
      'يول', 'أغس', 'سبت', 'أكت', 'نوف', 'ديس',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _periodSelector(
          label: '$_year',
          onPrev: () => setState(() => _year--),
          onNext: _year >= now.year ? null : () => setState(() => _year++),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _StatCard(
                label: 'دخل السنة',
                value: money(yearIncome),
                color: AppColors.income),
            const SizedBox(width: 10),
            _StatCard(
                label: 'مصاريف السنة',
                value: money(yearExpense),
                color: AppColors.expense),
            const SizedBox(width: 10),
            _StatCard(
                label: 'الصافي',
                value: money(yearIncome - yearExpense),
                color: yearIncome - yearExpense >= 0
                    ? AppColors.primary
                    : AppColors.expense),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('شهر بشهر',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 14),
                GroupedBars(
                  data: series,
                  labels: shortMonths,
                  height: 170,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _LegendDot(color: AppColors.income, label: 'دخل'),
                    const SizedBox(width: 14),
                    _LegendDot(color: AppColors.primary, label: 'مصاريف'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ملخص السنة',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 10),
                _SummaryRow(
                    label: 'مقارنة بـ ${_year - 1} (مصاريف)',
                    value: changeLabel(yearExpense, prevExpense)),
                _SummaryRow(
                    label: 'مقارنة بـ ${_year - 1} (دخل)',
                    value: changeLabel(yearIncome, prevIncome)),
                if (yearExpense > 0) ...[
                  _SummaryRow(
                      label: 'أعلى شهر صرف',
                      value:
                          '${monthName(topMonth + 1)} (${money(series[topMonth].$2)})'),
                  _SummaryRow(
                      label: 'أقل شهر صرف',
                      value:
                          '${monthName(lowMonth + 1)} (${money(series[lowMonth].$2)})'),
                  _SummaryRow(
                      label: 'متوسط الصرف الشهري',
                      value: money(yearExpense / 12)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatCard(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 11.5, color: AppColors.textMuted)),
              const SizedBox(height: 4),
              FittedBox(
                child: Text(value,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: color)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
            width: 10,
            height: 10,
            decoration:
                BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(
                fontSize: 12, color: AppColors.textMuted)),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13, color: AppColors.textMuted)),
          Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark)),
        ],
      ),
    );
  }
}
