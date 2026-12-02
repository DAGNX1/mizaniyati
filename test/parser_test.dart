import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/services/sms_parser.dart';
import 'package:mizaniyati/services/sms_service.dart';

SmsMessage m(int id, String b, [DateTime? d]) => SmsMessage(
    id: id, address: 'BANK', body: b, date: d ?? DateTime(2026, 11, 26, 18, 0));

void main() {
  test('samples', () {
    final cases = <String, (bool, double?, bool?, String?, String?)>{
      'شراء PoS\nعبر6608;مدى-جوجل باي\nبـSR 5\nلـUNIVERSAL COLD\n26/11/26 18:11':
          (true, 5, true, 'UNIVERSAL COLD', null),
      'استرجاع عملية \nبطاقة:6608;مدى\nمبلغ:1 SAR\nالتاجر:Keeta\nفي:25/11/26 16:14':
          (true, 1, false, 'Keeta', 'استرجاع'),
      'شراء انترنت بـSR 11.98 \nعبر6608;مدى\nمن0929\nلـTABBY\n؜25/11/26 16:15':
          (true, 11.98, true, 'TABBY', 'أقساط'),
      'شراء PoS\nعبر6608;مدى-جوجل باي\nبـSR 8\nلـTayyibah Suppli\n26/11/25 14:33':
          (true, 8, true, 'Tayyibah Suppli', 'بقالة'),
      'حوالة داخلية صادرة بـSR 33\nمن0929\nلـ3142;مصطفى حسن\n26/11/17 14:41':
          (true, 33, true, 'حوالة إلى مصطفى حسن', 'تحويلات داخلية'),
      'شراء PoS\nعبر6608;مدى-جوجل باي\nبـSR 80.99\nلـHyper AlWafa\n26/11/12 20:02':
          (true, 80.99, true, 'Hyper AlWafa', 'بقالة'),
      'تفويض عبر الانترنت\nبطاقة:6608;مدى\nمن0929\nمبلغ:SR 24.50\nلدى:Jeeny\nفي:26/11/3 17:28':
          (true, 24.5, true, 'Jeeny', 'مواصلات'),
      'رمز مؤقت:2807\nلـ :تحويل داخلي - التطبيق\nالمبلغ:SAR 2,300.00':
          (false, null, null, null, null),
      'عزيزي العميل، تمت عملية التحويل الدولي بمبلغ 51 SAR بنجاح. رقم المعاملةRMT261126-107HLVPAGR':
          (true, 51, true, 'حوالة دولية', 'تحويلات'),
      'حوالة صادرة دولية\nالمبلغ: 51 ر.س\nمن: YOUSSEF MOHAMED\nالى: Youssef Mohamed Youssef Mohamed\n11/26/2026 ,10:11:25 AM':
          (true, 51, true, 'حوالة دولية إلى Youssef Mohamed Youssef Mohamed', 'تحويلات'),
      'حوالة واردة راتب\nالمبلغ: ١٠٬٥٠٠ ر.س\nمن: شركة الاختبار\nالرصيد: 20,000 SAR':
          (true, 10500, false, 'شركة الاختبار', 'راتب'),
      'سحب صراف آلي\nمبلغ: 500 SAR\nالرصيد: 3,000 SAR':
          (true, 500, true, 'سحب نقدي', 'نقد'),
      'خصم قسط تمويل\nالمبلغ: 1,250.00 ر.س':
          (true, 1250, true, 'قسط تمويل', 'أقساط'),
      'عرض خاص! خصم 50% على كل المنتجات استخدم كود SAVE':
          (false, null, null, null, null),
      'رصيدك الحالي 4,000 SAR': (false, null, null, null, null),
    };
    var i = 0;
    cases.forEach((body, exp) {
      final p = parseSms(m(i++, body));
      expect(p.isFinancial, exp.$1, reason: body);
      if (exp.$1) {
        expect(p.amount, exp.$2, reason: body);
        expect(p.isExpense, exp.$3, reason: body);
        if (exp.$4 != null) expect(p.merchant, exp.$4, reason: body);
        if (exp.$5 != null) expect(p.category, exp.$5, reason: body);
      }
    });
    expect(parseSms(m(99, 'شراء PoS\nبـSR 5\nلـUNIVERSAL COLD')).needsCategory,
        true);
  });

  test('dedupe', () {
    final a = parseSms(m(
        1,
        'عزيزي العميل، تمت عملية التحويل الدولي بمبلغ 51 SAR بنجاح',
        DateTime(2026, 11, 26, 10, 11)));
    final b = parseSms(m(2, 'حوالة صادرة دولية\nالمبلغ: 51 ر.س\nالى: X Y',
        DateTime(2026, 11, 26, 10, 12)));
    final c = parseSms(m(3, 'تفويض عبر الانترنت\nمبلغ:SR 24.50\nلدى:Jeeny',
        DateTime(2026, 11, 3, 17, 28)));
    final d = parseSms(m(4, 'شراء انترنت بـSR 24.50\nلـJeeny',
        DateTime(2026, 11, 3, 17, 30)));
    expect(dedupeParsed([a, b, c, d]).length, 2);
  });

  test('merchant fallbacks and unnamed', () {
    final a = parseSms(m(1, 'شراء انترنت\nبـSR 40\nمن0929\nAMAZON SA\n26/11/20 10:00'));
    expect(a.merchant, 'AMAZON SA');
    expect(a.category, 'تسوق');
    final b = parseSms(m(2, 'شراء PoS بـSR 15 لـCOFFEE HOUSE في 26/11/20'));
    expect(b.merchant, 'COFFEE HOUSE');
    expect(b.category, 'مطاعم وكافيهات');
    final c = parseSms(m(3, 'شراء PoS\nعبر6608;مدى\nبـSR 9\n26/11/20 10:00'));
    expect(c.isFinancial, true);
    expect(c.merchant, isNull);
    expect(c.needsCategory, true);
  });

  test('own transfers and international', () {
    final out = parseSms(m(
        1, 'حوالة داخلية صادرة بـSR 500\nمن0929\nلـ1234;يوسف محمد علي\n26/11/17 14:41',
        DateTime(2026, 11, 17, 14, 41)));
    final inn = parseSms(m(
        2, 'حوالة واردة\nالمبلغ: 500 SAR\nمن: يوسف محمد علي',
        DateTime(2026, 11, 17, 14, 42)));
    final other = parseSms(m(
        3, 'حوالة داخلية صادرة بـSR 33\nمن0929\nلـ3142;مصطفى حسن',
        DateTime(2026, 11, 17, 15, 0)));
    final intl = parseSms(m(
        4, 'حوالة صادرة دولية\nالمبلغ: 51 ر.س\nمن: YOUSSEF MOHAMED\nالى: Youssef Mohamed',
        DateTime(2026, 11, 17, 16, 0)));
    expect(intl.international, true);
    final own = findOwnTransfers([out, inn, other, intl], 'يوسف');
    expect(own.contains(out.sms.key), true);
    expect(own.contains(inn.sms.key), true);
    expect(own.contains(other.sms.key), false);
    expect(own.contains(intl.sms.key), false);
    expect(parseSms(m(5, 'حوالة داخلية صادرة بـSR 33\nلـمصطفى حسن')).international, false);
  });

  test('currency filter', () {
    const egp = 'شراء PoS\nبـ EGP 250\nلـCARREFOUR';
    expect(parseSms(m(1, egp)).isFinancial, false);
    expect(parseSms(m(2, egp), 'EGP').isFinancial, true);
    expect(parseSms(m(3, 'شراء بمبلغ 100 جنيه لدى سبينيس')).isFinancial, false);
    expect(parseSms(m(4, 'شراء بمبلغ 100 جنيه لدى سبينيس'), 'EGP').amount, 100);
    expect(parseSms(m(5, 'شراء PoS\nبـSR 5\nلـX'), 'EGP').isFinancial, false);
    expect(parseSms(m(6, 'purchase USD 12.5 at AMAZON'), 'USD').amount, 12.5);
  });

  test('purchase confirmation asks cash or installment', () {
    final p = parseSms(
        m(900, 'تم تأكيد عملية الشراء بقيمة 35.94 SAR من كمثال'));
    expect(p.isFinancial, true);
    expect(p.amount, 35.94);
    expect(p.isExpense, true);
    expect(isPurchaseConfirmation(p), true);
    final q = parseSms(m(901, 'شراء PoS\nعبر6608;مدى\nبـSR 5\nلـUNIVERSAL COLD\n26/11/26 18:11'));
    expect(isPurchaseConfirmation(q), false);
  });

  test('confirmation + debit of same purchase counts once', () {
    final d = DateTime(2026, 11, 26, 18, 0);
    final conf = parseSms(
        m(910, 'تم تأكيد عملية الشراء بقيمة 35.94 SAR من كمثال', d));
    final debit = parseSms(m(
        911,
        'شراء PoS\nعبر6608;مدى\nبـSR 35.94\nلـKAMTHAL\n26/11/26 18:01',
        d.add(const Duration(minutes: 1))));
    final out = dedupeParsed([conf, debit]);
    expect(out.length, 1);
    expect(isPurchaseConfirmation(out.first), false);
    // debit arriving first, confirmation after: same result
    final out2 = dedupeParsed([debit, conf]);
    expect(out2.length, 1);
    expect(isPurchaseConfirmation(out2.first), false);
  });

  test('confirmation alone is kept (to ask cash or installment)', () {
    final c = parseSms(
        m(920, 'تم تأكيد عملية الشراء بقيمة 35.94 SAR من كمثال'));
    expect(dedupeParsed([c]).length, 1);
    // same message received twice
    final c2 = parseSms(
        m(921, 'تم تأكيد عملية الشراء بقيمة 35.94 SAR من كمثال',
            DateTime(2026, 11, 26, 18, 0, 30)));
    expect(dedupeParsed([c, c2]).length, 1);
  });

  test('different amounts are not merged', () {
    final c = parseSms(
        m(930, 'تم تأكيد عملية الشراء بقيمة 35.94 SAR من كمثال'));
    final other = parseSms(m(931,
        'شراء PoS\nعبر6608;مدى\nبـSR 8.99\nلـTABBY\n26/11/26 18:11'));
    expect(dedupeParsed([c, other]).length, 2);
  });

  test('infer installment count from total and one payment', () {
    expect(inferInstallmentMonths(41, 10.25), 4);
    expect(inferInstallmentMonths(35.94, 8.99), 4);
    expect(inferInstallmentMonths(35.94, 8.985), 4);
    expect(inferInstallmentMonths(120, 40), 3);
    expect(inferInstallmentMonths(120, 60), 2);
    expect(inferInstallmentMonths(120, 20), 6);
    expect(inferInstallmentMonths(120, 10), 12);
    expect(inferInstallmentMonths(41, 7), null);
    expect(inferInstallmentMonths(599, 151), null);
    expect(inferInstallmentMonths(599, 151, feeRoom: 0.05), 4);
    expect(inferInstallmentMonths(599, 149.75), 4);
    expect(inferInstallmentMonths(599, 160, feeRoom: 0.05), null);
    expect(inferInstallmentMonths(100, 20, feeRoom: 0.05), null);
    expect(inferInstallmentMonths(41, 41), null);
    expect(inferInstallmentMonths(41, 50), null);
  });

  test('loose matching: generic debit equal to the installment', () {
    final debit = parseSms(m(940, 'شراء PoS\nعبر6608;مدى\nبـSR 10.25\nلـXYZ SHOP\n26/11/26 18:11'));
    expect(debit.isFinancial, true);
    expect(smsMatchesInstallment(debit, '', 10.25), false);
    // amount alone is not enough any more
    expect(smsMatchesInstallment(debit, '', 10.25, loose: true), false);
    expect(smsMatchesInstallment(debit, '', 10.25, loose: true, planMerchant: 'XYZ Shop'), true);
    expect(smsMatchesInstallment(debit, '', 11.5, loose: true), false);
  });

  test('Tabby example: 599 total, bank debit 151 for TABBY', () {
    final d = DateTime(2026, 11, 28, 10, 0);
    final conf = parseSms(
        m(950, 'تم تأكيد عملية الشراء بقيمة 599.00 SAR من متجر', d));
    final debit = parseSms(m(
        951,
        'شراء انترنت بـSR 151\nعبر6608;مدى\nمن0929\nلـTABBY\n28/11/26 10:05',
        d.add(const Duration(minutes: 5))));
    expect(isPurchaseConfirmation(conf), true);
    expect(debit.isFinancial, true);
    expect(mentionsBnpl(debit), true);
    expect(inferInstallmentMonths(conf.amount!, debit.amount!,
        feeRoom: 0.05), 4);
    // different amounts: both stay in the list (not merged by dedupe)
    expect(dedupeParsed([conf, debit]).length, 2);
    // later installment with another real amount still matches the plan
    final later = parseSms(m(952,
        'شراء انترنت بـSR 151.5\nلـTABBY\n28/12/26 10:05', DateTime(2026, 12, 28)));
    expect(smsMatchesInstallment(later, '', 151, loose: true, tol: 9), true);
  });
}
