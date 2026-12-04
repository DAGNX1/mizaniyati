import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import '../services/manual_subs.dart';
import 'package:flutter/services.dart';

import 'package:sqflite/sqflite.dart' show ConflictAlgorithm;

import '../db/app_db.dart';
import '../models/models.dart';
import '../services/insights.dart';
import '../services/notif_center.dart';
import '../services/installment_schedule.dart';
import '../services/installment_match.dart';
import '../services/notification_service.dart';
import '../utils.dart';
import '../services/sms_parser.dart';
import '../services/sms_service.dart';

List<ParsedSms> _parseAll((List<SmsMessage>, String) a) =>
    a.$1.map((m) => parseSms(m, a.$2)).toList();

class AppState extends ChangeNotifier {
  AppState._() {
    addListener(_onChanged);
  }
  static final AppState I = AppState._();
  static const appVersion = 'v1.5.1';

  List<Txn> txns = [];
  List<Installment> installments = [];
  List<InstallmentPayment> payments = [];

  // Settings and everything the app learned (all stored in the kv table
  // and included in the backup file).
  String userName = '';
  String themeMode = 'system'; // system | light | dark
  String currency = 'SAR';
  bool lockOn = false;
  Map<String, double> budgets = {};
  Map<String, String> rules = {}; // merchantKey -> category
  List<Goal> goals = [];
  Map<String, String> kvAll = {};
  List<ParsedSms> pending = [];
  List<ParsedSms> payAsk = []; // purchase confirmations: cash or installments?
  Set<String> handledKeys = {};
  String lastScanInfo = '';
  List<Map<String, dynamic>> trash = []; // deleted transactions
  double balanceAdj = 0; // legacy: folded into adjustment transactions
  List<Map<String, dynamic>> adjLog = [];
  bool hideBalance = false;

  // ---- in-app notifications ------------------------------------------
  List<AppNotification> notifs = [];
  Map<String, bool> notifOn = {}; // NType.key -> switch
  int quietFrom = 23, quietTo = 7;
  double lowBalanceLimit = 100;
  bool lowBalanceAlerted = false;

  bool typeOn(NType t) => notifOn[t.key] ?? t.defaultOn;
  int get unreadCount => notifs.where((n) => !n.read).length;

  Future<void> setTypeOn(NType t, bool on) async {
    notifOn[t.key] = on;
    await _setKv('notifOn', jsonEncode(notifOn));
    notifyListeners();
  }

  Future<void> setQuiet(int from, int to) async {
    quietFrom = from;
    quietTo = to;
    await _setKv('quietFrom', '$from');
    await _setKv('quietTo', '$to');
    notifyListeners();
  }

  Future<void> setLowLimit(double v) async {
    lowBalanceLimit = v < 0 ? 0 : v;
    lowBalanceAlerted = false;
    await _setKv('lowLimit', '$lowBalanceLimit');
    notifyListeners();
  }

  Future<void> _saveNotifs() async {
    if (notifs.length > 300) notifs = notifs.sublist(0, 300);
    await _setKv('notifs', jsonEncode([for (final n in notifs) n.toJson()]));
  }

  /// Adds one entry to the notification list and shows the phone
  /// notification (silent during quiet hours). Nothing happens when the
  /// user switched this type off.
  Future<void> pushNotification(NType type, String title, String body,
      {String route = 'home', DateTime? at, bool show = true}) async {
    if (!typeOn(type)) return;
    final when = at ?? DateTime.now();
    final n = AppNotification(
      id: '${when.microsecondsSinceEpoch}${type.key}${notifs.length}',
      type: type.key,
      title: title,
      body: body,
      ts: when.millisecondsSinceEpoch,
      route: route,
    );
    notifs.insert(0, n);
    await _saveNotifs();
    notifyListeners();
    if (show) {
      await NotificationService.I.showApp(
        id: n.id.hashCode & 0x3fffffff,
        title: title,
        body: body,
        route: route,
        silent: isQuietHour(DateTime.now(), fromHour: quietFrom, toHour: quietTo),
      );
    }
  }

  Future<void> markNotifRead(String id) async {
    final i = notifs.indexWhere((n) => n.id == id);
    if (i < 0 || notifs[i].read) return;
    notifs[i] = notifs[i].markRead();
    notifyListeners();
    await _saveNotifs();
  }

  Future<void> markAllNotifsRead() async {
    notifs = [for (final n in notifs) n.markRead()];
    await _saveNotifs();
    notifyListeners();
  }

  Future<void> clearNotifs() async {
    notifs = [];
    await _saveNotifs();
    notifyListeners();
  }

  /// One alert when the money available to spend drops under the limit, and
  /// it re-arms once the balance is back above it.
  Future<void> checkLowBalance() async {
    if (!_ready || lowBalanceLimit <= 0) return;
    final v = availableToSpend;
    if (v < lowBalanceLimit) {
      if (lowBalanceAlerted) return;
      lowBalanceAlerted = true;
      await _setKv('lowAlerted', '1');
      await pushNotification(
          NType.lowBalance,
          'المتاح للصرف ${money(v)} ${curLabel()}',
          'أقل من ${money(lowBalanceLimit)} ${curLabel()}',
          route: 'home');
    } else if (lowBalanceAlerted) {
      lowBalanceAlerted = false;
      await _setKv('lowAlerted', '0');
    }
  }

  // Subscriptions: detected ones are only suggestions. Nothing is reserved
  // or alerted until the user confirms it. key -> {n: name, a: amount}.
  List<ManualSub> mySubs = [];

  // Installment reminders (all controlled from the settings screen).
  ReminderSettings reminder = const ReminderSettings();

  /// Set by a tapped notification: the main shell opens this destination.
  final ValueNotifier<int?> tabRequest = ValueNotifier<int?>(null);

  /// Set by a tapped notification or notification-list row: where to go
  /// (see AppNotification.route). The main shell handles it.
  final ValueNotifier<String?> routeRequest = ValueNotifier<String?>(null);

  /// Asks for the notification permission the first time only.
  Future<void> askNotificationPermissionOnce() async {
    if (kvAll['notifAsked'] == '1' || !reminder.on) return;
    await _setKv('notifAsked', '1');
    await NotificationService.I.requestPermission();
  }

  String _remSig = '';
  Timer? _remTimer;

  void _onChanged() {
    if (!_ready) return;
    final sig = [
      reminder.on, reminder.daysBefore, reminder.hour, reminder.minute,
      reminder.dueDay, txns.length,
      txns.isEmpty ? 0 : txns.first.date.millisecondsSinceEpoch,
      for (final i in installments)
        '${i.id}|${i.name}|${i.monthlyAmount}|${i.months}|${i.startDate.millisecondsSinceEpoch}',
      for (final p in payments)
        '${p.installmentId}|${p.month}|${p.paidAt.millisecondsSinceEpoch}',
    ].join(',');
    if (sig == _remSig) return;
    _remSig = sig;
    _remTimer?.cancel();
    _remTimer = Timer(const Duration(milliseconds: 700), syncReminders);
  }

  /// Things that depend on the date: monthly goal transfers, the
  /// low-balance alert. Safe to call often (app start, resume).
  Future<void> runDailyChecks() async {
    if (!_ready) return;
    try {
      await runGoalAutoTransfers();
      await _autoPaySubs();
      await _notifySubsDue();
      await checkLowBalance();
    } catch (_) {}
  }

  /// Re-creates the phone notifications from the current data.
  Future<void> syncReminders() async {
    await NotificationService.I.sync(
      settings: reminder,
      installments: installments,
      payments: payments,
      txns: txns,
      weekOn: typeOn(NType.instWeek),
      dueOn: typeOn(NType.instDue),
      lateOn: typeOn(NType.instLate),
      quietFrom: quietFrom,
      quietTo: quietTo,
    );
    await _logPassedReminders();
    await _notifyNewPayments();
  }

