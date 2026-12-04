import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:local_auth/local_auth.dart';

import 'screens/add_txn_sheet.dart';
import 'screens/home_screen.dart';
import 'screens/installments_screen.dart';
import 'screens/intl_screen.dart';
import 'screens/more_screens.dart';
import 'screens/notifications_screen.dart';
import 'screens/notif_settings_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sms_screen.dart';
import 'screens/reports_screen.dart';
import 'screens/transactions_screen.dart';
import 'services/notification_service.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'utils.dart';
import 'widgets/app_drawer.dart';

/// Runs in a headless engine when a message arrives and the app is closed:
/// imports the new message, posts its notification, then tells the system
/// it is done.
@pragma('vm:entry-point')
Future<void> smsBackground() async {
  WidgetsFlutterBinding.ensureInitialized();
  const bg = MethodChannel('mizaniyati/bg');
  try {
    await AppState.I.init();
    await NotificationService.I.init();
    await AppState.I.scanRecent();
  } catch (_) {}
  try {
    await bg.invokeMethod('done');
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppState.I.init();
  await NotificationService.I.init();
  NotificationService.I.onOpen = (id, paid) async {
    final s = AppState.I;
    final i = s.installments.where((e) => e.id == id);
    if (paid && i.isNotEmpty) {
      final nd = s.nextDueOf(i.first);
      if (nd != null) {
        await s.markPayment(id, nd.monthKey, i.first.monthlyAmount);
      }
    }
    s.tabRequest.value = 2;
  };
  NotificationService.I.onRoute =
      (r) => AppState.I.routeRequest.value = r;
  const MethodChannel('mizaniyati/bg').setMethodCallHandler((call) async {
    if (call.method == 'smsArrived') await AppState.I.scanSms();
    return null;
  });
  runApp(const MizaniyatiApp());
  AppState.I.ensureReceivePermission();
  await AppState.I.askNotificationPermissionOnce();
  await AppState.I.syncReminders();
  await AppState.I.runDailyChecks();
  await NotificationService.I.handleLaunch();
}

class MizaniyatiApp extends StatefulWidget {
  const MizaniyatiApp({super.key});

  @override
  State<MizaniyatiApp> createState() => _MizaniyatiAppState();
}

class _MizaniyatiAppState extends State<MizaniyatiApp>
    with WidgetsBindingObserver {
  bool _unlocked = false;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _unlocked = !AppState.I.lockOn;
    AppState.I.scanSms(auto: true);
    AppState.I.maybeAutoBackup();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final p = _pausedAt;
      if (AppState.I.lockOn &&
          p != null &&
          DateTime.now().difference(p).inSeconds > 45) {
        setState(() => _unlocked = false);
      }
      AppState.I.scanSms(auto: true);
      AppState.I.maybeAutoBackup();
      AppState.I.syncReminders();
      AppState.I.runDailyChecks();
    }
  }

  bool _isDark() {
    switch (AppState.I.themeMode) {
      case 'dark':
        return true;
      case 'light':
        return false;
      default:
        return WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        AppColors.dark = _isDark();
        SystemChrome.setSystemUIOverlayStyle(
          SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: AppColors.dark
                ? Brightness.light
                : Brightness.dark,
            systemNavigationBarColor: AppColors.card,
            systemNavigationBarIconBrightness: AppColors.dark
                ? Brightness.light
                : Brightness.dark,
          ),
        );
        final Widget home;
        if (AppState.I.userName.isEmpty) {
          home = const NameScreen();
        } else if (!_unlocked) {
          home = LockScreen(onUnlocked: () => setState(() => _unlocked = true));
        } else {
          home = const MainShell();
        }
        return MaterialApp(
          key: ValueKey(AppColors.dark),
          title: 'ميزانيتي',
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: buildTheme(),
          home: home,
        );
      },
    );
  }
}

