import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:path/path.dart' as p;

import 'package:mizaniyati/db/app_db.dart';
import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/services/notification_service.dart';
import 'package:mizaniyati/services/sms_service.dart';
import 'package:mizaniyati/state/app_state.dart';
import 'package:mizaniyati/services/notif_center.dart';

SmsMessage m(int id, String b, DateTime d) =>
    SmsMessage(id: id, address: 'BANK', body: b, date: d);

String pos(String shop, num a, DateTime d) =>
    'شراء PoS\nعبر6608;مدى-جوجل باي\nبـSR $a\nلـ$shop\n${d.year % 100}/${d.month}/${d.day} 18:11';

Future<void> fresh() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final path = p.join(await getDatabasesPath(), 'mizaniyati.db');
  await AppDb.instance.resetForTest();
  await databaseFactoryFfi.deleteDatabase(path);
  final s = AppState.I;
  s.txns = [];
  s.notifs = [];
  s.notifOn = {};
  s.kvAll = {};
  s.rules = {};
  s.handledKeys = {};
  s.installments = [];
  s.payments = [];
  s.goals = [];
  s.lowBalanceLimit = 0;
  s.userName = 'يوسف';
  await s.init();
  await s.setLowLimit(0);
}

void adjustTests() {
  test('adjust balance fixes General only and stays out of reports', () async {
    await fresh();
    final st = AppState.I;
    await st.addTxn(Txn(title: 'راتب', amount: 1000, type: 'income', category: 'راتب', date: DateTime.now()));
    await st.moveSavings(300);
    expect(st.generalBalance, 700);
    await st.setBalance(650);
    expect(st.generalBalance, 650);
    expect(st.mainSavings, 300);
    final n = DateTime.now();
    final (inc, exp) = st.monthSummary(n.year, n.month);
    expect(inc, 1000);
    expect(exp, 0);
  });
}

void instantTests() {
  final inbox = <Map<String, Object>>[];
  void mock() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('mizaniyati/sms'), (call) async {
      if (call.method == 'checkPermission') return true;
      if (call.method == 'getSms') return inbox;
      return null;
    });
  }

  Map<String, Object> raw(int id, String body, DateTime d) =>
      {'id': id, 'address': 'BANK', 'body': body, 'date': d.millisecondsSinceEpoch};

  test('instant: a new SMS notifies once; the later full scan adds nothing', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    mock();
    await fresh();
    final st = AppState.I;
    st.userName = 'يوسف';
    inbox.clear();
    inbox.add(raw(1, pos('بنده', 45, DateTime.now().subtract(const Duration(days: 1))), DateTime.now().subtract(const Duration(days: 1))));
    await st.scanRecent(); // first ever scan: silent history
    expect(st.notifs, isEmpty);
    final n = DateTime.now();
    inbox.insert(0, raw(2, pos('هرفي', 30, n), n));
    await st.scanRecent();
    expect(st.notifs.where((e) => e.type == 'expense').length, 1);
    expect(st.notifs.first.title, contains('هرفي'));
    expect(st.txns.where((t) => t.title.contains('هرفي')).length, 1);
    // same message again (receiver fired twice): nothing new
    await st.scanRecent();
    expect(st.notifs.where((e) => e.type == 'expense').length, 1);
    // the normal full scan when the app opens finds nothing new either
    final before = st.txns.length;
    await st.scanSms();
    expect(st.txns.length, before);
    expect(st.notifs.where((e) => e.type == 'expense').length, 1);
    // a second new message
    inbox.insert(0, raw(3, pos('كافيه', 20, n), n));
    await st.scanRecent();
    expect(st.notifs.where((e) => e.type == 'expense').length, 2);
    // before the user finished setup nothing runs
    st.userName = '';
    inbox.insert(0, raw(4, pos('ايكيا', 99, n), n));
    expect(await st.scanRecent(), 0);
    st.userName = 'يوسف';
  });

  test('instant: no permission means nothing is read', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('mizaniyati/sms'), (call) async {
      if (call.method == 'checkPermission') return false;
      throw PlatformException(code: 'no_permission');
    });
    await fresh();
    expect(await AppState.I.scanRecent(), 0);
  });
}

