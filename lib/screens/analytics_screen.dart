import 'package:flutter/material.dart';

import '../services/analytics.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import '../widgets/donut_chart.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  int _sel = 0; // 0 this month, 1 last month, 2 last 3 months, 3 last 12 months

  (DateTime, DateTime) _range(DateTime now) {
    final cur = monthStartOf(now, 0);
    final next = monthStartOf(now, 1);
    switch (_sel) {
      case 1:
        return (monthStartOf(now, -1), cur);
      case 2:
        return (monthStartOf(now, -2), next);
      case 3:
        return (monthStartOf(now, -11), next);
      default:
        return (cur, next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final labels = [
      monthName(now.month),
      monthName(monthStartOf(now, -1).month),
      '3 شهور',
      'سنة',
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('التحليل')),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final st = AppState.I;
          final (from, to) = _range(now);
          final ps = periodStats(st.txns, from, to);
          final tr = trend(st.txns, now, 6);
          final maxV = tr.fold<double>(0, (m, e) => e.value > m ? e.value : m);
          final sorted = ps.byCategory.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          final rate = ps.savingsRate;
          final prevRate = ps.prevSavingsRate;
          final change = ps.spentChange;
          final tips = smartInsights(
              st.txns, from, to, st.goals, st.savedOf, now);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Wrap(spacing: 8, runSpacing: 4, children: [
                for (var i = 0; i < labels.length; i++)
                  ChoiceChip(
                    key: ValueKey('chip-$i'),
                    label: Text(labels[i]),
                    selected: _sel == i,
                    onSelected: (_) => setState(() => _sel = i),
                  ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: _stat(
                      'المصروف',
                      money(ps.spent),
                      change == null
                          ? 'مفيش فترة قبلها للمقارنة'
                          : '${change >= 0 ? '▲' : '▼'} ${change.abs().round()}% عن الفترة اللي قبلها',
                      change == null
                          ? AppColors.textMuted
                          : (change > 0 ? AppColors.expense : AppColors.income),
                      const ValueKey('statSpent')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _stat(
                      'نسبة الادخار',
                      rate == null ? '—' : '${rate.round()}%',
                      rate == null
                          ? 'مفيش دخل في الفترة'
                          : prevRate == null
                              ? ''
                              : '${rate >= prevRate ? '▲' : '▼'} ${(rate - prevRate).abs().round()} نقاط',
                      rate == null || prevRate == null
                          ? AppColors.textMuted
                          : (rate >= prevRate
                              ? AppColors.income
                              : AppColors.expense),
                      const ValueKey('statRate')),
                ),
              ]),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('اتجاه آخر 6 شهور',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark)),
                      const SizedBox(height: 14),
                      SizedBox(
                        height: 130,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (var i = 0; i < tr.length; i++)
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    Container(
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                      height: maxV <= 0
                                          ? 4
                                          : 4 + 90 * (tr[i].value / maxV),
                                      decoration: BoxDecoration(
                                        color: i == tr.length - 1
                                            ? AppColors.primary
                                            : AppColors.primary
                                                .withValues(alpha: 0.2),
                                        borderRadius:
                                            BorderRadius.circular(8),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(monthName(tr[i].key.month),
                                        style: TextStyle(
                                            fontSize: 10,
                                            color: AppColors.textMuted)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('أين تذهب فلوسك',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark)),
                      const SizedBox(height: 12),
                      if (sorted.isEmpty)
                        Text('مفيش مصاريف في الفترة دي',
                            style: TextStyle(color: AppColors.textMuted))
                      else ...[
                        Center(
                          child: DonutChart(
                            data: sorted,
                            centerLabel: 'المصروف',
                            centerValue: money(ps.spent),
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (final e in sorted.take(6))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(children: [
                              Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                      color: categoryColor(e.key),
                                      shape: BoxShape.circle)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(e.key)),
                              Text(
                                  '${(e.value / ps.spent * 100).round()}%  •  ${money(e.value)}',
                                  style: TextStyle(
                                      color: AppColors.textMuted,
                                      fontSize: 12.5)),
                            ]),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
              if (tips.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  key: const ValueKey('tips'),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('✦ ملاحظات ذكية',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark)),
                      const SizedBox(height: 8),
                      for (final t in tips)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text('• $t',
                              style: TextStyle(color: AppColors.textDark)),
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                  'التحليل مش بيحسب الحوالات الدولية ولا تعديل الرصيد ولا التحويلات بين حساباتك.',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(String label, String value, String sub, Color subColor, Key k) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
              const SizedBox(height: 6),
              Text(value,
                  key: k,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark)),
              const SizedBox(height: 4),
              Text(sub, style: TextStyle(fontSize: 12, color: subColor)),
            ],
          ),
        ),
      );
}
