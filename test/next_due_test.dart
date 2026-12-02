import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/services/installment_schedule.dart';

InstallmentPayment pay(int month, int day, {int year = 2026}) =>
    InstallmentPayment(
        installmentId: 1,
        month: '$year-${month.toString().padLeft(2, '0')}',
        amount: 100,
        source: 'sms',
        paidAt: DateTime(year, month, day));

void main() {
  final inst = Installment(
      id: 1,
      name: 'تابي',
      totalAmount: 400,
      monthlyAmount: 100,
      months: 4,
      startDate: DateTime(2026, 10, 1));

  test('one payment on 1/10 -> next 1/11 (assumed monthly)', () {
    final nd = nextDueFor(inst, [pay(10, 1)], []);
    expect(nd!.date, DateTime(2026, 11, 1));
    expect(nd.assumed, true);
    expect(nd.remaining, 3);
  });

  test('same day each month stays monthly', () {
    final nd = nextDueFor(inst, [pay(10, 15), pay(11, 15)], []);
    expect(nd!.date, DateTime(2026, 12, 15));
    expect(nd.cadence, 'monthly');
    expect(nd.assumed, false);
  });

  test('fixed 30-day gaps are detected', () {
    final p = [
      InstallmentPayment(
          installmentId: 1,
          month: '2026-10',
          amount: 1,
          source: 'sms',
          paidAt: DateTime(2026, 10, 1)),
      InstallmentPayment(
          installmentId: 1,
          month: '2026-11',
          amount: 1,
          source: 'sms',
          paidAt: DateTime(2026, 10, 31)),
    ];
    final nd = nextDueFor(inst, p, []);
    expect(nd!.cadence, 'days30');
    expect(nd.date, DateTime(2026, 11, 30));
  });

  test('finished plan has no next due', () {
    final p = [for (var m = 10; m <= 12; m++) pay(m, 1), pay(1, 1, year: 2027)]
        .map((e) => e)
        .toList();
    expect(nextDueFor(inst, p, []), isNull);
  });

  test('month end is clamped', () {
    final nd = nextDueFor(inst, [pay(1, 31, year: 2026)], []);
    expect(nd!.date, DateTime(2026, 2, 28));
  });
}
