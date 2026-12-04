import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/models.dart';
import '../utils.dart';
import 'installment_schedule.dart';
import 'notif_center.dart' show isQuietHour;

/// Reminder settings the user controls from the settings screen.
class ReminderSettings {
  final bool on;
  final int daysBefore;
  final int hour;
  final int minute;
  final bool dueDay;

  const ReminderSettings({
    this.on = true,
    this.daysBefore = 7,
    this.hour = 9,
    this.minute = 0,
    this.dueDay = true,
  });
}

String daysWord(int n) {
  if (n == 1) return 'يوم';
  if (n == 2) return 'يومين';
  if (n >= 3 && n <= 10) return '$n أيام';
  return '$n يوم';
}

String installmentsWord(int n) {
  if (n == 1) return 'قسط واحد';
  if (n == 2) return 'قسطين';
  if (n >= 3 && n <= 10) return '$n أقساط';
  return '$n قسط';
}

/// Real phone notifications for installments, scheduled on the phone itself.
class NotificationService {
  NotificationService._();
  static final NotificationService I = NotificationService._();

  static const _native = MethodChannel('mizaniyati/native');
  static const _channelId = 'installments_v1';
  static const _paidAction = 'paid';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// (installmentId, markPaid): set by the app.
  void Function(int installmentId, bool markPaid)? onOpen;