  /// The phone shows installment reminders by itself at their time. Here
  /// the ones whose time has passed (last 7 days) are written once to the
  /// in-app notification list, so the list has everything that was sent.
  Future<void> _logPassedReminders() async {
    if (!reminder.on) return;
    final now = DateTime.now();
    final logged = _decodeList(kvAll['loggedRem']).map((e) => '${e['k']}').toSet();
    final fresh = <String>[];
    final cur = curLabel();
    for (final inst in installments) {
      final nd = nextDueFor(inst, payments, txns);
      if (nd == null || inst.id == null) continue;
      var name = inst.name.trim();
      if (name.endsWith('(قسط)')) name = name.substring(0, name.length - 5).trim();
      final amount = '${money(inst.monthlyAmount)} $cur';
      final d = '${nd.date.day}/${nd.date.month}';
      final events = <(NType, DateTime, String, String)>[
        if (reminder.daysBefore > 0)
          (NType.instWeek, nd.date.subtract(Duration(days: reminder.daysBefore)),
              'قسط $name قرّب', '$amount يوم $d'),
        if (reminder.dueDay)
          (NType.instDue, nd.date, 'قسط $name النهاردة', amount),
        for (var k = 1; k <= 3; k++)
          (NType.instLate, nd.date.add(Duration(days: k)), 'قسط $name متأخر',
              '$amount من $d'),
      ];
      for (final e in events) {
        final at = DateTime(e.$2.year, e.$2.month, e.$2.day, reminder.hour, reminder.minute);
        if (at.isAfter(now) || now.difference(at).inDays > 7) continue;
        final key = '${inst.id}:${e.$1.key}:${at.millisecondsSinceEpoch}';
        if (logged.contains(key)) continue;
        fresh.add(key);
        await pushNotification(e.$1, e.$3, e.$4,
            route: 'inst:${inst.id}', at: at, show: false);
      }
    }
    if (fresh.isNotEmpty) {
      final all = [...logged, ...fresh];
      await _setKv('loggedRem',
          jsonEncode([for (final k in all.skip(all.length > 400 ? all.length - 400 : 0)) {'k': k}]));
    }
  }

  /// A payment found in a bank message gets one "recorded" notification.
  Future<void> _notifyNewPayments() async {
    final seenRaw = kvAll['notifiedPay'];
    final first = seenRaw == null;
    final seen = _decodeList(seenRaw).map((e) => '${e['k']}').toSet();
    final fresh = <String>[];
    for (final p in payments) {
      final k = '${p.installmentId}:${p.month}';
      if (seen.contains(k)) continue;
      fresh.add(k);
      if (first || p.source != 'sms' || !reminder.on) continue;
      if (DateTime.now().difference(p.paidAt).inDays > 2) continue;
      final i = installments.where((e) => e.id == p.installmentId);
      if (i.isEmpty) continue;
      final nx = nextDueFor(i.first, payments, txns);
      var nm = i.first.name.trim();
      if (nm.endsWith('(قسط)')) nm = nm.substring(0, nm.length - 5).trim();
      await pushNotification(
          NType.instLinked,
          'اتسجلت دفعة ${nm.isEmpty ? 'قسط' : nm}: ${money(p.amount)} ${curLabel()}',
          nx == null ? 'خلصت الأقساط!' : 'القسط الجاي يوم ${nx.date.day}/${nx.date.month}',
          route: 'inst:${i.first.id}');
    }
    if (first || fresh.isNotEmpty) {
      final all = [...seen, ...fresh];
      await _setKv('notifiedPay', jsonEncode([for (final k in all) {'k': k}]));
    }
  }

  Future<void> setReminder(ReminderSettings r) async {
    reminder = r;
    await _setKv('remOn', r.on ? '1' : '0');
    await _setKv('remDays', '${r.daysBefore}');
    await _setKv('remHour', '${r.hour}');
    await _setKv('remMin', '${r.minute}');
    await _setKv('remDue', r.dueDay ? '1' : '0');
    notifyListeners();
  }

  NextDue? nextDueOf(Installment i) => nextDueFor(i, payments, txns);


  bool _ready = false;

  Future<void> init() async {
    final d = await AppDb.instance.db;
    txns = (await d.query('transactions', orderBy: 'date DESC, id DESC'))
        .map(Txn.fromMap)
        .toList();
    installments = (await d.query('installments', orderBy: 'id DESC'))
        .map(Installment.fromMap)
        .toList();
    payments = (await d.query('installment_payments'))
        .map(InstallmentPayment.fromMap)
        .toList();
    await migrateMoneyModel(d);
    txns = (await d.query('transactions', orderBy: 'date DESC, id DESC'))
        .map(Txn.fromMap)
        .toList();
    await _loadKv();
    try {
      await _fixWalletLegs(d);
    } catch (_) {}
    try {
      await _fixWrongInstallmentMatches(d);
    } catch (_) {}
    _ready = true;
    notifyListeners();
  }

  /// One-time clean-up of installment payments that older versions matched
  /// by amount alone (a 12 SAR meal taken for 1/3 of a 35.94 purchase).
  /// The payment link is removed and the plan amount restored from the
  /// number in its name; the real expense row stays.
  Future<void> _fixWrongInstallmentMatches(dynamic d) async {
    if (kvAll['fixInstMatch133'] == '1') return;
    for (final inst in List<Installment>.from(installments)) {
      if (inst.id == null || !_isConfirmationPlan(inst)) continue;
      final merchant = inst.name.endsWith('(قسط)')
          ? inst.name.substring(0, inst.name.length - 5).trim()
          : '';
      var removed = false;
      for (final pay in payments.where((e) => e.installmentId == inst.id && e.source == 'sms').toList()) {
        final t = txns.where((x) => x.smsKey == pay.smsKey).toList();
        if (t.isEmpty) continue;
        final title = t.first.title;
        final ok = ['tabby', 'تابي', 'tamara', 'تمارا']
                .any((w) => title.toLowerCase().contains(w)) ||
            t.first.category == 'أقساط' ||
            sameMerchant(title, merchant);
        if (ok) continue;
        await d.delete('installment_payments', where: 'id = ?', whereArgs: [pay.id]);
        payments.removeWhere((e) => e.id == pay.id);
        removed = true;
      }
      if (!removed) continue;
      final m = RegExp(r'(\d+(?:\.\d+)?)').firstMatch(inst.name);
      final total = m == null ? null : double.tryParse(m.group(1)!);
      if (total != null && total > 0) {
        final upd = Installment(
          id: inst.id,
          name: inst.name,
          totalAmount: total,
          monthlyAmount: (total / inst.months * 100).round() / 100,
          months: inst.months,
          startDate: inst.startDate,
          keyword: inst.keyword,
        );
        await d.update('installments', upd.toMap(), where: 'id = ?', whereArgs: [inst.id]);
        final i = installments.indexWhere((e) => e.id == inst.id);
        if (i >= 0) installments[i] = upd;
      }
    }
    await _setKv('fixInstMatch133', '1');
  }

  /// One-time clean-up of Barq wallet money imported by older versions:
  /// top-up notices read as income, card purchases at the wallet, and money
  /// coming back from it all count as moves between the user's own accounts.
  /// Only the international transfer sent out counts.
  Future<void> _fixWalletLegs(dynamic d) async {
    if (kvAll['fixWallet132'] == '1') return;
    bool barq(Txn t) =>
        t.source == 'sms' &&
        t.type != 'transfer' &&
        !t.note.contains('دولية') &&
        isBarqMerchant(t.title);
    final purchases = txns.where((t) => t.type == 'expense' && barq(t)).toList();
    // top-up notices saved as income: same amount as a barq purchase within 15 minutes
    for (final t in List<Txn>.from(txns)) {
      if (t.source != 'sms' || t.type != 'income' || t.title != 'إيداع') continue;
      final twin = purchases.any((p) =>
          (p.amount - t.amount).abs() < 0.001 &&
          p.date.difference(t.date).inMinutes.abs() <= 15);
      if (!twin) continue;
      await d.delete('transactions', where: 'id = ?', whereArgs: [t.id]);
      txns.removeWhere((e) => e.id == t.id);
    }
    // every other barq row (purchases, money back from barq) is an own-account move
    for (final t in List<Txn>.from(txns)) {
      if (!barq(t)) continue;
      final u = t.copyWith(
          type: 'transfer', category: 'بين حساباتي', note: '${t.note} - محفظة برق');
      await d.update('transactions', u.toMap(), where: 'id = ?', whereArgs: [t.id]);
      final i = txns.indexWhere((e) => e.id == t.id);
      if (i >= 0) txns[i] = u;
    }
    await _setKv('fixWallet132', '1');
  }

