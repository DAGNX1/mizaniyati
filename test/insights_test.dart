import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/services/insights.dart';
import 'package:mizaniyati/services/sms_parser.dart';
import 'package:mizaniyati/services/sms_service.dart';
import 'package:mizaniyati/utils.dart';

Txn t(String title, double a, DateTime d, {String cat = 'أخرى', bool exp = true}) =>
    Txn(title: title, amount: a, type: exp ? 'expense' : 'income', category: cat, date: d);

void main() {
  final now = DateTime(2026, 11, 27, 12);

  test('greeting', () {
    expect(greetingFor(DateTime(2026, 1, 1, 8), 'يوسف'), 'صباح الخير يوسف');
    expect(greetingFor(DateTime(2026, 1, 1, 13), 'يوسف'), 'مرحبا يوسف');
    expect(greetingFor(DateTime(2026, 1, 1, 20), 'يوسف'), 'مساء الخير يوسف');
    expect(greetingFor(DateTime(2026, 1, 1, 2), ''), 'مساء الخير');
  });

  test('subscription detection', () {
    final txns = [
      t('Netflix', 45, DateTime(2026, 8, 20)),
      t('Netflix', 45, DateTime(2026, 9, 20)),
      t('Netflix', 45, DateTime(2026, 10, 20)),
      t('Netflix', 45, DateTime(2026, 11, 20)),
      t('Panda', 30, DateTime(2026, 11, 1)),
      t('Panda', 80, DateTime(2026, 11, 8)),
    ];
    final s = detectSubscriptions(txns, now);
    expect(s.length, 1);
    expect(s.first.name, 'Netflix');
    expect(s.first.next.month, 12);
  });

  test('no subscription from random purchases', () {
    final txns = [
      t('Cafe', 20, DateTime(2026, 9, 3)),
      t('Cafe', 35, DateTime(2026, 10, 9)),
      t('Cafe', 12, DateTime(2026, 11, 15)),
    ];
    expect(detectSubscriptions(txns, now), isEmpty);
  });

  test('weekly summary', () {
    final txns = [
      t('A', 100, DateTime(2026, 11, 25), cat: 'بنزين'),
      t('B', 50, DateTime(2026, 11, 26), cat: 'مواصلات'),
      t('C', 70, DateTime(2026, 11, 15), cat: 'بنزين'),
      t('D', 500, DateTime(2026, 11, 24), cat: 'راتب', exp: false),
    ];
    final w = weeklySummary(txns, now);
    expect(w.spent, 150);
    expect(w.previous, 70);
    expect(w.topCategory, 'بنزين');
    expect(w.count, 2);
  });

  test('insights: last installment, budget, goal, eating out', () {
    final inst = Installment(
        id: 1,
        name: 'الجوال',
        totalAmount: 300,
        monthlyAmount: 100,
        months: 3,
        startDate: DateTime(2026, 9, 29));
    final pays = [
      InstallmentPayment(
          installmentId: 1, month: '2026-09', amount: 100, paidAt: DateTime(2026, 9, 29)),
      InstallmentPayment(
          installmentId: 1, month: '2026-10', amount: 100, paidAt: DateTime(2026, 10, 29)),
    ];
    final txns = [
      t('مطعم', 300, DateTime(2026, 11, 20), cat: 'مطاعم وكافيهات'),
      t('بنزين', 100, DateTime(2026, 11, 21), cat: 'بنزين'),
      t('راتب', 5000, DateTime(2026, 11, 1), cat: 'راتب', exp: false),
    ];
    final list = buildInsights(
      txns: txns,
      installments: [inst],
      payments: pays,
      budgets: {'بنزين': 110},
      goals: [const Goal(id: 'g', name: 'عربية', target: 1000, saved: 850)],
      now: now,
    );
    final texts = list.map((e) => e.text).join('\n');
    expect(texts, contains('آخر قسط'));
    expect(texts, contains('بتاكل برة'));
    expect(texts, contains('ميزانية بنزين'));
    expect(texts, contains('عربية'));
  });

  test('finished installment celebrates', () {
    final inst = Installment(
        id: 2,
        name: 'التلاجة',
        totalAmount: 200,
        monthlyAmount: 100,
        months: 2,
        startDate: DateTime(2026, 10, 5));
    final pays = [
      InstallmentPayment(installmentId: 2, month: '2026-10', amount: 100, paidAt: DateTime(2026, 10, 5)),
      InstallmentPayment(installmentId: 2, month: '2026-11', amount: 100, paidAt: DateTime(2026, 11, 20)),
    ];
    final list = buildInsights(
        txns: [], installments: [inst], payments: pays, budgets: {}, goals: [], now: now);
    expect(list.map((e) => e.text).join(), contains('الحمد لله'));
  });

  test('auto installment plans', () {
    ParsedSms ps(String b, DateTime d) =>
        parseSms(SmsMessage(id: 1, address: 'B', body: b, date: d));
    final tabby = ps('شراء انترنت بـSR 11.98 \nعبر6608;مدى\nمن0929\nلـTABBY\n25/11/26 16:15',
        DateTime(2026, 11, 25));
    final plan = autoInstallmentPlan(tabby, null, now)!;
    expect(plan.months, 4);
    expect(plan.monthlyAmount, 11.98);
    expect(plan.keyword, 'tabby');
    expect(plan.startDate, DateTime(2026, 11, 1));
    final loan = ps('خصم قسط تمويل\nالمبلغ: 1,250.00 ر.س', DateTime(2026, 11, 20));
    expect(autoInstallmentPlan(loan, null, now)!.monthlyAmount, 1250);
    final shop = ps('شراء PoS\nبـSR 5\nلـUNIVERSAL COLD', DateTime(2026, 11, 20));
    expect(autoInstallmentPlan(shop, null, now), isNull);
    expect(autoInstallmentPlan(shop, 'أقساط', now), isNotNull);
    final old = ps('شراء انترنت بـSR 9\nلـTABBY', DateTime(2026, 1, 5));
    expect(autoInstallmentPlan(old, null, now), isNull);
    // the plan then matches next month's payment
    final next = ps('شراء انترنت بـSR 11.98\nلـTABBY', DateTime(2026, 12, 25));
    expect(smsMatchesInstallment(next, plan.keyword, plan.monthlyAmount), true);
  });
}
