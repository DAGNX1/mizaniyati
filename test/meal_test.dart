import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/services/sms_parser.dart';
import 'package:mizaniyati/services/sms_service.dart';

SmsMessage m(int id, String b, DateTime d) =>
    SmsMessage(id: id, address: 'AlRajhiBank', body: b, date: d);

void main() {
  final meal = parseSms(m(
      1,
      'PoS شراء\nعبر6608;مدى-جوجل باي\nبـSR 12\nلـDelicious Bite\n26/12/3 20:49',
      DateTime(2026, 12, 2, 20, 49)));

  test('a 12 SAR meal is not an installment of a 35.94 purchase', () {
    expect(meal.isFinancial, true);
    expect(meal.merchant, 'Delicious Bite');
    // plan 35.94 / 3 = 11.98, within the old loose tolerance
    expect(smsMatchesInstallment(meal, '', 11.98, loose: true, tol: 1.0, planMerchant: 'متجر آخر'), false);
    expect(smsMatchesInstallment(meal, '', 11.98, loose: true, tol: 1.0), false);
    expect(installmentSourceOk(meal, 'متجر آخر'), false);
    expect(installmentSourceOk(meal, null), false);
  });

  test('clear matches still work: same shop, Tabby, installment category', () {
    expect(installmentSourceOk(meal, 'Delicious Bite'), true);
    final tabby = parseSms(m(2, 'شراء انترنت بـSR 11.98\nعبر6608;مدى\nمن0929\nلـTABBY\n02/12/26 20:50', DateTime(2026, 12, 2, 20, 50)));
    expect(installmentSourceOk(tabby, null), true);
    expect(smsMatchesInstallment(tabby, '', 11.98, loose: true, tol: 1.0), true);
  });
}