void askTests() {
  test('answering an installment ask marks only the chosen plan', () async {
    await fresh();
    final st = AppState.I;
    final start = DateTime(DateTime.now().year, DateTime.now().month, 1);
    await st.addInstallment(Installment(name: 'نون (قسط)', totalAmount: 1000, monthlyAmount: 250, months: 4, startDate: start));
    await st.addInstallment(Installment(name: 'ايكيا (قسط)', totalAmount: 1000, monthlyAmount: 250, months: 4, startDate: start));
    final ids = st.installments.map((e) => e.id!).toList();
    await st.addTxn(Txn(title: 'TABBY', amount: 250, type: 'expense', category: 'أقساط', date: DateTime.now(), smsKey: 'k1'));
    st.kvAll['instAsks'] =
        '[{"key":"k1","ids":[${ids[0]},${ids[1]}],"amount":250,"title":"TABBY","ts":0}]';
    expect(await st.answerInstallmentAsk('k1', ids[0]), isTrue);
    expect(st.payments.where((p) => p.installmentId == ids[0]).length, 1);
    expect(st.payments.where((p) => p.installmentId == ids[1]).length, 0);
    expect(st.instAsks, isEmpty);
    expect(await st.answerInstallmentAsk('k1', ids[0]), isFalse);
  });
}

void subsTests() {
  test('manual subscriptions: reserve, pay, auto-pay, remove, notify once', () async {
    await fresh();
    final st = AppState.I;
    st.mySubs = [];
    await st.addTxn(Txn(title: 'راتب', amount: 1000, type: 'income', category: 'راتب', date: DateTime.now()));
    await st.addSub('Netflix', 45, DateTime.now().day);
    await st.addSub('نت', 200, 28);
    expect(st.reservedForSubs(), 245);
    expect(st.availableToSpend, 755);
    final id = st.mySubs.first.id;
    await st.setSubPaid(id, true);
    expect(st.reservedForSubs(), 200);
    await st.setSubPaid(id, false);
    expect(st.reservedForSubs(), 245);
    // an SMS-like expense with the same merchant pays it automatically
    await st.addTxn(Txn(title: 'Netflix', amount: 45, type: 'expense', category: 'اشتراكات', date: DateTime.now()));
    await st.runDailyChecks();
    expect(st.mySubs.firstWhere((x) => x.id == id).paidFor(DateTime.now()), isTrue);
    expect(st.reservedForSubs(), 200);
    // notification: the other one is due within 3 days or not; never twice
    await st.editSub(st.mySubs.last.id, day: DateTime.now().day);
    await st.runDailyChecks();
    await st.runDailyChecks();
    expect(st.notifs.where((n) => n.type == 'subDue').length, 1);
    await st.removeSub(st.mySubs.last.id);
    expect(st.reservedForSubs(), 0);
    // survives a reload
    await st.init();
    expect(st.mySubs.length, 1);
  });
}

