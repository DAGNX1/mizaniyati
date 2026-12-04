import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../services/installment_schedule.dart';
import '../services/notification_service.dart' show installmentsWord;

import '../state/app_state.dart';
import 'analytics_screen.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/bars_chart.dart';
import '../widgets/common.dart';
import '../widgets/donut_chart.dart';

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
  final GlobalKey _shotKey = GlobalKey();
  bool _sharing = false;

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
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                key: const ValueKey('openAnalytics'),
                leading: const Icon(Icons.insights_rounded,
                    color: AppColors.primary),
                title: const Text('التحليل الذكي',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('نسبة الادخار، الاتجاه، وملاحظات'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const AnalyticsScreen())),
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
      List<MapEntry<String, double>> sorted, double expense, double maxCat,
      {required DateTime from, required DateTime to}) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('المصاريف حسب التصنيف',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            const SizedBox(height: 12),
            if (sorted.isEmpty)
              Text('مفيش مصاريف في الفترة دي',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13))
            else ...[
              Center(
                child: DonutChart(
                  data: sorted,
                  centerLabel: 'المصاريف',
                  centerValue: money(expense),
                ),
              ),
              const SizedBox(height: 14),
              for (final e in sorted)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _showCategory(e.key, from, to),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                                color: categoryColor(e.key),
                                shape: BoxShape.circle)),
                        const SizedBox(width: 8),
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
                                fontSize: 12.5, color: AppColors.textMuted)),
                        Icon(Icons.chevron_left_rounded,
                            size: 18, color: AppColors.textMuted),
                      ],
                    ),
                  ),
                ),
              Text('دوس على أي تصنيف تشوف عملياته',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
            ],
          ],
        ),
      ),
    );
  }

  void _showCategory(String cat, DateTime from, DateTime to) {
    final items = AppState.I.txns
        .where((t) =>
            t.countsExpense &&
            t.category == cat &&
            !t.date.isBefore(from) &&
            t.date.isBefore(to))
        .toList();
    final total = items.fold<double>(0, (s, t) => s + t.amount);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppColors.handle,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 14),
            Text('$cat • ${money(total)} ${curLabel()}',
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [for (final t in items) TxnTile(txn: t)],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Plain sentences about what changed versus the previous period.
  List<String> _sentences(
      Map<String, double> cur, Map<String, double> prev, String vs) {
    final out = <String>[];
    final names = cur.keys.toList()
      ..sort((a, b) => cur[b]!.compareTo(cur[a]!));
    for (final c in names.take(6)) {
      final p = prev[c] ?? 0;
      final v = cur[c]!;
      if (p < 20 || v < 20) continue;
      final pct = ((v - p) / p * 100).round();
      if (pct.abs() < 15) continue;
      out.add(pct > 0
          ? 'صرفت على $c $pct% أكتر من $vs'
          : 'صرفت على $c ${-pct}% أقل من $vs');
      if (out.length == 3) break;
    }
    return out;
  }

  Widget _infoCard(IconData icon, String title, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        child: ListTile(
          leading: Icon(icon, color: AppColors.primary),
          title: Text(title,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
          subtitle: Text(text, style: const TextStyle(height: 1.6)),
        ),
      ),
    );
  }

  Widget _sentencesCard(List<String> lines) {
    if (lines.isEmpty) return const SizedBox.shrink();
    return _infoCard(Icons.insights_rounded, 'إيه اللي اتغيّر',
        lines.map((l) => '• $l').join('\n'));
  }

  /// How much can be spent per day until the end of the month.
  Widget _dailyCard() {
    final now = DateTime.now();
    final daysLeft = DateTime(now.year, now.month + 1, 0).day - now.day + 1;
    final bal = AppState.I.availableBalance;
    final text = bal <= 0
        ? 'رصيدك المتاح خلص. راجع مصاريفك لحد آخر الشهر (فاضل $daysLeft يوم).'
        : 'تقدر تصرف حوالي ${money((bal / daysLeft).floorToDouble())} ${curLabel()} في اليوم لحد آخر الشهر (فاضل $daysLeft يوم، والمتاح ${money(bal)} ${curLabel()}).';
    return _infoCard(Icons.today_rounded, 'كام أصرف في اليوم', text);
  }

  /// Installments: share of income and when the last one ends.
  Widget _installmentsCard(double income) {
    final s = AppState.I;
    var monthly = 0.0;
    var n = 0;
    DateTime? lastEnd;
    for (final i in s.installments) {
      final nd = s.nextDueOf(i);
      if (nd == null) continue;
      n++;
      monthly += i.monthlyAmount;
      final end = addMonthsKeepDay(nd.date, nd.remaining - 1);
      if (lastEnd == null || end.isAfter(lastEnd)) lastEnd = end;
    }
    if (n == 0) return const SizedBox.shrink();
    final share = income > 0
        ? ' (${(monthly / income * 100).round()}% من دخل الشهر)'
        : '';
    return _infoCard(
        Icons.payments_rounded,
        'الأقساط',
        'عليك ${installmentsWord(n)} جاري بإجمالي ${money(monthly)} ${curLabel()} في الشهر$share. آخر قسط بيخلص ${monthLabel(lastEnd!)}.');
  }

  /// International transfers have their own section; they are not part of
  /// the expense totals above.
  Widget _intlCard(DateTime from, DateTime to) {
    final items = AppState.I.txns
        .where((t) => t.isIntl && !t.date.isBefore(from) && t.date.isBefore(to))
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    if (items.isEmpty) return const SizedBox.shrink();
    final total = items.fold<double>(0, (s, t) => s + t.amount);
    return _infoCard(
        Icons.public_rounded,
        'حوالات دولية',
        'حولت للخارج ${money(total)} ${curLabel()} في ${items.length == 1 ? 'حوالة' : '${items.length} حوالات'}. دي مش محسوبة في المصاريف.');
  }

  Future<void> _shareReport() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      final b = _shotKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (b == null) return;
      final img = await b.toImage(pixelRatio: 2.5);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) return;
      await const MethodChannel('mizaniyati/native').invokeMethod('saveImage', {
        'name':
            'mizaniyati-report-${_month.year}-${_month.month.toString().padLeft(2, '0')}.png',
        'base64': base64Encode(data.buffer.asUint8List()),
        'share': true,
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('معرفتش أطلّع صورة التقرير')));
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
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
        _catCard(sorted, expense, maxCat, from: from, to: to),
      ],
    );
  }

  /// Top categories: this month (solid) against last month (grey).
  List<Widget> _catCompare(
      Map<String, double> cur, Map<String, double> prev) {
    final top = (cur.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .take(4)
        .toList();
    if (top.isEmpty) return const [];
    var maxV = 1.0;
    for (final e in top) {
      if (e.value > maxV) maxV = e.value;
      if ((prev[e.key] ?? 0) > maxV) maxV = prev[e.key]!;
    }
    Widget bar(double v, Color c, double h) => ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (v / maxV).clamp(0.0, 1.0),
            minHeight: h,
            color: c,
            backgroundColor: AppColors.track,
          ),
        );
    return [
      const SizedBox(height: 16),
      Divider(height: 1, color: AppColors.line),
      const SizedBox(height: 12),
      Row(children: [
        _LegendDot(color: AppColors.primary, label: 'الشهر ده'),
        const SizedBox(width: 14),
        _LegendDot(color: AppColors.handle, label: 'الشهر اللي فات'),
      ]),
      for (final e in top)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                    child: Text(e.key,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600))),
                Text('${money(e.value)} / ${money(prev[e.key] ?? 0)}',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textMuted)),
              ]),
              const SizedBox(height: 6),
              bar(e.value, AppColors.primary, 8),
              const SizedBox(height: 3),
              bar(prev[e.key] ?? 0, AppColors.handle, 5),
            ],
          ),
        ),
    ];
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
    final prevCats = AppState.I.categoryTotals(prev.year, prev.month);
    final from = DateTime(_month.year, _month.month, 1);
    final to = DateTime(_month.year, _month.month + 1, 1);
    final left = income - expense;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton.icon(
            onPressed: _sharing ? null : _shareReport,
            icon: const Icon(Icons.ios_share_rounded, size: 18),
            label: Text(_sharing ? 'بجهّز الصورة...' : 'شارك التقرير كصورة'),
          ),
        ),
        RepaintBoundary(
          key: _shotKey,
          child: Container(
            color: AppColors.background,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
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
                ..._catCompare(cats, prevCats),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _infoCard(
            Icons.account_balance_wallet_rounded,
            'ملخص الشهر',
            'دخلك ${money(income)} ${curLabel()} وصرفت ${money(expense)}، فاضل ${money(left)} ${curLabel()}. مصاريفك ${changeLabel(expense, prevExpense)} من الشهر اللي فات.'),
        _sentencesCard(_sentences(cats, prevCats, 'الشهر اللي فات')),
        if (_month.year == DateTime.now().year &&
            _month.month == DateTime.now().month)
          _dailyCard(),
        _installmentsCard(income),
        _intlCard(from, to),
        _catCard(sorted, expense, maxCat, from: from, to: to),
              ],
            ),
          ),
        ),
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
