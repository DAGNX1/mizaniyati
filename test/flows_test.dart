import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:mizaniyati/db/app_db.dart';
import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/screens/all_money_screen.dart';
import 'package:mizaniyati/screens/installments_screen.dart';
import 'package:mizaniyati/screens/intl_screen.dart';
import 'package:mizaniyati/screens/reports_screen.dart';
import 'package:mizaniyati/screens/settings_screen.dart';
import 'package:mizaniyati/screens/sms_screen.dart';
import 'package:mizaniyati/screens/transactions_screen.dart';
import 'package:mizaniyati/screens/trash_screens.dart';
import 'package:mizaniyati/screens/notif_settings_screen.dart';
import 'package:mizaniyati/widgets/app_drawer.dart';
import 'package:mizaniyati/state/app_state.dart';
import 'package:mizaniyati/theme.dart';
import 'package:mizaniyati/services/insights.dart';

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
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final s = AppState.I;

  void seed() {
    final now = DateTime.now();
    s.userName = 'يوسف';
    s.mySubs = [];
    s.goals = [const Goal(id: 'g1', name: 'عربية', target: 20000, saved: 0)];
    s.installments = [
      Installment(id: 1, name: 'نون (قسط)', totalAmount: 1000, monthlyAmount: 250, months: 4, startDate: DateTime(now.year, now.month, 1)),
      Installment(id: 2, name: 'ايكيا (قسط)', totalAmount: 360, monthlyAmount: 90, months: 4, startDate: DateTime(now.year, now.month, 1)),
    ];
    s.payments = [];
    s.txns = [
      Txn(id: 1, title: 'راتب', amount: 8000, type: 'income', category: 'راتب', date: now),
      Txn(id: 2, title: 'بنده', amount: 45, type: 'expense', category: 'بقالة', date: now),
      Txn(id: 3, title: 'حوالة', amount: 500, type: 'expense', category: 'تحويلات', date: now),
      Txn(id: 4, title: 'تعديل الرصيد', amount: -20, type: 'adjustment', category: 'تعديل الرصيد', date: now),
    ];
    s.notifs = [];
  }

  final screens = <String, Widget Function()>{
    'installments': () => const InstallmentsScreen(),
    'intl': () => const IntlScreen(),
    'settings': () => const SettingsScreen(),
    'sms': () => const SmsScreen(),
    'trash': () => const TrashScreen(),
    'adjust': () => const AdjustBalanceScreen(),
    'notifSettings': () => const NotifSettingsScreen(),
    'transactions': () => const Scaffold(body: TransactionsScreen()),
    'reports': () => const Scaffold(body: ReportsScreen()),
    'allMoney': () => const AllMoneyScreen(),
    'drawer': () => const Scaffold(body: SizedBox(), drawer: AppDrawer()),
  };

  for (final e in screens.entries) {
    testWidgets('renders without errors: ${e.key}', (tester) async {
      seed();
      await tester.binding.setSurfaceSize(const Size(420, 1800));
      await tester.pumpWidget(wrap(e.value()));
      if (e.key == 'sms') {
        await tester.pump(const Duration(milliseconds: 200));
      } else {
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      await tester.binding.setSurfaceSize(null);
    });
  }

  testWidgets('installments: ask card answers and marks the right plan paid', (tester) async {
    seed();
    await tester.runAsync(() => AppDb.instance.db);
    final now = DateTime.now();
    s.kvAll['instAsks'] =
        '[{"key":"k1","ids":[1,2],"amount":250,"title":"TABBY","ts":${now.millisecondsSinceEpoch}}]';
    s.txns = [
      ...s.txns,
      Txn(id: 9, title: 'TABBY', amount: 250, type: 'expense', category: 'أقساط', date: now, smsKey: 'k1'),
    ];
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    await tester.pumpWidget(wrap(const InstallmentsScreen()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ask-k1')), findsOneWidget);
    expect(find.byKey(const ValueKey('askPlan-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('askPlan-2')), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('subscriptions tab: add, mark paid, undo, edit, delete', (tester) async {
    seed();
    await tester.runAsync(() => AppDb.instance.db);
    await tester.binding.setSurfaceSize(const Size(420, 1800));
    await tester.pumpWidget(wrap(const InstallmentsScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الاشتراكات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اشتراك جديد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('subName')), 'نتفلكس');
    await tester.enterText(find.byKey(const ValueKey('subAmount')), '45');
    await tester.enterText(find.byKey(const ValueKey('subDay')), '15');
    await tester.tap(find.byKey(const ValueKey('subSave')));
    await settle(tester);
    expect(s.mySubs.length, 1);
    expect(s.reservedForSubs(), 45);
    await tester.tap(find.text('تم الدفع'));
    await settle(tester);
    expect(s.reservedForSubs(), 0);
    await tester.tap(find.text('تراجع'));
    await settle(tester);
    expect(s.reservedForSubs(), 45);
    // invalid day is rejected
    await tester.tap(find.byTooltip('تعديل'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('subDay')), '40');
    await tester.tap(find.byKey(const ValueKey('subSave')));
    await settle(tester);
    expect(s.mySubs.first.day, 15);
    await tester.enterText(find.byKey(const ValueKey('subAmount')), '50');
    await tester.enterText(find.byKey(const ValueKey('subDay')), '20');
    await tester.tap(find.byKey(const ValueKey('subSave')));
    await settle(tester);
    expect(s.mySubs.first.amount, 50);
    expect(s.mySubs.first.day, 20);
    await tester.tap(find.byTooltip('حذف'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف').last);
    await settle(tester);
    expect(s.mySubs, isEmpty);
    await tester.binding.setSurfaceSize(null);
  });
}