  Future<void> _loadKv() async {
    final d = await AppDb.instance.db;
    final rows = await d.query('kv');
    kvAll = {for (final r in rows) r['k'] as String: r['v'] as String};
    userName = kvAll['name'] ?? '';
    themeMode = kvAll['theme'] ?? 'system';
    currency = kCurrencies.containsKey(kvAll['currency']) ? kvAll['currency']! : 'SAR';
    setCurrencyLabel(currencyLabel(currency));
    lockOn = kvAll['lock'] == '1';
    budgets = _decodeMap(kvAll['budgets'])
        .map((k, v) => MapEntry(k, (v as num).toDouble()));
    rules = _decodeMap(kvAll['rules']).map((k, v) => MapEntry(k, v.toString()));
    goals = _decodeList(kvAll['goals']).map(Goal.fromJson).toList();
    trash = _decodeList(kvAll['trash']).cast<Map<String, dynamic>>();
    balanceAdj = double.tryParse(kvAll['balAdj'] ?? '') ?? 0;
    adjLog = _decodeList(kvAll['balAdjLog']).cast<Map<String, dynamic>>();
    handledKeys = _decodeList(kvAll['handled']).map((e) => e.toString()).toSet();
    hideBalance = kvAll['hideBal'] == '1';
    notifs = _decodeList(kvAll['notifs']).map(AppNotification.fromJson).toList();
    notifOn = {
      for (final e in _decodeMap(kvAll['notifOn']).entries)
        if (e.value is bool) e.key: e.value as bool
    };
    quietFrom = (int.tryParse(kvAll['quietFrom'] ?? '') ?? 23).clamp(0, 23);
    quietTo = (int.tryParse(kvAll['quietTo'] ?? '') ?? 7).clamp(0, 23);
    lowBalanceLimit = double.tryParse(kvAll['lowLimit'] ?? '') ?? 100;
    lowBalanceAlerted = kvAll['lowAlerted'] == '1';
    intlCutover = int.tryParse(kvAll['intlCutover'] ?? '') ?? 0;
    mySubs = [
      for (final e in _decodeList(kvAll['mySubs']))
        if (ManualSub.fromJson(e) != null) ManualSub.fromJson(e)!
    ];
    reminder = ReminderSettings(
      on: kvAll['remOn'] != '0',
      daysBefore: (int.tryParse(kvAll['remDays'] ?? '') ?? 7).clamp(0, 60),
      hour: (int.tryParse(kvAll['remHour'] ?? '') ?? 9).clamp(0, 23),
      minute: (int.tryParse(kvAll['remMin'] ?? '') ?? 0).clamp(0, 59),
      dueDay: kvAll['remDue'] != '0',
    );
  }

  Future<void> setHideBalance(bool v) async {
    hideBalance = v;
    await _setKv('hideBal', v ? '1' : '0');
    notifyListeners();
  }

  Map<String, dynamic> _decodeMap(String? s) {
    if (s == null || s.isEmpty) return {};
    try {
      final v = jsonDecode(s);
      return v is Map<String, dynamic> ? v : {};
    } catch (_) {
      return {};
    }
  }

