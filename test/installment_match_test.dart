import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/services/installment_match.dart';
import 'package:mizaniyati/services/sms_parser.dart';
import 'package:mizaniyati/services/sms_service.dart';

ParsedSms sms(String merchant, double amount,
    {String body = '', SmsKind kind = SmsKind.purchase, DateTime? date}) {
  return ParsedSms(
    sms: SmsMessage(
        id: 1,
        address: 'BANK',
        body: body.isEmpty ? 'شراء $merchant $amount' : body,
        date: date ?? DateTime(2026, 11, 3)),
    amount: amount,
    isExpense: true,
    merchant: merchant,
    kind: kind,
  );
}

Installment plan(int id, String name, double m, {DateTime? start, String kw = ''}) =>
    Installment(
        id: id,
        name: name,
        totalAmount: m * 4,
        monthlyAmount: m,
        months: 4,
        startDate: start ?? DateTime(2026, 10, 1),
        keyword: kw);

void main() {
  final tabby = plan(1, 'نون (قسط)', 250);
  final other = plan(2, 'ايكيا (قسط)', 90);

  test('one signal is never enough (12 SAR meal vs a 12 SAR installment)', () {
    final p = plan(3, 'جوال (قسط)', 12);
    final r = matchPayment(p: sms('هرفي', 12), plans: [p], payments: [], txns: []);
    expect(r.best, isNull);
  });

  test('two signals match: Tabby payment within 5 riyals', () {
    final r = matchPayment(
        p: sms('TABBY', 253, body: 'خصم TABBY بقيمة 253'),
        plans: [tabby, other],
        payments: [],
        txns: []);
    expect(r.best!.plan.id, 1);
    expect(r.ambiguous, isFalse);
  });

  test('amount 245 and 255 both match 250, 258 does not', () {
    for (final a in [245.0, 255.0]) {
      final r = matchPayment(p: sms('TABBY', a, body: 'تابي $a'), plans: [tabby], payments: [], txns: []);
      expect(r.best, isNotNull, reason: '$a');
    }
    final r = matchPayment(p: sms('TABBY', 258, body: 'تابي 258'), plans: [tabby], payments: [], txns: []);
    expect(r.best, isNull);
  });

  test('word قسط + same shop matches even if amount differs', () {
    final r = matchPayment(
        p: sms('نون', 400, body: 'سداد قسط نون 400'),
        plans: [tabby],
        payments: [],
        txns: []);
    expect(r.best!.plan.id, 1);
  });

  test('two plans, closest amount wins', () {
    final a = plan(1, 'نون (قسط)', 250);
    final b = plan(2, 'نون 2 (قسط)', 252, start: DateTime(2026, 10, 1));
    final r = matchPayment(
        p: sms('نون', 252, body: 'قسط نون 252'),
        plans: [a, b],
        payments: [],
        txns: []);
    expect(r.best!.plan.id, 2);
    expect(r.ambiguous, isFalse);
  });

  test('two identical plans, same due date: ambiguous, user is asked', () {
    final a = plan(1, 'نون (قسط)', 250);
    final b = plan(2, 'نون (قسط)', 250);
    final r = matchPayment(
        p: sms('نون', 250, body: 'قسط نون 250'),
        plans: [a, b],
        payments: [],
        txns: []);
    expect(r.ambiguous, isTrue);
    expect(r.candidates.length, 2);
  });

  test('two similar plans, due dates far apart: oldest due wins, no question', () {
    final a = plan(1, 'نون (قسط)', 250, start: DateTime(2026, 9, 1));
    final b = plan(2, 'نون (قسط)', 250, start: DateTime(2026, 11, 1));
    final r = matchPayment(
        p: sms('نون', 250, body: 'قسط نون 250'),
        plans: [a, b],
        payments: [],
        txns: []);
    expect(r.ambiguous, isFalse);
    expect(r.best!.plan.id, 1);
  });

  test('early payment goes to the first unpaid month', () {
    final pays = [
      InstallmentPayment(
          installmentId: 1, month: '2026-10', amount: 250, source: 'manual', paidAt: DateTime(2026, 10, 1)),
    ];
    final r = matchPayment(
        p: sms('TABBY', 250, body: 'تابي 250', date: DateTime(2026, 10, 20)),
        plans: [tabby],
        payments: pays,
        txns: []);
    expect(r.best!.due.monthKey, '2026-11');
  });

  test('fully paid plans, transfers and refunds never match', () {
    final pays = [
      for (final m in ['2026-10', '2026-11', '2026-12', '2027-01'])
        InstallmentPayment(installmentId: 1, month: m, amount: 250, source: 'manual', paidAt: DateTime(2026, 10, 1)),
    ];
    expect(matchPayment(p: sms('TABBY', 250, body: 'تابي'), plans: [tabby], payments: pays, txns: []).best, isNull);
    expect(matchPayment(p: sms('TABBY', 250, body: 'تابي', kind: SmsKind.transferOut), plans: [tabby], payments: [], txns: []).best, isNull);
  });
}