void main() {
  subsTests();
  askTests();
  instantTests();
  adjustTests();
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = AppState.I;

  test('first scan stays silent, later ones notify once, repeats never notify', () async {
    await fresh();
    final old = DateTime.now().subtract(const Duration(hours: 1));
    await s.importFromSms([m(1, pos('Panda Hyper', 45, old), old)]);
    expect(s.notifs, isEmpty); // first scan = history
    final t1 = DateTime.now().subtract(const Duration(minutes: 5));
    await s.importFromSms([
      m(1, pos('Panda Hyper', 45, old), old),
      m(2, pos('Panda Hyper', 20, t1), t1),
    ]);
    // message 1 already imported (no duplicate), message 2 is new
    expect(s.txns.length, 2);
    final exp = s.notifs.where((n) => n.type == 'expense').toList();
    expect(exp.length, 1);
    expect(exp.first.title, contains('20'));
    expect(exp.first.route, startsWith('txn:'));
    // scanning the same messages again: nothing new, nothing notified
    await s.importFromSms([
      m(1, pos('Panda Hyper', 45, old), old),
      m(2, pos('Panda Hyper', 20, t1), t1),
    ]);
    expect(s.txns.length, 2);
    expect(s.notifs.where((n) => n.type == 'expense').length, 1);
  });

  test('several new expenses in one scan become one grouped notification', () async {
    await fresh();
    await s.importFromSms([]); // first scan done
    final t = DateTime.now().subtract(const Duration(minutes: 2));
    await s.importFromSms([
      m(10, pos('Panda Hyper', 30, t), t),
      m(11, pos('Panda Hyper', 40, t), t.add(const Duration(seconds: 20))),
      m(12, pos('Panda Hyper', 50, t), t.add(const Duration(seconds: 40))),
    ]);
    final exp = s.notifs.where((n) => n.type == 'expense').toList();
    expect(exp.length, 1);
    expect(exp.first.title, contains('3'));
    expect(exp.first.body, contains('120'));
    expect(exp.first.route, 'expenses');
  });

  test('switching a type off stops that notification', () async {
    await fresh();
    await s.importFromSms([]);
    await s.setTypeOn(NType.expense, false);
    final t = DateTime.now().subtract(const Duration(minutes: 2));
    await s.importFromSms([m(20, pos('Panda Hyper', 30, t), t)]);
    expect(s.txns.length, 1);
    expect(s.notifs.map((n) => n.type).toList(), isEmpty);
  });

  test('income notification', () async {
    await fresh();
    await s.importFromSms([]);
    final t = DateTime.now().subtract(const Duration(minutes: 2));
    await s.importFromSms([
      m(30, 'حوالة واردة راتب\nالمبلغ: 3,000 ر.س\nمن: شركة الاختبار\nالرصيد: 20,000 SAR', t)
    ]);
    expect(s.notifs.where((n) => n.type == 'income').length, 1);
    expect(s.generalBalance, 3000);
  });

  reminderTests();

  test('inbox: mark read, mark all, clear, unread count', () async {
    await fresh();
    await s.pushNotification(NType.expense, 'أ', 'ب', show: false);
    await s.pushNotification(NType.income, 'ج', 'د', show: false);
    expect(s.unreadCount, 2);
    await s.markNotifRead(s.notifs.first.id);
    expect(s.unreadCount, 1);
    await s.markAllNotifsRead();
    expect(s.unreadCount, 0);
    await s.clearNotifs();
    expect(s.notifs, isEmpty);
  });
}

void reminderTests() {
  test('passed installment reminders are logged once in the inbox', () async {
    await fresh();
    await s0.setLowLimit(0);
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
    await s0.addInstallment(Installment(
        name: 'نون (قسط)',
        totalAmount: 400,
        monthlyAmount: 100,
        months: 4,
        startDate: DateTime(start.year, start.month, start.day)));
    await s0.setReminder(const ReminderSettings(hour: 0, minute: 0));
    await s0.syncReminders();
    final types = s0.notifs.map((n) => n.type).toList();
    expect(types.where((t) => t == 'instLate').length, 1);
    expect(types.where((t) => t == 'instDue').length, 1);
    await s0.syncReminders();
    expect(s0.notifs.length, types.length); // not logged twice
    // switching a type off removes future logging
    await s0.clearNotifs();
    await s0.setTypeOn(NType.instLate, false);
    await s0.setReminder(const ReminderSettings(hour: 1, minute: 0));
    await s0.syncReminders();
    expect(s0.notifs.where((n) => n.type == 'instLate'), isEmpty);
  });
}

final s0 = AppState.I;