  List<Map<String, dynamic>> _decodeList(String? s) {
    if (s == null || s.isEmpty) return [];
    try {
      final v = jsonDecode(s);
      if (v is List) {
        return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<void> _setKv(String k, String v) async {
    final d = await AppDb.instance.db;
    await d.insert('kv', {'k': k, 'v': v},
        conflictAlgorithm: ConflictAlgorithm.replace);
    kvAll[k] = v;
  }

  Future<void> setUserName(String n) async {
    userName = n.trim();
    await _setKv('name', userName);
    notifyListeners();
  }

  Future<void> setCurrency(String code) async {
    if (!kCurrencies.containsKey(code) || code == currency) return;
    currency = code;
    await _setKv('currency', code);
    setCurrencyLabel(currencyLabel(code));
    pending = [];
    notifyListeners();
    await scanSms();
  }

  Future<void> setThemeMode(String m) async {
    themeMode = m;
    await _setKv('theme', m);
    notifyListeners();
  }

  Future<void> setLock(bool on) async {
    lockOn = on;
    await _setKv('lock', on ? '1' : '0');
    notifyListeners();
  }

  Future<void> setBudget(String category, double? amount) async {
    if (amount == null || amount <= 0) {
      budgets.remove(category);
    } else {
      budgets[category] = amount;
    }
    await _setKv('budgets', jsonEncode(budgets));
    notifyListeners();
  }

  Future<void> saveGoals() async {
    await _setKv('goals', jsonEncode(goals.map((g) => g.toJson()).toList()));
    notifyListeners();
  }

  Future<void> addGoal(String name, double target) async {
    goals.add(Goal(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: name,
        target: target,
        saved: 0));
    await saveGoals();
  }

  /// Money currently inside a goal: goal moves are signed from the main
  /// savings (negative = into the goal), so saved = -sum.
  double savedOf(String goalId) {
    var v = 0.0;
    for (final t in txns) {
      if (t.type == 'goal' && t.goalId == goalId) v -= t.amount;
    }
    return v;
  }

  double get goalsTotal {
    var v = 0.0;
    for (final g in goals) {
      v += savedOf(g.id);
    }
    return v;
  }

  /// Date from which international transfers are paid from the main savings
  /// (older ones already reduced the general account and stay that way).
  int intlCutover = 0;

  bool intlFromSavings(Txn t) =>
      t.isIntl && t.date.millisecondsSinceEpoch >= intlCutover;

  /// The general account: income - expenses, plus signed balance
  /// adjustments and signed moves to/from the main savings. Transfers
  /// between the user's own bank accounts never affect it, and neither do
  /// international transfers sent after the savings model started.
  double get generalBalance => txns.fold(0.0, (s, t) {
        if (t.isTransfer || t.type == 'goal') return s;
        if (intlFromSavings(t)) return s;
        if (t.isExpense) return s - t.amount;
        return s + t.amount; // income, adjustment, save
      });

  /// Main savings: what was moved in from the general account, minus what is
  /// parked in goals, minus international transfers. May go negative when an
  /// international transfer is bigger than the savings (shown in red).
  double get mainSavings => txns.fold(0.0, (s, t) {
        if (t.type == 'save') return s - t.amount;
        if (t.type == 'goal') return s + t.amount;
        if (intlFromSavings(t)) return s - t.amount;
        return s;
      });

  /// Everything saved: main savings + goals.
  double get savingsTotal => mainSavings + goalsTotal;

  /// General account -> main savings (delta > 0) or back (delta < 0).
  /// Returns null on success or an Arabic error message.
  Future<String?> moveSavings(double delta) async {
    if (delta.abs() < 0.005) return 'اكتب مبلغ أكبر من صفر';
    if (delta > 0 && delta > availableToSpend + 0.005) {
      return 'المبلغ أكبر من المتاح للصرف (${money(availableToSpend)})';
    }
    if (delta < 0 && -delta > mainSavings + 0.005) {
      return 'المبلغ أكبر من الادخار الرئيسي (${money(mainSavings)})';
    }
    await addTxn(Txn(
      title: delta > 0 ? 'تحويل للادخار' : 'سحب من الادخار',
      amount: -delta,
      type: 'save',
      category: 'ادخار',
      date: DateTime.now(),
    ));
    return null;
  }

  /// Moves money between the main savings and a goal.
  /// delta > 0: into the goal (main savings goes down). delta < 0: back out.
  Future<bool> contributeGoal(String id, double delta) async {
    final i = goals.indexWhere((g) => g.id == id);
    if (i < 0 || delta.abs() < 0.005) return false;
    if (delta > 0 && delta > mainSavings + 0.005) return false;
    final cur = savedOf(id);
    if (delta < 0 && -delta > cur + 0.005) return false;
    final g = goals[i];
    await addTxn(Txn(
      title: delta > 0 ? 'تحويل لهدف: ${g.name}' : 'سحب من هدف: ${g.name}',
      amount: -delta,
      type: 'goal',
      category: 'ادخار',
      date: DateTime.now(),
      goalId: id,
    ));
    goals[i] = g.copyWith(saved: cur + delta);
    await saveGoals();
    await _goalMilestones(id);
    return true;
  }

  /// Edits name and target. If the new target is below the money inside, the
  /// extra goes back to the main savings. Works for completed goals too.
  Future<void> editGoal(String id, {String? name, double? target}) async {
    final i = goals.indexWhere((g) => g.id == id);
    if (i < 0) return;
    var g = goals[i];
    if (target != null && target > 0) {
      final saved = savedOf(id);
      if (saved > target + 0.005) {
        await addTxn(Txn(
          title: 'إرجاع الزيادة من هدف: ${g.name}',
          amount: saved - target,
          type: 'goal',
          category: 'ادخار',
          date: DateTime.now(),
          goalId: id,
        ));
      }
      g = g.copyWith(
          target: target,
          // a raised target re-opens a completed goal
          status: target > savedOf(id) + 0.005 ? 'active' : g.status,
          half: false,
          threeQ: false);
    }
    if (name != null && name.trim().isNotEmpty) g = g.copyWith(name: name.trim());
    goals[i] = g;
    await saveGoals();
    await _goalMilestones(id);
  }

  Future<void> removeGoal(String id) async {
    final i = goals.indexWhere((g) => g.id == id);
    if (i < 0) return;
    final g = goals[i];
    final saved = savedOf(id);
    if (saved > 0.005) {
      // The goal's money goes back to the main savings.
      await addTxn(Txn(
        title: 'إرجاع من هدف: ${g.name}',
        amount: saved,
        type: 'goal',
        category: 'ادخار',
        date: DateTime.now(),
        goalId: g.id,
      ));
    }
    goals.removeWhere((e) => e.id == id);
    await saveGoals();
  }

  /// A completed goal: "withdraw" sends the money back to the main savings
  /// and closes the goal; "keep" leaves the money inside.
  Future<void> completeGoal(String id, {required bool withdraw}) async {
    final i = goals.indexWhere((g) => g.id == id);
    if (i < 0) return;
    final g = goals[i];
    if (withdraw) {
      final saved = savedOf(id);
      if (saved > 0.005) {
        await addTxn(Txn(
          title: 'سحب من هدف مكتمل: ${g.name}',
          amount: saved,
          type: 'goal',
          category: 'ادخار',
          date: DateTime.now(),
          goalId: id,
        ));
      }
    }
    goals[i] = g.copyWith(status: withdraw ? 'done' : 'kept');
    await saveGoals();
  }

  Future<void> setGoalAuto(String id,
      {required bool on, double amount = 0, int day = 1}) async {
    final i = goals.indexWhere((g) => g.id == id);
    if (i < 0) return;
    goals[i] = goals[i].copyWith(
        autoOn: on && amount > 0,
        autoAmount: amount,
        autoDay: day.clamp(1, 28));
    await saveGoals();
  }

  /// Runs the monthly automatic goal transfers that are due. Safe to call
  /// often: each goal transfers at most once per month; when the main
  /// savings are not enough, one alert per month is raised and the transfer
  /// is retried on later calls (after the user moves money in).
  Future<void> runGoalAutoTransfers([DateTime? at]) async {
    final now = at ?? DateTime.now();
    final mk = monthKeyOf(now);
    for (var i = 0; i < goals.length; i++) {
      final g = goals[i];
      if (!g.autoOn || g.autoAmount <= 0 || g.status != 'active') continue;
      if (g.lastAutoMonth == mk || now.day < g.autoDay) continue;
      final remaining = g.target - savedOf(g.id);
      if (remaining <= 0.005) continue;
      final amount = g.autoAmount < remaining ? g.autoAmount : remaining;
      if (mainSavings + 0.005 >= amount) {
        final before = goals.length;
        await contributeGoal(g.id, amount);
        final j = goals.indexWhere((e) => e.id == g.id);
        if (j >= 0 && goals.length == before) {
          goals[j] = goals[j].copyWith(lastAutoMonth: mk);
          await saveGoals();
        }
        await pushNotification(NType.goalAuto,
            'اتحول ${money(amount)} ${curLabel()} لهدف ${g.name}',
            'من الادخار الرئيسي',
            route: 'goals');
      } else if (g.lastFailMonth != mk) {
        goals[i] = g.copyWith(lastFailMonth: mk);
        await saveGoals();
        await pushNotification(
            NType.goalAutoFail,
            'التحويل التلقائي لهدف ${g.name} فشل',
            'الادخار الرئيسي (${money(mainSavings)}) أقل من ${money(amount)} ${curLabel()}. حوّل من العام.',
            route: 'savings');
      }
    }
  }

  Future<void> _goalMilestones(String id) async {
    final i = goals.indexWhere((g) => g.id == id);
    if (i < 0) return;
    final g = goals[i];
    if (g.target <= 0) return;
    final pct = savedOf(id) / g.target;
    if (pct >= 1 - 1e-9 && g.status == 'active') {
      await pushNotification(NType.goalDone, 'هدف ${g.name} اكتمل',
          'اسحب الفلوس أو سيبها.',
          route: 'goals');
      return;
    }
    if (pct >= 0.75 && !g.threeQ) {
      goals[i] = g.copyWith(threeQ: true, half: true);
      await saveGoals();
      await pushNotification(NType.goalMilestone, 'هدف ${g.name} وصل 75%', '',
          route: 'goals');
    } else if (pct >= 0.5 && !g.half && pct < 0.75) {
      goals[i] = g.copyWith(half: true);
      await saveGoals();
      await pushNotification(NType.goalMilestone, 'هدف ${g.name} وصل 50%', '',
          route: 'goals');
    }
  }

  // ---- learning -------------------------------------------------------

  Future<void> _saveRules() => _setKv('rules', jsonEncode(rules));

  String? categoryFor(ParsedSms p) {
    final k = merchantKey(p.merchant ?? '');
    if (p.isExpense == true &&
        k.isNotEmpty &&
        p.kind != SmsKind.transferOut &&
        p.kind != SmsKind.withdrawal) {
      final r = rules[k];
      if (r != null) return r;
    }
    return p.category;
  }

  // ---- SMS import ----------------------------------------------------

  bool scanning = false;
  final _sms = SmsService();

  /// Reads the inbox (when permitted) and imports new bank messages.
  DateTime _lastScan = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> scanSms({bool auto = false}) async {
    if (scanning) return;
    if (userName.isEmpty) return; // first-run: name and currency come first
    if (auto &&
        DateTime.now().difference(_lastScan) < const Duration(seconds: 30)) {
      return;
    }
    _lastScan = DateTime.now();
    scanning = true;
    notifyListeners();
    try {
      if (!await _sms.checkPermission()) return;
      final inbox = await _sms.getInbox(maxCount: 3000, sinceDays: 400);
      await importFromSms(inbox);
    } catch (_) {
      lastScanInfo = 'حصلت مشكلة في قراءة الرسائل';
    } finally {
      scanning = false;
      notifyListeners();
    }
  }

  /// Imports only the newest messages (used when a message just arrived).
  /// Same import code as the full scan, so keys and de-duplication match.
  Future<int> scanRecent() async {
    if (!_ready || userName.isEmpty) return 0;
    if (!await _sms.checkPermission()) return 0;
    final inbox = await _sms.getInbox(maxCount: 60, sinceDays: 3);
    return importFromSms(inbox);
  }

  /// Asks once for the permission that allows instant notices, for users
  /// who already allowed reading messages before it existed.
  Future<void> ensureReceivePermission() async {
    try {
      if (kvAll['recvAsked'] == '1' || userName.isEmpty) return;
      if (!await _sms.checkPermission()) return;
      if (await _sms.checkReceive()) return;
      await _setKv('recvAsked', '1');
      await _sms.requestPermission();
    } catch (_) {}
  }

  Future<int> importFromSms(List<SmsMessage> inbox) async {
    _batchNew.clear();
    final all = inbox.length > 150
        ? await compute(_parseAll, (inbox, currency))
        : _parseAll((inbox, currency));
    final financialRaw = all.where((p) => p.isFinancial).length;
    final list = dedupeParsed(all);
    final ownKeys = findOwnTransfers(list, userName);
    final done = importedSmsKeys;
    final newPending = <ParsedSms>[];
    final newAsk = <ParsedSms>[];
    var added = 0;
    final d = await AppDb.instance.db;
    final autoHandled = <String>{};
    for (final c in list) {
      if (done.contains(c.sms.key) || ownKeys.contains(c.sms.key)) continue;
      if (isPurchaseConfirmation(c) && await _autoConfirmInstallment(c, list)) {
        autoHandled.add(c.sms.key);
      }
    }
    for (final p in list) {
      if (done.contains(p.sms.key) || autoHandled.contains(p.sms.key)) continue;
      final isOwn = ownKeys.contains(p.sms.key);
      final cat = isOwn ? 'بين حساباتي' : categoryFor(p);
      if (!isOwn && isPurchaseConfirmation(p)) {
        if (mentionsBnpl(p)) {
          // Tabby / Tamara: it is always an installment, no question.
          await answerPurchase(p, installment: true);
          await pushNotification(
              NType.instNew,
              'اتسجل قسط جديد: ${(p.merchant ?? '').trim().isEmpty ? 'شراء بالقسط' : p.merchant}',
              '${money(p.amount!)} ${curLabel()} على 4 دفعات',
              route: 'installments',
              show: _isRecent(p.sms.date));
        } else {
          newAsk.add(p);
        }
        continue;
      }
      if (!isOwn && p.isExpense == true && cat == null) {
        newPending.add(p);
        continue;
      }
      if (await _insertParsed(d, p, cat, own: isOwn)) added++;
    }
    _sortTxns();
    pending = newPending;
    payAsk = newAsk;
    lastScanInfo =
        'اتحللت ${inbox.length} رسالة: $financialRaw مالية، اتضاف $added عملية جديدة'
        '${newPending.isEmpty ? '' : '، و${newPending.length} محتاجة تصنيف'}'
        '${newAsk.isEmpty ? '' : '، و${newAsk.length} محتاجة تحدد كاش ولا قسط'}';
    notifyListeners();
    await _autoPaySubs();
    await _notifyBatch(newPending);
    return added;
  }

  /// One notification per new operation, or a single grouped one when a
  /// scan brought several of the same kind. The very first scan (history)
  /// and old messages never notify.
  Future<void> _notifyBatch(List<ParsedSms> unknown) async {
    final batch = List<Txn>.from(_batchNew);
    _batchNew.clear();
    if (kvAll['scanDone'] != '1') {
      await _setKv('scanDone', '1');
      return;
    }
    final fresh = batch.where((t) => _isRecent(t.date)).toList();
    Future<void> group(List<Txn> l, NType type, String one, String many,
        String manyRoute) async {
      if (l.isEmpty) return;
      final total = l.fold(0.0, (a, t) => a + t.amount);
      if (l.length == 1) {
        final t = l.first;
        await pushNotification(type, one.replaceAll('{a}', '${money(t.amount)} ${curLabel()}').replaceAll('{t}', t.title),
            t.category, route: 'txn:${t.id}');
      } else {
        await pushNotification(
            type,
            '${l.length} $many',
            'بإجمالي ${money(total)} ${curLabel()}',
            route: manyRoute);
      }
    }
    await group([for (final t in fresh) if (t.type == 'expense' && !t.isIntl) t],
        NType.expense, 'صرفت {a} في {t}', 'عمليات صرف جديدة', 'expenses');
    await group([for (final t in fresh) if (t.type == 'income') t],
        NType.income, 'دخل {a}', 'عمليات دخل جديدة', 'expenses');
    await group([for (final t in fresh) if (t.type == 'transfer') t],
        NType.ownTransfer, 'تحويل بين حساباتك {a}', 'تحويلات بين حساباتك', 'expenses');
    await group([for (final t in fresh) if (t.isIntl) t],
        NType.intl, 'حوالة دولية {a}', 'حوالات دولية', 'intl');
    final unk = unknown.where((e) => _isRecent(e.sms.date)).toList();
    if (unk.isNotEmpty) {
      await pushNotification(
          NType.unknownCat,
          unk.length == 1
              ? 'عملية ${money(unk.first.amount ?? 0)} ${curLabel()} محتاجة تصنيف'
              : '${unk.length} عمليات محتاجة تصنيف',
          unk.length == 1 ? (unk.first.merchant ?? '') : '',
          route: 'pending');
    }
    await checkLowBalance();
  }

  final List<Txn> _batchNew = [];

  bool _isRecent(DateTime d) => DateTime.now().difference(d).inHours < 48;

  Future<bool> _insertParsed(dynamic d, ParsedSms p, String? cat,
      {bool own = false, bool skipInstallment = false}) async {
    final isExp = p.isExpense == true;
    final txn = Txn(
      title: own
          ? (isExp ? 'تحويل بين حساباتي (صادر)' : 'تحويل بين حساباتي (وارد)')
          : (p.merchant ?? kindLabel(p.kind!)),
      amount: p.amount!,
      type: own ? 'transfer' : (isExp ? 'expense' : 'income'),
      category: cat ?? 'أخرى',
      date: p.sms.date,
      note: [
        kindLabel(p.kind!),
        if (p.international) 'دولية',
        if (p.card != null) 'بطاقة ${p.card}',
      ].join(' - '),
      source: 'sms',
      smsKey: p.sms.key,
    );
    try {
      final id = await d.insert('transactions', txn.toMap()) as int;
      final saved = txn.copyWith(id: id);
      txns.add(saved);
      _batchNew.add(saved);
    } catch (_) {
      return false;
    }
    if (isExp && !own && !skipInstallment) {
      await _autoMarkInstallment(p, cat);
    }
    return true;
  }

  /// Applies one category to the given unknown transactions right away,
  /// and (when the merchant has a name) remembers it for next time.
  Future<void> classifyPending(List<ParsedSms> items, String category,
      {bool learn = true}) async {
    final d = await AppDb.instance.db;
    final own = category == 'بين حساباتي';
    for (final p in items) {
      if (importedSmsKeys.contains(p.sms.key)) continue;
      await _insertParsed(d, p, category, own: own);
      if (learn && !own) {
        final k = merchantKey(p.merchant ?? '');
        if (k.isNotEmpty) rules[k] = category;
      }
    }
    if (learn && !own) await _saveRules();
    final keys = items.map((e) => e.sms.key).toSet();
    pending = pending.where((e) => !keys.contains(e.sms.key)).toList();
    _sortTxns();
    notifyListeners();
  }

  /// The user said how a "purchase confirmed" message was paid.
  /// Cash: one normal expense. Installments: NO expense now (the full price
  /// is not money out yet); a plan is created and each installment counts
  /// when its own payment message arrives or is marked paid.
  Future<void> answerPurchase(ParsedSms p,
      {required bool installment, int months = 4}) async {
    final d = await AppDb.instance.db;
    if (importedSmsKeys.contains(p.sms.key)) {
      payAsk = payAsk.where((e) => e.sms.key != p.sms.key).toList();
      notifyListeners();
      return;
    }
    if (installment) {
      final m = months < 2 ? 2 : months;
      final total = p.amount!;
      final monthly = (total / m * 100).round() / 100;
      final merchant = (p.merchant ?? '').trim();
      final start = DateTime(p.sms.date.year, p.sms.date.month, 1);
      final plan = await addInstallment(Installment(
        name: merchant.isEmpty ? 'شراء بالقسط' : '$merchant (قسط)',
        totalAmount: total,
        monthlyAmount: monthly,
        months: m,
        startDate: start,
        // empty keyword: the later payment message (usually from Tabby/Tamara
        // or the bank, not the shop) matches by amount, so no second plan.
        keyword: '',
      ));
      // a debit of one installment may already be in the list
      for (final t in txns) {
        if (t.type != 'expense' || t.smsKey == null) continue;
        final dt = t.date.difference(p.sms.date);
        if (dt.inHours < -48 || dt.inDays > 7) continue;
        if ((t.amount - monthly).abs() > 0.03) continue;
        final mk = monthKeyOf(t.date);
        if (plan.monthKeys().contains(mk)) {
          await markPayment(plan.id!, mk, t.amount,
              source: 'sms', smsKey: t.smsKey, paidAt: t.date);
        }
        break;
      }
      handledKeys.add(p.sms.key);
      await _setKv('handled', jsonEncode(handledKeys.toList()));
    } else {
      var cat = categoryFor(p);
      if (cat == null || cat == 'أقساط') cat = 'أخرى';
      await _insertParsed(d, p, cat, skipInstallment: true);
      _sortTxns();
    }
    payAsk = payAsk.where((e) => e.sms.key != p.sms.key).toList();
    notifyListeners();
  }

  // ---- automatic daily backup ----------------------------------------

  static const _native = MethodChannel('mizaniyati/native');

  /// Keeps the last 2 backups: files 1 and 2 are written in turn, so the
  /// previous good copy is never touched while a new one is being written.
  Future<String> saveBackupRotating() async {
    final json = await exportBackup();
    final next = (kvAll['backupSlot'] == '1') ? 2 : 1;
    final name = 'mizaniyati-backup-$next.json';
    await _native.invokeMethod<String>(
        'saveBackup', {'name': name, 'content': json, 'overwrite': true});
    await _setKv('backupSlot', '$next');
    return name;
  }

  bool _autoBusy = false;
  String get lastAutoBackup => kvAll['lastAutoBackup'] ?? '';

  /// Saves a backup file to Downloads once per calendar day.
  Future<void> maybeAutoBackup() async {
    if (_autoBusy || !_ready) return;
    final now = DateTime.now();
    String p(int n) => n.toString().padLeft(2, '0');
    final today = '${now.year}-${p(now.month)}-${p(now.day)}';
    if (kvAll['lastAutoBackupDay'] == today) return;
    if (txns.isEmpty && installments.isEmpty && rules.isEmpty && goals.isEmpty) {
      return;
    }
    _autoBusy = true;
    try {
      await saveBackupRotating();
      await _setKv('lastAutoBackupDay', today);
      await _setKv('lastAutoBackup', '$today ${p(now.hour)}:${p(now.minute)}');
      notifyListeners();
    } catch (_) {
      // Retry on the next app open; tell the user once per day.
      if (kvAll['backupFailDay'] != today) {
        await _setKv('backupFailDay', today);
        await pushNotification(NType.backupFail, 'النسخة الاحتياطية فشلت',
            'هحاول تاني لما تفتح التطبيق. ممكن تعمل نسخة يدوي من الإعدادات.',
            route: 'settings');
      }
    } finally {
      _autoBusy = false;
    }
  }

  static bool _isConfirmationPlan(Installment i) =>
      i.name.endsWith('(قسط)') || i.name == 'شراء بالقسط';

  /// Purchase confirmation + a debit that is exactly total / n (n = 2, 3, 4,
  /// 6, 12): it is an installment purchase and the debit is its first
  /// payment. Creates the plan, links the debit, and returns true.
  Future<bool> _autoConfirmInstallment(
      ParsedSms c, List<ParsedSms> batch) async {
    // How much a payment may exceed total / n: BNPL debits can carry a fee,
    // other debits only a little on the same day.
    int? infer(double amt, DateTime when, bool bnpl) {
      final sameDay = when.difference(c.sms.date).inHours.abs() <= 24;
      final room = bnpl ? 0.05 : (sameDay ? 0.02 : 0.0);
      return inferInstallmentMonths(c.amount!, amt, feeRoom: room);
    }

    String? hitKey;
    DateTime? hitDate;
    double? hitAmount;
    int? n;
    // Prefer the debit nearest in time to the confirmation.
    final cands = <(ParsedSms, int)>[];
    for (final q in batch) {
      if (identical(q, c) || isPurchaseConfirmation(q)) continue;
      if (q.isExpense != true || q.amount == null) continue;
      if (!installmentSourceOk(q, c.merchant)) continue;
      final dt = q.sms.date.difference(c.sms.date);
      if (dt.inHours < -48 || dt.inDays > 7) continue;
      final k = infer(q.amount!, q.sms.date, mentionsBnpl(q));
      if (k != null) cands.add((q, k));
    }
    cands.sort((x, y) => x.$1.sms.date
        .difference(c.sms.date)
        .abs()
        .compareTo(y.$1.sms.date.difference(c.sms.date).abs()));
    if (cands.isNotEmpty) {
      final q = cands.first.$1;
      hitKey = q.sms.key;
      hitDate = q.sms.date;
      hitAmount = q.amount;
      n = cands.first.$2;
    } else {
      // the debit may have been imported in an earlier scan
      for (final t in txns) {
        if (t.type != 'expense' || t.smsKey == null) continue;
        final dt = t.date.difference(c.sms.date);
        if (dt.inHours < -48 || dt.inDays > 7) continue;
        final bnpl = ['tabby', 'تابي', 'tamara', 'تمارا']
            .any((w) => t.title.toLowerCase().contains(w));
        if (!bnpl && t.category != 'أقساط' && !sameMerchant(t.title, c.merchant)) {
          continue;
        }
        final k = infer(t.amount, t.date, bnpl);
        if (k != null) {
          hitKey = t.smsKey;
          hitDate = t.date;
          hitAmount = t.amount;
          n = k;
          break;
        }
      }
    }
    if (n == null || hitKey == null) return false;
    final merchant = (c.merchant ?? '').trim();
    final name = merchant.isEmpty ? 'شراء بالقسط' : '$merchant (قسط)';
    // The real payment defines the installment (it may include a fee).
    final real = hitAmount!;
    final mk = monthKeyOf(hitDate!);
    final d = await AppDb.instance.db;
    // The debit may already have its own auto-made plan: reuse it.
    final linked = payments.where((e) => e.smsKey == hitKey).toList();
    if (linked.isNotEmpty) {
      final i = installments.indexWhere((e) => e.id == linked.first.installmentId);
      if (i >= 0) {
        final old = installments[i];
        final upd = Installment(
          id: old.id,
          name: name,
          totalAmount: real * n,
          monthlyAmount: real,
          months: n,
          startDate: DateTime(c.sms.date.year, c.sms.date.month, 1),
          keyword: '',
        );
        await d.update('installments', upd.toMap(),
            where: 'id = ?', whereArgs: [old.id]);
        installments[i] = upd;
        handledKeys.add(c.sms.key);
        await _setKv('handled', jsonEncode(handledKeys.toList()));
        notifyListeners();
        return true;
      }
    }
    final inst = await addInstallment(Installment(
      name: name,
      totalAmount: real * n,
      monthlyAmount: real,
      months: n,
      startDate: DateTime(c.sms.date.year, c.sms.date.month, 1),
      keyword: '',
    ));
    if (inst.monthKeys().contains(mk)) {
      await markPayment(inst.id!, mk, real,
          source: 'sms', smsKey: hitKey, paidAt: hitDate);
    }
    handledKeys.add(c.sms.key);
    await _setKv('handled', jsonEncode(handledKeys.toList()));
    return true;
  }

  Future<void> _autoMarkInstallment(ParsedSms p, [String? cat]) async {
    // already linked to a plan (e.g. the first installment found together
    // with its purchase confirmation): nothing more to do.
    if (payments.any((e) => e.smsKey == p.sms.key)) return;
    final r = matchPayment(
        p: p, plans: installments, payments: payments, txns: txns);
    final best = r.best;
    if (best != null) {
      if (r.ambiguous) {
        await _askWhichInstallment(p, r);
      } else {
        await _linkPayment(p, best);
      }
      return;
    }
    await _autoCreateInstallment(p, cat);
  }

  /// Links a bank payment to the first unpaid month of [c]'s plan (early
  /// payments included). The real amount becomes the plan's amount.
  Future<void> _linkPayment(ParsedSms p, MatchCandidate c) async {
    final inst = c.plan;
    await markPayment(inst.id!, c.due.monthKey, p.amount!,
        source: 'sms', smsKey: p.sms.key, paidAt: p.sms.date);
    if ((p.amount! - inst.monthlyAmount).abs() > 0.005) {
      final d = await AppDb.instance.db;
      final i = installments.indexWhere((e) => e.id == inst.id);
      final upd = Installment(
        id: inst.id,
        name: inst.name,
        totalAmount: p.amount! * inst.months,
        monthlyAmount: p.amount!,
        months: inst.months,
        startDate: inst.startDate,
        keyword: inst.keyword,
      );
      await d.update('installments', upd.toMap(),
          where: 'id = ?', whereArgs: [inst.id]);
      if (i >= 0) installments[i] = upd;
      notifyListeners();
    }
  }

  // ---- payments that could belong to more than one plan ---------------

  List<Map<String, dynamic>> get instAsks => _decodeList(kvAll['instAsks']);

  Future<void> _askWhichInstallment(ParsedSms p, MatchResult r) async {
    final asks = instAsks;
    if (asks.any((e) => e['key'] == p.sms.key)) return;
    asks.add({
      'key': p.sms.key,
      'ids': [for (final c in r.candidates.where((c) => c.signals.count == r.best!.signals.count)) c.plan.id],
      'amount': p.amount,
      'title': p.merchant ?? 'دفعة',
      'ts': p.sms.date.millisecondsSinceEpoch,
    });
    await _setKv('instAsks', jsonEncode(asks));
    notifyListeners();
    await pushNotification(
        NType.instAsk,
        'دفعة ${money(p.amount!)} ${curLabel()} لأنهي قسط؟',
        'اضغط واختار القسط',
        route: 'instAsk');
  }

  /// The user chose which plan a payment belongs to.
  Future<bool> answerInstallmentAsk(String smsKey, int planId) async {
    final asks = instAsks;
    final i = asks.indexWhere((e) => e['key'] == smsKey);
    if (i < 0) return false;
    final plan = installments.where((e) => e.id == planId);
    if (plan.isEmpty) return false;
    final t = txns.where((e) => e.smsKey == smsKey);
    final amount = (asks[i]['amount'] as num?)?.toDouble() ?? (t.isEmpty ? 0 : t.first.amount);
    final due = nextDueFor(plan.first, payments, txns);
    if (due == null) return false;
    await markPayment(planId, due.monthKey, amount,
        source: 'sms',
        smsKey: smsKey,
        paidAt: t.isEmpty ? DateTime.now() : t.first.date);
    asks.removeAt(i);
    await _setKv('instAsks', jsonEncode(asks));
    notifyListeners();
    return true;
  }

  /// An installment payment with no matching plan: the plan is created in
  /// the installments section and this payment is marked as paid.
  Future<void> _autoCreateInstallment(ParsedSms p, String? cat) async {
    final plan = autoInstallmentPlan(p, cat, DateTime.now());
    if (plan == null) return;
    final inst = await addInstallment(plan);
    await markPayment(inst.id!, monthKeyOf(p.sms.date), p.amount!,
        source: 'sms', smsKey: p.sms.key, paidAt: p.sms.date);
  }

  // ---- backup / restore ---------------------------------------------

  Future<String> exportBackup() async {
    final d = await AppDb.instance.db;
    final data = {
      'app': 'mizaniyati',
      'version': 3,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': kvAll,
      'transactions': await d.query('transactions'),
      'installments': await d.query('installments'),
      'installment_payments': await d.query('installment_payments'),
    };
    return jsonEncode(data);
  }

  /// Returns null when OK, or an Arabic error message.
  Future<String?> importBackup(String json) async {
    Map<String, dynamic> data;
    try {
      final v = jsonDecode(json);
      if (v is! Map<String, dynamic>) return 'الملف مش نسخة احتياطية صالحة';
      data = v;
    } catch (_) {
      return 'الملف مش نسخة احتياطية صالحة';
    }
    if (data['app'] != 'mizaniyati' ||
        data['transactions'] is! List ||
        data['installments'] is! List ||
        data['installment_payments'] is! List) {
      return 'الملف ده مش نسخة احتياطية من ميزانيتي';
    }
    try {
      final d = await AppDb.instance.db;
      await d.transaction((tx) async {
        await tx.delete('transactions');
        await tx.delete('installments');
        await tx.delete('installment_payments');
        await tx.delete('kv');
        final b = tx.batch();
        for (final r in data['transactions'] as List) {
          b.insert('transactions', Map<String, Object?>.from(r as Map));
        }
        for (final r in data['installments'] as List) {
          b.insert('installments', Map<String, Object?>.from(r as Map));
        }
        for (final r in data['installment_payments'] as List) {
          b.insert('installment_payments', Map<String, Object?>.from(r as Map));
        }
        final st = data['settings'];
        if (st is Map) {
          st.forEach((k, v) =>
              b.insert('kv', {'k': k.toString(), 'v': v.toString()}));
        }
        await b.commit(noResult: true);
      });
    } catch (e) {
      return 'حصلت مشكلة وقت الاسترجاع. بياناتك الحالية متغيرتش.';
    }
    try {
      await renameLegacyCategories(await AppDb.instance.db);
    } catch (_) {}
    await init();
    return null;
  }

  List<Insight> get insights => buildInsights(
        txns: txns,
        installments: installments,
        payments: payments,
        goals: [
          for (final g in goals) g.copyWith(saved: savedOf(g.id)),
        ],
        now: DateTime.now(),
        reminder: reminder,
      );

  Future<Txn> addTxn(Txn t) async {
    final d = await AppDb.instance.db;
    final id = await d.insert('transactions', t.toMap());
    final saved = t.copyWith(id: id);
    txns.insert(0, saved);
    _sortTxns();
    notifyListeners();
    return saved;
  }

  Future<void> updateTxn(Txn t) async {
    final d = await AppDb.instance.db;
    final old = txns.where((e) => e.id == t.id).cast<Txn?>().firstWhere(
        (e) => true,
        orElse: () => null);
    if (old != null &&
        t.isExpense &&
        old.category != t.category &&
        t.title.trim().isNotEmpty) {
      // The user fixed a category by hand: remember it for this merchant.
      rules[merchantKey(t.title)] = t.category;
      await _saveRules();
    }
    await d
        .update('transactions', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
    final i = txns.indexWhere((e) => e.id == t.id);
    if (i >= 0) txns[i] = t;
    _sortTxns();
    notifyListeners();
  }

  /// Moves the transaction to the trash (it can be restored later).
  Future<Txn?> deleteTxn(int id) async {
    final i = txns.indexWhere((e) => e.id == id);
    if (i < 0) return null;
    final t = txns[i];
    final d = await AppDb.instance.db;
    await d.delete('transactions', where: 'id = ?', whereArgs: [id]);
    txns.removeAt(i);
    trash.insert(0, {
      ...t.toMap(),
      'deletedAt': DateTime.now().millisecondsSinceEpoch,
    });
    if (trash.length > 300) trash = trash.sublist(0, 300);
    await _setKv('trash', jsonEncode(trash));
    notifyListeners();
    return t;
  }

  /// Brings a deleted transaction back. Returns false if it can't.
  Future<bool> restoreTxn(int trashIndex) async {
    if (trashIndex < 0 || trashIndex >= trash.length) return false;
    final m = Map<String, Object?>.from(trash[trashIndex]);
    m.remove('deletedAt');
    m.remove('id');
    final t = Txn.fromMap(m);
    final d = await AppDb.instance.db;
    try {
      final id = await d.insert('transactions', t.toMap());
      txns.add(t.copyWith(id: id));
    } catch (_) {
      return false;
    }
    trash.removeAt(trashIndex);
    await _setKv('trash', jsonEncode(trash));
    _sortTxns();
    notifyListeners();
    return true;
  }

  Future<bool> restoreLastDeleted() => restoreTxn(0);

  Future<void> purgeTrashItem(int trashIndex) async {
    if (trashIndex < 0 || trashIndex >= trash.length) return;
    trash.removeAt(trashIndex);
    await _setKv('trash', jsonEncode(trash));
    notifyListeners();
  }

  Future<void> emptyTrash() async {
    trash = [];
    await _setKv('trash', '[]');
    notifyListeners();
  }

  /// Sets the available balance to [target] with a "تعديل الرصيد" entry in
  /// the transactions list. It is never counted as income or expense.
  Future<void> setBalance(double target) async {
    final before = availableBalance;
    if ((target - before).abs() < 0.005) return;
    await addTxn(Txn(
      title: 'تعديل الرصيد',
      amount: target - before,
      type: 'adjustment',
      category: 'تعديل الرصيد',
      date: DateTime.now(),
    ));
    adjLog.insert(0, {
      'from': before,
      'to': target,
      'at': DateTime.now().millisecondsSinceEpoch,
    });
    await _setKv('balAdjLog', jsonEncode(adjLog));
    notifyListeners();
  }

  void _sortTxns() {
    txns.sort((a, b) {
      final c = b.date.compareTo(a.date);
      if (c != 0) return c;
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });
  }

  Future<Installment> addInstallment(Installment inst) async {
    final d = await AppDb.instance.db;
    final id = await d.insert('installments', inst.toMap());
    final saved = Installment(
      id: id,
      name: inst.name,
      totalAmount: inst.totalAmount,
      monthlyAmount: inst.monthlyAmount,
      months: inst.months,
      startDate: inst.startDate,
      keyword: inst.keyword,
    );
    installments.insert(0, saved);
    notifyListeners();
    return saved;
  }

  Future<void> deleteInstallment(int id) async {
    final d = await AppDb.instance.db;
    await d.delete('installments', where: 'id = ?', whereArgs: [id]);
    await d.delete('installment_payments',
        where: 'installment_id = ?', whereArgs: [id]);
    installments.removeWhere((e) => e.id == id);
    payments.removeWhere((e) => e.installmentId == id);
    notifyListeners();
  }

  Future<void> markPayment(int installmentId, String month, double amount,
      {String source = 'manual', String? smsKey, DateTime? paidAt}) async {
    final d = await AppDb.instance.db;
    final existing = payments.where(
        (e) => e.installmentId == installmentId && e.month == month);
    if (existing.isNotEmpty) return;
    final pay = InstallmentPayment(
      installmentId: installmentId,
      month: month,
      amount: amount,
      source: source,
      smsKey: smsKey,
      paidAt: paidAt ?? DateTime.now(),
    );
    final id = await d.insert('installment_payments', pay.toMap());
    payments.add(InstallmentPayment(
      id: id,
      installmentId: pay.installmentId,
      month: pay.month,
      amount: pay.amount,
      source: pay.source,
      smsKey: pay.smsKey,
      paidAt: pay.paidAt,
    ));
    notifyListeners();
  }

  Future<void> unmarkPayment(int installmentId, String month) async {
    final d = await AppDb.instance.db;
    await d.delete('installment_payments',
        where: 'installment_id = ? AND month = ?',
        whereArgs: [installmentId, month]);
    payments.removeWhere(
        (e) => e.installmentId == installmentId && e.month == month);
    notifyListeners();
  }

  bool isPaid(int installmentId, String month) => payments
      .any((e) => e.installmentId == installmentId && e.month == month);

  Set<String> paidMonthsOf(int installmentId) => payments
      .where((e) => e.installmentId == installmentId)
      .map((e) => e.month)
      .toSet();

  /// The general account (kept under its old name for the screens).
  double get availableBalance => generalBalance;

  /// All the user's money in the app: general + main savings + goals.
  double get totalBalance => generalBalance + savingsTotal;

  Future<void> _saveSubs() async {
    await _setKv('mySubs', jsonEncode([for (final x in mySubs) x.toJson()]));
    notifyListeners();
  }

  Future<void> addSub(String name, double amount, int day) async {
    if (name.trim().isEmpty || amount <= 0) return;
    mySubs = [
      ...mySubs,
      ManualSub(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          name: name.trim(),
          amount: amount,
          day: day.clamp(1, 31)),
    ];
    await _saveSubs();
  }

  Future<void> editSub(String id, {String? name, double? amount, int? day}) async {
    mySubs = [
      for (final x in mySubs)
        x.id == id ? x.copyWith(name: name, amount: amount, day: day) : x
    ];
    await _saveSubs();
  }

  Future<void> removeSub(String id) async {
    mySubs = mySubs.where((x) => x.id != id).toList();
    await _saveSubs();
  }

  Future<void> setSubPaid(String id, bool paid, [DateTime? now]) async {
    final n = now ?? DateTime.now();
    mySubs = [
      for (final x in mySubs)
        x.id == id
            ? x.copyWith(paidMonth: paid ? ManualSub.monthKey(n) : '')
            : x
    ];
    await _saveSubs();
  }

  /// A subscription is marked paid by itself when an expense this month
  /// carries its name (same merchant) with an amount within 5 of it.
  Future<void> _autoPaySubs() async {
    final n = DateTime.now();
    var changed = false;
    for (final x in mySubs) {
      if (x.paidFor(n)) continue;
      final k = merchantKey(x.name);
      if (k.isEmpty) continue;
      final hit = txns.any((t) =>
          t.isExpense &&
          t.date.year == n.year &&
          t.date.month == n.month &&
          merchantKey(t.title) == k &&
          (t.amount - x.amount).abs() <= 5);
      if (hit) {
        mySubs = [
          for (final y in mySubs)
            y.id == x.id ? y.copyWith(paidMonth: ManualSub.monthKey(n)) : y
        ];
        changed = true;
      }
    }
    if (changed) await _saveSubs();
  }

  /// Reminder in the app: subscription due in 3 days or less, once per month.
  Future<void> _notifySubsDue() async {
    final n = DateTime.now();
    final today = DateTime(n.year, n.month, n.day);
    for (final x in mySubs) {
      if (x.paidFor(n)) continue;
      final due = x.dueIn(n.year, n.month);
      final left = due.difference(today).inDays;
      if (left > 3) continue;
      final key = 'subDue:${x.id}:${ManualSub.monthKey(n)}';
      if (kvAll[key] == '1') continue;
      kvAll[key] = '1';
      await _setKv(key, '1');
      final when = left == 0
          ? 'النهاردة'
          : left < 0
              ? 'فات موعده'
              : 'بعد $left يوم';
      await pushNotification(NType.subDue, 'اشتراك ${x.name}: $when',
          '${money(x.amount)} ${curLabel()}',
          route: 'installments');
    }
  }

  List<ManualSub> get subsSorted {
    final n = DateTime.now();
    final l = [...mySubs];
    l.sort((a, b) => a.nextDue(n).compareTo(b.nextDue(n)));
    return l;
  }

  /// Unpaid installments due this month (or overdue): month by month.
  double reservedForInstallments([DateTime? now]) {
    final n = now ?? DateTime.now();
    final nextMonth = DateTime(n.year, n.month + 1, 1);
    var v = 0.0;
    for (final i in installments) {
      final nd = nextDueOf(i);
      if (nd != null && nd.date.isBefore(nextMonth)) v += i.monthlyAmount;
    }
    return v;
  }

  /// Confirmed subscriptions whose next charge falls in this month.
  double reservedForSubs([DateTime? now]) {
    final n = now ?? DateTime.now();
    var v = 0.0;
    for (final x in mySubs) {
      if (!x.paidFor(n)) v += x.amount;
    }
    return v;
  }

  double get reservedTotal => reservedForInstallments() + reservedForSubs();

  /// The big home number: what can be spent on food and drink now. Goal
  /// money is already out of the available balance; international
  /// transfers have already reduced the balance when they were sent.
  double get availableToSpend => availableBalance - reservedTotal;

  (double income, double expense) monthSummary(int year, int month) {
    var inc = 0.0, exp = 0.0;
    for (final t in txns) {
      if (t.date.year == year && t.date.month == month) {
        if (t.countsExpense) {
          exp += t.amount;
        } else if (t.type == 'income') {
          inc += t.amount;
        }
      }
    }
    return (inc, exp);
  }

  Map<String, double> categoryTotals(int year, int month,
      {String type = 'expense'}) {
    final out = <String, double>{};
    for (final t in txns) {
      if (t.type == type &&
          !(type == 'expense' && t.isIntl) &&
          t.date.year == year &&
          t.date.month == month) {
        out[t.category] = (out[t.category] ?? 0) + t.amount;
      }
    }
    return out;
  }

  (double, double) rangeSummary(DateTime from, DateTime to) {
    var inc = 0.0, exp = 0.0;
    for (final t in txns) {
      if (t.date.isBefore(from) || !t.date.isBefore(to)) continue;
      if (t.countsExpense) {
        exp += t.amount;
      } else if (t.type == 'income') {
        inc += t.amount;
      }
    }
    return (inc, exp);
  }

  Map<String, double> categoryTotalsRange(DateTime from, DateTime to) {
    final out = <String, double>{};
    for (final t in txns) {
      if (!t.countsExpense) continue;
      if (t.date.isBefore(from) || !t.date.isBefore(to)) continue;
      out[t.category] = (out[t.category] ?? 0) + t.amount;
    }
    return out;
  }

  /// International transfers sent abroad in the period (own section).
  double intlTotal(DateTime from, DateTime to) => txns
      .where((t) => t.isIntl && !t.date.isBefore(from) && t.date.isBefore(to))
      .fold(0.0, (s, t) => s + t.amount);

  double transfersTotal(DateTime from, DateTime to) {
    var v = 0.0;
    for (final t in txns) {
      if (t.isTransfer && !t.date.isBefore(from) && t.date.isBefore(to)) {
        v += t.amount;
      }
    }
    return v;
  }

  List<Txn> txnsOfMonth(int year, int month, {String? type}) => txns
      .where((t) =>
          t.date.year == year &&
          t.date.month == month &&
          (type == null || t.type == type))
      .toList();

  List<(double, double)> yearSeries(int year) {
    final out = List<(double, double)>.filled(12, (0.0, 0.0));
    for (final t in txns) {
      if (t.date.year == year && (t.countsExpense || t.type == 'income')) {
        final cur = out[t.date.month - 1];
        out[t.date.month - 1] = t.countsExpense
            ? (cur.$1, cur.$2 + t.amount)
            : (cur.$1 + t.amount, cur.$2);
      }
    }
    return out;
  }

  double yearTotal(int year, {required String type}) {
    var sum = 0.0;
    for (final t in txns) {
      if (t.date.year == year &&
          t.type == type &&
          !(type == 'expense' && t.isIntl)) {
        sum += t.amount;
      }
    }
    return sum;
  }

  Set<String> get importedSmsKeys => {
        for (final t in txns)
          if (t.smsKey != null) t.smsKey!,
        ...handledKeys,
        // deleted ones must not come back on the next scan
        for (final m in trash)
          if (m['sms_key'] != null) m['sms_key'] as String,
      };
}