class NameScreen extends StatefulWidget {
  const NameScreen({super.key});

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _c = TextEditingController();
  String _cur = AppState.I.currency;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    final n = _c.text.trim();
    if (n.isEmpty) return;
    await AppState.I.setCurrency(_cur);
    await AppState.I.setUserName(n);
    AppState.I.scanSms();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 84,
                    height: 84,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppColors.primary, AppColors.primaryLight],
                      ),
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet_rounded,
                      color: Colors.white,
                      size: 42,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'أهلا بيك في ميزانيتي',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'اسمك إيه؟',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _c,
                    textAlign: TextAlign.center,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _go(),
                    decoration: const InputDecoration(hintText: 'اكتب اسمك'),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'العملة اللي بتتعامل بيها (التطبيق هيقرا رسايلها بس)',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in const {
                        'SAR': 'ريال سعودي',
                        'EGP': 'جنيه مصري',
                        'USD': 'دولار',
                        'AED': 'درهم',
                        'KWD': 'دينار كويتي',
                        'QAR': 'ريال قطري',
                      }.entries)
                        ChoiceChip(
                          label: Text(e.value),
                          selected: _cur == e.key,
                          onSelected: (_) => setState(() => _cur = e.key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _go, child: const Text('يلا نبدأ')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _auth = LocalAuthentication();
  bool _busy = false;
  String _msg = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _msg = '';
    });
    try {
      if (!await _auth.isDeviceSupported()) {
        // No screen lock on the phone: do not lock the user out.
        await AppState.I.setLock(false);
        widget.onUnlocked();
        return;
      }
      final ok = await _auth.authenticate(
        localizedReason: 'افتح ميزانيتي ببصمتك أو قفل الشاشة',
      );
      if (ok) {
        widget.onUnlocked();
        return;
      }
      _msg = 'لازم تأكد هويتك علشان تفتح التطبيق';
    } catch (_) {
      _msg = 'ماقدرتش أتحقق. جرب تاني';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.lock_rounded,
                size: 64,
                color: AppColors.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'ميزانيتي مقفولة',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              if (_msg.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(_msg, style: TextStyle(color: AppColors.textMuted)),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _busy ? null : _unlock,
                icon: const Icon(Icons.fingerprint_rounded),
                label: const Text('افتح'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    AppState.I.tabRequest.addListener(_onTabRequest);
    AppState.I.routeRequest.addListener(_onRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onTabRequest();
      _onRoute();
    });
  }

  @override
  void dispose() {
    AppState.I.tabRequest.removeListener(_onTabRequest);
    AppState.I.routeRequest.removeListener(_onRoute);
    super.dispose();
  }

  /// 2 = the installments screen (from a notification).
  void _onTabRequest() {
    final t = AppState.I.tabRequest.value;
    if (t == null || !mounted) return;
    AppState.I.tabRequest.value = null;
    if (t == 2) {
      Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const InstallmentsScreen()));
    }
  }

  void _push(Widget w) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));

  /// A tapped notification (or a row in the notification list): open the
  /// page it is about.
  void _onRoute() {
    final r = AppState.I.routeRequest.value;
    if (r == null || !mounted) return;
    AppState.I.routeRequest.value = null;
    Navigator.of(context).popUntil((x) => x.isFirst);
    if (r == 'home') {
      _go(0);
    } else if (r == 'expenses' || r == 'txns' || r.startsWith('txns:')) {
      _go(1);
    } else if (r == 'reports') {
      _go(2);
    } else if (r.startsWith('txn:')) {
      _go(1);
      final id = int.tryParse(r.substring(4));
      final t = AppState.I.txns.where((e) => e.id == id);
      if (t.isNotEmpty && !t.first.isAdjustment && !t.first.isGoalMove) {
        openTxnSheet(context, existing: t.first);
      }
    } else if (r == 'installments' || r == 'instAsk' || r.startsWith('inst:')) {
      _push(const InstallmentsScreen());
    } else if (r == 'goals' || r == 'savings') {
      _push(const GoalsScreen());
    } else if (r == 'intl') {
      _push(const IntlScreen());
    } else if (r == 'pending') {
      _push(const SmsScreen());
    } else if (r == 'notifSettings') {
      _push(const NotifSettingsScreen());
    } else if (r == 'notifications') {
      _push(const NotificationsScreen());
    } else if (r == 'settings') {
      _push(const SettingsScreen());
    }
  }

  static const _titles = ['ميزانيتي', 'المصاريف', 'التقارير'];

  void _go(int tab) => setState(() => _tab = tab);

  @override
  Widget build(BuildContext context) {
    final screens = [
      HomeScreen(onNavigate: _go),
      const TransactionsScreen(),
      const ReportsScreen(),
    ];
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text(
          _tab == 0
              ? greetingFor(DateTime.now(), AppState.I.userName)
              : _titles[_tab],
        ),
        actions: [
          ListenableBuilder(
            listenable: AppState.I,
            builder: (context, _) => Badge(
              isLabelVisible: AppState.I.unreadCount > 0,
              label: Text('${AppState.I.unreadCount}'),
              alignment: AlignmentDirectional.topStart,
              child: IconButton(
                tooltip: 'الإشعارات',
                onPressed: () => _push(const NotificationsScreen()),
                icon: const Icon(Icons.notifications_none_rounded),
              ),
            ),
          ),
          if (_tab == 1)
            IconButton(
              onPressed: () => openTxnSheet(context),
              icon: const Icon(Icons.add_rounded),
            ),
        ],
      ),
      body: IndexedStack(index: _tab, children: screens),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: () => openTxnSheet(context),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('عملية', style: TextStyle(fontFamily: 'Cairo')),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'المصاريف',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_rounded),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'التقارير',
          ),
        ],
      ),
    );
  }
}
