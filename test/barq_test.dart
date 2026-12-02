import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/services/insights.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/services/sms_parser.dart';
import 'package:mizaniyati/services/sms_service.dart';

SmsMessage m(int id, String b, DateTime d) =>
    SmsMessage(id: id, address: 'BANK', body: b, date: d);
DateTime t(int h, int mi) => DateTime(2026, 11, 26, h, mi);

void main() {
  intlTests();
  ownMoveTests();
  final raw = [
    m(1, 'إضافة اموال لمحفظة برق\nالمبلغ: 35.0 SAR\nالبطاقة: **6608\nفي: 2026-11-26 10:07', t(10, 7)),
    m(2, 'إضافة اموال لمحفظة برق\nالمبلغ: 16.0 SAR\nالبطاقة: **6608\nفي: 2026-11-26 10:09', t(10, 9)),
    m(3, 'حوالة صادرة دولية\nالمبلغ: 51 ر.س\nمن: YOUSSEF MOHAMED\nالى: Youssef Mohamed Youssef Mohamed\n11/26/2026 ,10:11:25 AM', t(10, 11)),
    m(4, 'ننصح بعدم مشاركة الرمز لحمايتك من الاحتيال\nالرمز:\nبطاقة:*6608\nمبلغ:SAR 35.00\nلدى:barq\nفي:26/11/26 10:06', t(10, 6)),
    m(5, 'شراء انترنت بـSR 35 \nعبر6608;مدى\nمن0929\nلـbarq\n؜26/11/26 10:08', t(10, 8)),
    m(6, 'ننصح بعدم مشاركة الرمز لحمايتك من الاحتيال\nالرمز:\nبطاقة:*6608\nمبلغ:SAR 16.00\nلدى:barq\nفي:26/11/26 10:09', t(10, 9)),
    m(7, 'شراء انترنت بـSR 16 \nعبر6608;مدى\nمن0929\nلـbarq\n؜26/11/26 10:10', t(10, 10)),
  ];

  test('wallet top-up notices are not income', () {
    expect(parseSms(raw[0]).isFinancial, false);
    expect(parseSms(raw[1]).isFinancial, false);
  });

  test('barq top-ups that add up to the transfer are pass-through; 51 counted once', () {
    final list = dedupeParsed(raw.map((e) => parseSms(e)).toList());
    final own = findOwnTransfers(list, 'YOUSSEF MOHAMED');
    var expenses = 0.0, income = 0.0;
    for (final p in list.where((p) => p.isFinancial)) {
      if (own.contains(p.sms.key)) continue;
      if (p.isExpense == true) {
        expenses += p.amount!;
      } else {
        income += p.amount!;
      }
    }
    // ignore: avoid_print
    for (final p in list) {
      print('${p.merchant} ${p.amount} own=${own.contains(p.sms.key)}');
    }
    expect(expenses, 51);
    expect(income, 0);
  });

  test('barq top-up with no transfer is still an own-account move', () {
    final list = dedupeParsed([raw[4], raw[6]].map((e) => parseSms(e)).toList());
    expect(findOwnTransfers(list, 'YOUSSEF MOHAMED').length, 2);
  });

  test('money coming back from barq to the bank is not income', () {
    final back = parseSms(m(20, 'حوالة واردة\nالمبلغ: 40 SAR\nمن: barq', t(12, 0)));
    final back2 = parseSms(m(21, 'استرجاع عملية \nبطاقة:6608;مدى\nمبلغ:10 SAR\nالتاجر:barq\nفي:26/11/26 12:05', t(12, 5)));
    expect(back.isFinancial, true);
    final own = findOwnTransfers([back, back2], 'YOUSSEF MOHAMED');
    expect(own.contains(back.sms.key), true);
    expect(own.contains(back2.sms.key), true);
  });

  test('a normal expense and a transfer abroad not via barq still count', () {
    final x = parseSms(m(9, 'حوالة صادرة دولية\nالمبلغ: 60 ر.س\nالى: A B', t(10, 11)));
    final shop = parseSms(m(10, 'شراء انترنت بـSR 12 \nعبر6608;مدى\nمن0929\nلـAMAZON\n26/11/26 10:10', t(10, 10)));
    expect(findOwnTransfers([x, shop], 'YOUSSEF MOHAMED'), isEmpty);
  });
}

void ownMoveTests() {
  test('same amount out and in on the same day between own accounts', () {
    final out = parseSms(m(30, 'حوالة داخلية صادرة بـSR 200\nمن0929\nلـ1234;بنك آخر\n26/11/26 09:00', t(9, 0)));
    final dep = parseSms(m(31, 'إيداع\nالمبلغ: 200 SAR\nمن: حسابي الثاني', t(9, 5)));
    final own = findOwnTransfers([out, dep], 'YOUSSEF MOHAMED');
    expect(own.containsAll([out.sms.key, dep.sms.key]), true);
  });
  test('different day or different amount is not matched; intl never', () {
    final out = parseSms(m(32, 'حوالة داخلية صادرة بـSR 200\nمن0929\nلـ1234;زيد\n26/11/26 23:50', t(23, 50)));
    final nextDay = parseSms(m(33, 'إيداع\nالمبلغ: 200 SAR\nمن: عمرو', DateTime(2026, 11, 27, 0, 10)));
    final other = parseSms(m(34, 'إيداع\nالمبلغ: 150 SAR\nمن: عمرو', t(23, 55)));
    final intl = parseSms(m(35, 'حوالة صادرة دولية\nالمبلغ: 150 ر.س\nالى: A B', t(23, 56)));
    expect(findOwnTransfers([out, nextDay, other, intl], 'YOUSSEF MOHAMED'), isEmpty);
  });
  test('one deposit pairs with only one transfer out', () {
    final a = parseSms(m(36, 'حوالة داخلية صادرة بـSR 100\nمن0929\nلـ1;سالم\n26/11/26 10:00', t(10, 0)));
    final b = parseSms(m(37, 'حوالة داخلية صادرة بـSR 100\nمن0929\nلـ2;ماجد\n26/11/26 10:30', t(10, 30)));
    final dep = parseSms(m(38, 'إيداع\nالمبلغ: 100 SAR\nمن: حسابي', t(10, 20)));
    final own = findOwnTransfers([a, b, dep], 'YOUSSEF MOHAMED');
    expect(own.length, 2);
  });
}

void intlTests() {
  test('international transfer is outside expense totals and weekly summary', () {
    final now = DateTime(2026, 11, 27, 12, 0);
    final intl = Txn(title: 'حوالة دولية', amount: 51, type: 'expense', category: 'تحويلات', date: now.subtract(const Duration(days: 1)), source: 'sms', smsKey: 'a');
    final shop = Txn(title: 'بقالة', amount: 20, type: 'expense', category: 'بقالة', date: now.subtract(const Duration(days: 1)));
    final person = Txn(title: 'حوالة إلى زيد', amount: 33, type: 'expense', category: 'تحويلات داخلية', date: now.subtract(const Duration(days: 2)));
    expect(intl.isIntl, true);
    expect(intl.countsExpense, false);
    expect(person.countsExpense, true);
    final w = weeklySummary([intl, shop, person], now);
    expect(w.spent, 53);
    expect(w.count, 2);
    expect(w.topCategory, 'تحويلات داخلية');
  });
}
