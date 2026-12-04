import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;

import 'package:mizaniyati/db/app_db.dart';
import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/state/app_state.dart';
import 'package:mizaniyati/services/notif_center.dart';

Future<void> fresh() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final path = p.join(await getDatabasesPath(), 'mizaniyati.db');
  await AppDb.instance.resetForTest();
  await databaseFactoryFfi.deleteDatabase(path);
  final s = AppState.I;
  s.txns = [];
  s.goals = [];
  s.installments = [];
  s.payments = [];
  s.notifs = [];
  s.notifOn = {};
  s.intlCutover = 0;

  s.kvAll = {};
  s.lowBalanceLimit = 0;
  await s.init();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = AppState.I;
  final now = DateTime.now();

  test('general -> savings -> goal -> back keeps every riyal', () async {
    await fresh();
    await s.addTxn(Txn(title: 'راتب', amount: 5000, type: 'income', category: 'راتب', date: now));
    expect(s.generalBalance, 5000);
    expect(await s.moveSavings(2000), isNull);
    expect(s.generalBalance, 3000);
    expect(s.mainSavings, 2000);
    await s.addGoal('عربية', 20000);
    final g = s.goals.first.id;
    expect(await s.contributeGoal(g, 1500), isTrue);
    expect(s.mainSavings, 500);
    expect(s.savedOf(g), 1500);
    expect(s.savingsTotal, 2000);
    expect(s.generalBalance, 3000); // goal moves never touch the general account
    expect(s.totalBalance, 5000);
    // more than the main savings: refused
    expect(await s.contributeGoal(g, 600), isFalse);
    // back out
    expect(await s.contributeGoal(g, -1000), isTrue);
    expect(s.mainSavings, 1500);
    expect(s.savedOf(g), 500);
    // savings -> general
    expect(await s.moveSavings(-1500), isNull);
    expect(s.generalBalance, 4500);
    expect(s.mainSavings, 0);
    expect(s.totalBalance, 5000);
  });

  test('cannot move more than available into savings', () async {
    await fresh();
    await s.addTxn(Txn(title: 'راتب', amount: 1000, type: 'income', category: 'راتب', date: now));
    expect(await s.moveSavings(1001), isNotNull);
    expect(await s.moveSavings(0), isNotNull);
    expect(await s.moveSavings(-1), isNotNull); // savings empty
    expect(s.txns.where((t) => t.type == 'save'), isEmpty);
  });

  test('lowering the target returns the extra to the main savings', () async {
    await fresh();
    await s.addTxn(Txn(title: 'راتب', amount: 10000, type: 'income', category: 'راتب', date: now));
    await s.moveSavings(10000);
    await s.addGoal('سفر', 10000);
    final g = s.goals.first.id;
    await s.contributeGoal(g, 10000);
    expect(s.mainSavings, 0);
    await s.editGoal(g, target: 5000);
    expect(s.savedOf(g), 5000);
    expect(s.mainSavings, 5000);
    expect(s.totalBalance, 10000);
  });

  test('deleting a goal sends its money to the main savings', () async {
    await fresh();
    await s.addTxn(Txn(title: 'راتب', amount: 3000, type: 'income', category: 'راتب', date: now));
    await s.moveSavings(3000);
    await s.addGoal('هدف', 5000);
    final g = s.goals.first.id;
    await s.contributeGoal(g, 2000);
    await s.removeGoal(g);
    expect(s.goals, isEmpty);
    expect(s.mainSavings, 3000);
    expect(s.generalBalance, 0);
  });

  test('completed goal: withdraw to main savings, or keep', () async {
    await fresh();
    await s.addTxn(Txn(title: 'راتب', amount: 1000, type: 'income', category: 'راتب', date: now));
    await s.moveSavings(1000);
    await s.addGoal('أ', 400);
    await s.addGoal('ب', 300);
    final a = s.goals[0].id, b = s.goals[1].id;
    await s.contributeGoal(a, 400);
    await s.contributeGoal(b, 300);
    await s.completeGoal(a, withdraw: true);
    await s.completeGoal(b, withdraw: false);
    expect(s.savedOf(a), 0);
    expect(s.savedOf(b), 300);
    expect(s.mainSavings, 700);
    expect(s.goals[0].status, 'done');
    expect(s.goals[1].status, 'kept');
    expect(s.totalBalance, 1000);
  });

  test('international transfer after cutover comes out of main savings, not general', () async {
    await fresh();
    await s.addTxn(Txn(title: 'راتب', amount: 4000, type: 'income', category: 'راتب', date: now));
    await s.moveSavings(1500);
    await s.addTxn(Txn(title: 'حوالة مصر', amount: 1000, type: 'expense', category: 'تحويلات', date: now));
    expect(s.generalBalance, 2500);
    expect(s.mainSavings, 500);
    expect(s.monthSummary(now.year, now.month).$2, 0); // not in reports
    // bigger than the savings: recorded, savings negative
    await s.addTxn(Txn(title: 'حوالة 2', amount: 800, type: 'expense', category: 'تحويلات', date: now));
    expect(s.mainSavings, -300);
    expect(s.generalBalance, 2500);
  });

  test('old international transfers (before the cutover) keep reducing the general account', () async {
    await fresh();
    s.intlCutover = now.millisecondsSinceEpoch;
    await s.addTxn(Txn(title: 'قديمة', amount: 100, type: 'expense', category: 'تحويلات', date: now.subtract(const Duration(days: 3))));
    expect(s.generalBalance, -100);
    expect(s.mainSavings, 0);
  });

  test('own-account transfers and adjustments', () async {
    await fresh();
    await s.addTxn(Txn(title: 'نقل', amount: 700, type: 'transfer', category: 'بين حساباتي', date: now));
    expect(s.generalBalance, 0);
    await s.setBalance(3200);
    expect(s.generalBalance, 3200);
    expect(s.monthSummary(now.year, now.month), (0.0, 0.0)); // never income
  });

  test('old goal moves migrate without changing any balance', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final path = p.join(await getDatabasesPath(), 'mizaniyati.db');
    await AppDb.instance.resetForTest();
    await databaseFactoryFfi.deleteDatabase(path);
    var d = await AppDb.instance.db;
    await AppDb.instance.db; // open
    await d.insert('transactions', {'title': 'راتب', 'amount': 1000.0, 'type': 'income', 'category': 'راتب', 'date': now.millisecondsSinceEpoch});
    await d.insert('transactions', {'title': 'تحويل لهدف', 'amount': -300.0, 'type': 'goal', 'category': 'ادخار', 'date': now.millisecondsSinceEpoch, 'goal_id': 'g1'});
    await d.insert('transactions', {'title': 'حوالة', 'amount': 50.0, 'type': 'expense', 'category': 'تحويلات', 'date': now.millisecondsSinceEpoch});
    await d.insert('kv', {'k': 'goals', 'v': '[{"id":"g1","name":"هدف","target":1000,"saved":300}]'});
    s.txns = [];
    s.goals = [];
    await s.init();
    expect(s.generalBalance, 650); // same as before: 1000 - 300 - 50
    expect(s.savedOf('g1'), 300);
    expect(s.mainSavings, 0);
    expect(s.totalBalance, 950);
    // running init again changes nothing
    await s.init();
    expect(s.generalBalance, 650);
    expect(s.txns.where((t) => t.type == 'save').length, 1);
  });

  test('automatic monthly goal transfer: runs once per month on the chosen day', () async {
    await fresh();
    await s.addTxn(Txn(title: 'راتب', amount: 5000, type: 'income', category: 'راتب', date: now));
    await s.moveSavings(1500);
    await s.addGoal('عربية', 20000);
    final g = s.goals.first.id;
    await s.setGoalAuto(g, on: true, amount: 1000, day: 10);
    final day9 = DateTime(2026, 6, 9);
    final day10 = DateTime(2026, 6, 10);
    await s.runGoalAutoTransfers(day9);
    expect(s.savedOf(g), 0); // day not reached
    await s.runGoalAutoTransfers(day10);
    expect(s.savedOf(g), 1000);
    await s.runGoalAutoTransfers(DateTime(2026, 6, 20));
    expect(s.savedOf(g), 1000); // once per month
    // next month: savings only has 500 -> fails, one alert, nothing moves
    s.notifs = [];
    await s.runGoalAutoTransfers(DateTime(2026, 7, 10));
    expect(s.savedOf(g), 1000);
    expect(s.notifs.where((n) => n.type == 'goalAutoFail').length, 1);
    await s.runGoalAutoTransfers(DateTime(2026, 7, 11));
    expect(s.notifs.where((n) => n.type == 'goalAutoFail').length, 1); // not repeated
    // user moves money in, next run succeeds
    await s.moveSavings(1000);
    await s.runGoalAutoTransfers(DateTime(2026, 7, 12));
    expect(s.savedOf(g), 2000);
  });

  test('goal milestones, switch off and low-balance alert', () async {
    await fresh();
    await s.addTxn(Txn(title: 'راتب', amount: 1000, type: 'income', category: 'راتب', date: now));
    await s.moveSavings(1000);
    await s.addGoal('هدف', 100);
    final g = s.goals.first.id;
    await s.contributeGoal(g, 50);
    expect(s.notifs.where((n) => n.type == 'goalMilestone'), isEmpty); // off by default
    await s.setTypeOn(NType.goalMilestone, true);
    await s.contributeGoal(g, 25);
    expect(s.notifs.where((n) => n.type == 'goalMilestone').length, 1);
    await s.contributeGoal(g, 25);
    expect(s.notifs.where((n) => n.type == 'goalDone').length, 1);
    // low balance
    s.notifs = [];
    s.lowBalanceLimit = 100;
    s.lowBalanceAlerted = false;
    await s.checkLowBalance(); // general is 0 < 100
    await s.checkLowBalance();
    expect(s.notifs.where((n) => n.type == 'lowBalance').length, 1);
    await s.addTxn(Txn(title: 'دخل', amount: 500, type: 'income', category: 'راتب', date: now));
    await s.checkLowBalance();
    expect(s.lowBalanceAlerted, isFalse);
  });
}