  Future<void> init() async {
    if (_ready || kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      var name = 'Asia/Riyadh';
      try {
        final n = await _native.invokeMethod<String>('getTimeZone');
        if (n != null && n.isNotEmpty) name = n;
      } catch (_) {}
      try {
        tz.setLocalLocation(tz.getLocation(name));
      } catch (_) {
        tz.setLocalLocation(tz.getLocation('Asia/Riyadh'));
      }
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_notify'),
        ),
        onDidReceiveNotificationResponse: _onResponse,
      );
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        _channelId,
        'تنبيهات الأقساط',
        description: 'تذكير بمواعيد الأقساط',
        importance: Importance.high,
      ));
      _ready = true;
    } catch (e) {
      debugPrint('notifications init failed: $e');
    }
  }

  Future<void> handleLaunch() async {
    if (!_ready) return;
    try {
      final d = await _plugin.getNotificationAppLaunchDetails();
      final r = d?.notificationResponse;
      if (d != null && d.didNotificationLaunchApp && r != null) {
        _onResponse(r);
      }
    } catch (_) {}
  }

  void _onResponse(NotificationResponse r) {
    final p = r.payload ?? '';
    if (p.startsWith('route:')) {
      onRoute?.call(p.substring(6));
      return;
    }
    if (!p.startsWith('inst:')) return;
    final id = int.tryParse(p.substring(5));
    if (id == null) return;
    onOpen?.call(id, r.actionId == _paidAction);
  }

  Future<bool> enabled() async {
    if (!_ready) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> openSystemSettings() async {
    try {
      await _native.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }

  NotificationDetails _details(String body, {bool action = true, bool silent = false}) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        silent ? 'installments_silent_v1' : _channelId,
        silent ? 'تنبيهات الأقساط (صامتة)' : 'تنبيهات الأقساط',
        channelDescription: 'تذكير بمواعيد الأقساط',
        importance: silent ? Importance.low : Importance.high,
        priority: silent ? Priority.low : Priority.high,
        playSound: !silent,
        enableVibration: !silent,
        icon: 'ic_stat_notify',
        color: const Color(0xFF0F766E),
        category: AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.private,
        styleInformation: BigTextStyleInformation(body),
        groupKey: 'installments',
        actions: action
            ? const [
                AndroidNotificationAction(_paidAction, 'تم السداد',
                    showsUserInterface: true, cancelNotification: true),
              ]
            : null,
      ),
    );
  }

  tz.TZDateTime _at(DateTime day, int hour, int minute) =>
      tz.TZDateTime(tz.local, day.year, day.month, day.day, hour, minute);

  int quietFrom = 23, quietTo = 7;

  Future<void> _schedule(
      int id, tz.TZDateTime when, String title, String body, int instId) async {
    if (!when.isAfter(tz.TZDateTime.now(tz.local))) return;
    final quiet = isQuietHour(when, fromHour: quietFrom, toHour: quietTo);
    Future<void> go(AndroidScheduleMode mode) => _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: when,
          notificationDetails: _details(body, silent: quiet),
          androidScheduleMode: mode,
          payload: 'inst:$instId',
        );
    try {
      await go(AndroidScheduleMode.exactAllowWhileIdle);
    } catch (_) {
      try {
        await go(AndroidScheduleMode.inexactAllowWhileIdle);
      } catch (e) {
        debugPrint('schedule failed: $e');
      }
    }
  }

  /// Rebuilds every pending reminder from the current data.
  Future<void> sync({
    required ReminderSettings settings,
    required List<Installment> installments,
    required List<InstallmentPayment> payments,
    required List<Txn> txns,
    bool weekOn = true,
    bool dueOn = true,
    bool lateOn = true,
    int quietFrom = 23,
    int quietTo = 7,
  }) async {
    if (!_ready) return;
    this.quietFrom = quietFrom;
    this.quietTo = quietTo;
    try {
      await _plugin.cancelAllPendingNotifications();
      if (!settings.on) return;
      final cur = curLabel();
      for (final inst in installments) {
        final nd = nextDueFor(inst, payments, txns);
        if (nd == null || inst.id == null) continue;
        final id = inst.id!;
        final base = id * 10;
        final amount = '${money(inst.monthlyAmount)} $cur';
        final left = nd.remaining - 1;
        final tail =
            left > 0 ? ' باقي ${installmentsWord(left)}.' : ' ده آخر قسط.';
        final d = dayMonth(nd.date);

        if (weekOn && settings.daysBefore > 0) {
          final day = nd.date.subtract(Duration(days: settings.daysBefore));
          await _schedule(
              base,
              _at(day, settings.hour, settings.minute),
              'قسط قرّب',
              'قسط ${inst.name} $amount يوم $d (بعد ${daysWord(settings.daysBefore)}).$tail',
              id);
        }
        if (dueOn && settings.dueDay) {
          await _schedule(
              base + 1,
              _at(nd.date, settings.hour, settings.minute),
              'قسط النهاردة',
              'النهاردة قسط ${inst.name} $amount.$tail',
              id);
        }
        for (var k = 1; lateOn && k <= 3; k++) {
          await _schedule(
              base + 1 + k,
              _at(nd.date.add(Duration(days: k)), settings.hour,
                  settings.minute),
              'قسط متأخر',
              'قسط ${inst.name} $amount متأخر ${daysWord(k)} (من $d). تم سداده؟',
              id);
        }
      }
    } catch (e) {
      debugPrint('reminder sync failed: $e');
    }
  }

  Future<void> showPaymentRecorded(
      Installment inst, double amount, NextDue? next) async {
    if (!_ready) return;
    final cur = curLabel();
    var name = inst.name.trim();
    if (name.endsWith('(قسط)')) name = name.substring(0, name.length - 5).trim();
    if (name.isEmpty || name.length > 24 || RegExp(r'\d').hasMatch(name)) {
      name = 'القسط';
    }
    final body = next == null
        ? 'اتسجلت دفعة $name: ${money(amount)} $cur. خلصت الأقساط!'
        : 'اتسجلت دفعة $name: ${money(amount)} $cur. القسط الجاي يوم ${dayMonth(next.date)}.';
    try {
      await _plugin.show(
        id: (inst.id ?? 0) * 10 + 9,
        title: 'اتسجلت دفعة',
        body: body,
        notificationDetails: _details(body, action: false),
        payload: 'inst:${inst.id}',
      );
    } catch (_) {}
  }

  /// A general app notification (spending, goals, alerts...). Tapping it
  /// opens [route] (see AppNotification.route). Silent in quiet hours.
  Future<void> showApp({
    required int id,
    required String title,
    required String body,
    required String route,
    bool silent = false,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body.isEmpty ? title : body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            silent ? 'app_silent_v1' : 'app_v1',
            silent ? 'إشعارات صامتة' : 'إشعارات التطبيق',
            channelDescription: 'عمليات وأهداف وتنبيهات',
            importance: silent ? Importance.low : Importance.high,
            priority: silent ? Priority.low : Priority.high,
            playSound: !silent,
            enableVibration: !silent,
            icon: 'ic_stat_notify',
            color: const Color(0xFF0F766E),
            visibility: NotificationVisibility.private,
            styleInformation: BigTextStyleInformation(body.isEmpty ? title : body),
          ),
        ),
        payload: 'route:$route',
      );
    } catch (_) {}
  }

  /// (route): set by the app for notifications made by [showApp].
  void Function(String route)? onRoute;

  Future<void> showTest() async {
    if (!_ready) return;
    const body = 'ده تنبيه تجريبي: قسط تابي 151 ر.س يوم 1/11. باقي 3 أقساط.';
    try {
      await _plugin.show(
        id: 999999,
        title: 'قسط قرّب',
        body: body,
        notificationDetails: _details(body, action: false),
      );
    } catch (_) {}
  }
}
