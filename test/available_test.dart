import 'package:flutter_test/flutter_test.dart';
import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/state/app_state.dart';

void main() {
  final now = DateTime.now();
  final s = AppState.I;

  setUp(() {
    s.subsOk = {};
    s.subsNo = {};
    s.payments = [];
    s.goals = [];
    s.txns = [
      Txn(title: 'راتب', amount: 1000, type: 'income', category: 'دخل', date: now),
      Txn(
          title: 'تحويل لهدف: سفر',
          amount: -200,
          type: 'goal',
          category: 'ادخار',
          date: now,
          goalId: 'g1'),
      // already sent abroad: it already reduced the balance
      Txn(title: 'حوالة', amount: 50, type: 'expense', category: 'تحويلات', date: now),
    ];
    s.installments = [
      Installment(
          id: 1,
          name: 'جوال',
          totalAmount: 1200,
          monthlyAmount: 300,
          months: 4,
          startDate: DateTime(now.year, now.month, 1)),
    ];
  });

  test('available to spend = balance - goals - this month unpaid installments', () {
    expect(s.availableBalance, 750); // 1000 - 200 - 50
    expect(s.reservedForInstallments(), 300);
    expect(s.availableToSpend, 450);
  });

  test('a paid installment is not reserved again', () {
    s.payments = [
      InstallmentPayment(
          installmentId: 1,
          month: '${now.year}-${now.month.toString().padLeft(2, '0')}',
          amount: 300,
          source: 'manual',
          paidAt: now),
    ];
    expect(s.reservedForInstallments(), 0);
    expect(s.availableToSpend, 750);
  });

  test('unconfirmed subscriptions never reserve money', () {
    expect(s.reservedForSubs(), 0);
    expect(s.subsOk, isEmpty);
  });
}
