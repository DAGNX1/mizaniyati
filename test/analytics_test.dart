import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/screens/analytics_screen.dart';
import 'package:mizaniyati/services/analytics.dart';
import 'package:mizaniyati/services/insights.dart';
import 'package:mizaniyati/state/app_state.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

Txn t(String title, double a, String type, String cat, DateTime d) =>
    Txn(title: title, amount: a, type: type, category: cat, date: d);

void main() {
  final now = DateTime(2026, 12, 10);
  final txns = [
    t('راتب', 6000, 'income', 'راتب', DateTime(2026, 12, 1)),
    t('بقالة', 1000, 'expense', 'بقالة', DateTime(2026, 12, 3)), // Thursday
    t('مطعم', 400, 'expense', 'مطاعم وكافيهات', DateTime(2026, 12, 4)),
    t('حوالة', 5000, 'expense', 'تحويلات', DateTime(2026, 12, 5)), // intl, excluded
    t('تعديل', -150, 'adjustment', 'تعديل الرصيد', DateTime(2026, 12, 6)),
    t('بين حساباتي', 700, 'transfer', 'تحويلات', DateTime(2026, 12, 6)),
    t('راتب', 5000, 'income', 'راتب', DateTime(2026, 11, 1)),
    t('بقالة', 1250, 'expense', 'بقالة', DateTime(2026, 11, 3)),
    t('مطعم', 200, 'expense', 'مطاعم وكافيهات', DateTime(2026, 11, 4)),
  ];

  test('period stats exclude intl, adjustments and own transfers', () {
    final ps = periodStats(txns, DateTime(2026, 12, 1), DateTime(2027, 1, 1));
    expect(ps.spent, 1400);
    expect(ps.income, 6000);
    expect(ps.prevSpent, 1450);
    expect(ps.savingsRate!.round(), 77);
    expect(ps.prevSavingsRate!.round(), 71);
    expect(ps.spentChange!.round(), -3);
    expect(ps.byCategory.length, 2);
  });

  test('no income means no savings rate; no previous means no change', () {
    final ps = periodStats([t('a', 10, 'expense', 'x', DateTime(2026, 12, 2))],
        DateTime(2026, 12, 1), DateTime(2027, 1, 1));
    expect(ps.savingsRate, isNull);
    expect(ps.spentChange, isNull);
  });

  test('trend has 6 months oldest first', () {
    final tr = trend(txns, now, 6);
    expect(tr.length, 6);
    expect(tr.last.value, 1400);
    expect(tr[4].value, 1450);
    expect(tr.first.key, DateTime(2026, 7, 1));
  });

  test('insights: restaurants vs average, weekday, goal ETA', () {
    final goals = [
      const Goal(id: 'g', name: 'سيارة', target: 10000, saved: 0, autoOn: true, autoAmount: 1000, autoDay: 1)
    ];
    final tips = smartInsights(txns, DateTime(2026, 12, 1), DateTime(2027, 1, 1),
        goals, (_) => 4000, now);
    expect(tips.join('\n'), contains('المطاعم أعلى 100%'));
    expect(tips.join('\n'), contains('الخميس'));
    expect(tips.join('\n'), contains('بعد 6 شهر'));
  });

  testWidgets('analytics page renders and chips switch period', (tester) async {
    AppState.I.txns = [
      for (final x in txns) x,
    ];
    AppState.I.goals = [];
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AnalyticsScreen(),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('statSpent')), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byKey(ValueKey('chip-$i')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('statRate')), findsOneWidget);
    }
    await tester.binding.setSurfaceSize(null);
  });
}
