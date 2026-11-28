import 'dart:io';
import 'package:flutter/services.dart';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mizaniyati/models/models.dart';
import 'package:mizaniyati/screens/all_money_screen.dart';
import 'package:mizaniyati/screens/home_screen.dart';
import 'package:mizaniyati/screens/installments_screen.dart';
import 'package:mizaniyati/screens/more_screens.dart';
import 'package:mizaniyati/screens/reports_screen.dart';
import 'package:mizaniyati/screens/transactions_screen.dart';
import 'package:mizaniyati/services/insights.dart';
import 'package:mizaniyati/state/app_state.dart';
import 'package:mizaniyati/theme.dart';
import 'package:mizaniyati/utils.dart';

Future<void> _loadFonts() async {
  for (final name in ['Cairo-400.ttf', 'Cairo-600.ttf', 'Cairo-700.ttf']) {
    final loader = FontLoader('Cairo');
    final bytes = File('assets/fonts/$name').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons');
  final ib = File('/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
      .readAsBytesSync();
  icons.addFont(Future.value(ByteData.view(ib.buffer)));
  await icons.load();
}

void _seed() {
  final s = AppState.I;
  s.userName = 'يوسف';
  setCurrencyLabel('ر.س');
  final now = DateTime.now();
  final thisMonth = DateTime(now.year, now.month, 5, 12);
  s.goals = [
    const Goal(id: 'g1', name: 'عربية', target: 20000, saved: 0),
    const Goal(id: 'g2', name: 'سفر', target: 5000, saved: 0),
  ];
  s.txns = [
    Txn(id: 1, title: 'راتب', amount: 8500, type: 'income', category: 'راتب', date: DateTime(now.year, now.month, 1, 9)),
    Txn(id: 2, title: 'بقالة الدانوب', amount: 240.5, type: 'expense', category: 'بقالة', date: thisMonth),
    Txn(id: 3, title: 'بنزين', amount: 120, type: 'expense', category: 'بنزين', date: thisMonth),
    Txn(id: 4, title: 'تعديل الرصيد', amount: -150, type: 'adjustment', category: 'تعديل الرصيد', date: DateTime(now.year, now.month, 4, 18)),
    Txn(id: 5, title: 'تحويل لهدف: عربية', amount: -2000, type: 'goal', category: 'ادخار', date: DateTime(now.year, now.month, 3, 20), goalId: 'g1'),
    Txn(id: 6, title: 'كافيه', amount: 34, type: 'expense', category: 'مطاعم وكافيهات', date: DateTime(now.year, now.month, 2, 19)),
    Txn(id: 7, title: 'تحويل بين حساباتي (صادر)', amount: 500, type: 'transfer', category: 'بين حساباتي', date: DateTime(now.year, now.month, 2, 10), source: 'sms'),
    Txn(id: 8, title: 'تحويل لهدف: سفر', amount: -500, type: 'goal', category: 'ادخار', date: DateTime(now.year, now.month, 6, 21), goalId: 'g2'),
  ];
}

Widget _wrap(Widget child, {bool dark = false}) {
  AppColors.dark = dark;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: buildTheme(),
    home: child,
  );
}

Future<void> _shot(WidgetTester tester, Widget child, String name,
    {bool dark = false}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(child, dark: dark));
  await tester.pump(const Duration(milliseconds: 400));
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
    _seed();
  });

  testWidgets('preview screens', (tester) async {
    await _shot(tester, Scaffold(body: HomeScreen(onNavigate: (_) {})), 'home');
    AppState.I.hideBalance = true;
    await _shot(tester, Scaffold(body: HomeScreen(onNavigate: (_) {})), 'home_hidden');
    AppState.I.hideBalance = false;
    await _shot(tester, const AllMoneyScreen(), 'all_money');
    await _shot(tester, const GoalsScreen(), 'goals');
    await _shot(tester, Scaffold(appBar: AppBar(title: const Text('المصاريف')), body: const TransactionsScreen()), 'transactions');
    await _shot(tester, const MoreScreen(), 'more');
    await _shot(tester, Scaffold(appBar: AppBar(title: const Text('التقارير')), body: const ReportsScreen()), 'reports');
    await _shot(tester, Scaffold(body: HomeScreen(onNavigate: (_) {})), 'home_dark', dark: true);
  });
}
