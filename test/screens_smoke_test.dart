import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/screens/home_screen.dart';
import 'package:mizaniyati/screens/savings_screen.dart';
import 'package:mizaniyati/screens/notif_settings_screen.dart';
import 'package:mizaniyati/screens/notifications_screen.dart';
import 'package:mizaniyati/services/notif_center.dart';
import 'package:mizaniyati/state/app_state.dart';
import 'package:mizaniyati/theme.dart';
import 'package:mizaniyati/utils.dart';

Widget wrap(Widget w) => MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(),
      home: w,
    );

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
  }
  await tester.pumpAndSettle();
}

void main() {
  final s = AppState.I;
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  void seed() {
    final now = DateTime.now();
    s.notifs = [
      AppNotification(id: 'a', type: 'expense', title: 'صرفت 45 ر.س في بنده', body: 'بقالة', ts: now.millisecondsSinceEpoch, route: 'txn:1'),
      AppNotification(id: 'b', type: 'instLate', title: 'قسط تابي متأخر', body: '185 ر.س', ts: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch, route: 'inst:1', read: true),
      AppNotification(id: 'c', type: 'goalDone', title: 'هدف عربية اكتمل', body: '', ts: now.subtract(const Duration(days: 3)).millisecondsSinceEpoch, route: 'goals'),
    ];
  }

  testWidgets('notifications page: list, filter, tap marks read and routes', (tester) async {
    seed();
    s.routeRequest.value = null;
    await tester.pumpWidget(wrap(Builder(
        builder: (c) => Scaffold(
            body: TextButton(
                onPressed: () => Navigator.of(c).push(MaterialPageRoute(
                    builder: (_) => const NotificationsScreen())),
                child: const Text('open'))))));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('صرفت 45 ر.س في بنده'), findsOneWidget);
    expect(find.text('قسط تابي متأخر'), findsOneWidget);
    // filter: only goals
    await tester.tap(find.text('أهداف'));
    await tester.pumpAndSettle();
    expect(find.text('قسط تابي متأخر'), findsNothing);
    expect(find.text('هدف عربية اكتمل'), findsOneWidget);
    await tester.tap(find.text('الكل'));
    await tester.pumpAndSettle();
    // tap an unread one
    expect(s.unreadCount, 2);
    await tester.tap(find.text('صرفت 45 ر.س في بنده'));
    await settle(tester);
    expect(s.routeRequest.value, 'txn:1');
    expect(s.notifs.firstWhere((n) => n.id == 'a').read, isTrue);
    expect(find.text('open'), findsOneWidget); // popped back
  });

  testWidgets('empty notifications page', (tester) async {
    s.notifs = [];
    await tester.pumpWidget(wrap(const NotificationsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('مفيش إشعارات'), findsOneWidget);
  });

  testWidgets('notification settings: every type has a switch', (tester) async {
    s.notifOn = {};
    await tester.binding.setSurfaceSize(const Size(400, 4000));
    await tester.pumpWidget(wrap(const NotifSettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNWidgets(NType.values.length));
    await tester.binding.setSurfaceSize(null);
  });

  Future<void> resetData() async {
    s.txns = [];
    s.goals = [];
    s.installments = [];
    s.payments = [];
    s.mySubs = [];
    s.notifs = [];
    s.kvAll = {};
  }

  testWidgets('home shows available, month totals, recent', (tester) async {
    await resetData();
    final now = DateTime.now();
    s.txns = [
      Txn(id: 1, title: 'راتب', amount: 6000, type: 'income', category: 'راتب', date: now),
      Txn(id: 2, title: 'بنده', amount: 45, type: 'expense', category: 'بقالة', date: now),
    ];
    await tester.binding.setSurfaceSize(const Size(400, 900));
    await tester.pumpWidget(wrap(Scaffold(body: HomeScreen(onNavigate: (_) {}))));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('availableValue'))).data, money(5955));
    expect(find.text('بنده'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('toggleHide')));
    await settle(tester);
    expect(find.text('••••'), findsWidgets);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('savings screen: add goal, move, contribute', (tester) async {
    await resetData();
    s.txns = [
      Txn(id: 1, title: 'راتب', amount: 1000, type: 'income', category: 'راتب', date: DateTime.now()),
    ];
    await tester.binding.setSurfaceSize(const Size(400, 1200));
    await tester.pumpWidget(wrap(const GoalsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('toSavings')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('askField')), '400');
    await tester.tap(find.byKey(const ValueKey('askOk')));
    await settle(tester);
    expect(s.mainSavings, 400);
    expect(s.generalBalance, 600);
    await tester.tap(find.byKey(const ValueKey('addGoal')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('goalName')), 'سفر');
    await tester.enterText(find.byKey(const ValueKey('goalTarget')), '300');
    await tester.tap(find.byKey(const ValueKey('goalAdd')));
    await settle(tester);
    expect(s.goals.length, 1);
    final id = s.goals.first.id;
    await tester.tap(find.byKey(ValueKey('save-$id')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('askField')), '300');
    await tester.tap(find.byKey(const ValueKey('askOk')));
    await settle(tester);
    expect(s.savedOf(id), 300);
    expect(s.mainSavings, 100);
    expect(s.generalBalance, 600); // goals never touch General
    // goal is complete: withdraw / keep prompt appears
    expect(find.byKey(ValueKey('withdraw-$id')), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('keep-$id')));
    await settle(tester);
    expect(s.goals.first.status, 'kept');
    expect(s.savedOf(id), 300);
    await tester.binding.setSurfaceSize(null);
  });
}
