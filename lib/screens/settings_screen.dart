import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../services/notification_service.dart' show daysWord;
import '../services/sms_parser.dart' show currencyLabel;
import '../state/app_state.dart';
import '../theme.dart';
import 'more_screens.dart';
import 'sms_screen.dart';
import 'trash_screens.dart';

const _native = MethodChannel('mizaniyati/native');

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext c, Widget w) =>
      Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        return Scaffold(
          appBar: AppBar(title: const Text('الإعدادات')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: Column(
                  children: [
                    settingsTile(context,
                        icon: Icons.tune_rounded,
                        title: 'تعديل الرصيد',
                        subtitle: 'صحّح الرصيد (بيظهر كعملية في القايمة)',
                        onTap: () =>
                            _open(context, const AdjustBalanceScreen())),
                    settingsTile(context,
                        icon: Icons.notifications_active_rounded,
                        title: 'تنبيهات الأقساط',
                        subtitle: s.reminder.on
                            ? 'قبل الموعد بـ ${daysWord(s.reminder.daysBefore)} الساعة ${hm(s.reminder.hour, s.reminder.minute)}'
                            : 'مقفولة',
                        onTap: () =>
                            _open(context, const ReminderSettingsScreen())),
                    settingsTile(context,
                        icon: Icons.restore_from_trash_rounded,
                        title: 'المحذوفات',
                        subtitle: s.trash.isEmpty
                            ? 'مفيش حاجة محذوفة'
                            : '${s.trash.length} عملية تقدر ترجعها',
                        onTap: () => _open(context, const TrashScreen())),
                    settingsTile(context,
                        icon: Icons.sms_rounded,
                        title: 'رسائل البنك',
                        subtitle: s.pending.isEmpty && s.payAsk.isEmpty
                            ? 'مراجعة العمليات المستوردة من الرسائل'
                            : '${s.pending.length + s.payAsk.length} عملية محتاجة ردك',
                        onTap: () => openSmsScreen(context)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Column(
                  children: [
                    settingsTile(context,
                        icon: Icons.dark_mode_rounded,
                        title: 'المظهر',
                        subtitle: switch (s.themeMode) {
                          'dark' => 'داكن',
                          'light' => 'فاتح',
                          _ => 'زي الموبايل',
                        },
                        onTap: () => _pickTheme(context)),
                    settingsTile(context,
                        icon: Icons.person_rounded,
                        title: 'الاسم',
                        subtitle: s.userName,
                        onTap: () => _editName(context)),
                    settingsTile(context,
                        icon: Icons.payments_rounded,
                        title: 'العملة',
                        subtitle:
                            '${currencyLabel(s.currency)}: التطبيق بيقرا الرسايل بالعملة دي بس',
                        onTap: () => _pickCurrency(context)),
                    SwitchListTile(
                      value: s.lockOn,
                      activeThumbColor: AppColors.primary,
                      onChanged: (v) => _toggleLock(context, v),
                      secondary: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.fingerprint_rounded,
                            color: AppColors.primary, size: 20),
                      ),
                      title: Text('قفل التطبيق بالبصمة',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Column(
                  children: [
                    settingsTile(context,
                        icon: Icons.upload_file_rounded,
                        title: 'نسخة احتياطية',
                        subtitle: s.lastAutoBackup.isEmpty
                            ? 'ملف واحد في Download بيتحدّث كل يوم وبيستبدل القديم'
                            : 'نسخة تلقائية يومية. آخر واحدة: ${s.lastAutoBackup} (Download/mizaniyati-backup.json)',
                        onTap: () => _backup(context)),
                    settingsTile(context,
                        icon: Icons.download_rounded,
                        title: 'استرجاع من نسخة احتياطية',
                        subtitle: 'اختار ملف النسخة (بيستبدل البيانات الحالية)',
                        onTap: () => _restore(context)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: settingsTile(context,
                    icon: Icons.info_outline_rounded,
                    title: 'عن التطبيق',
                    subtitle: 'ميزانيتي ${AppState.appVersion}',
                    onTap: () => showAboutDialog(
                          context: context,
                          applicationName: 'ميزانيتي',
                          applicationVersion: AppState.appVersion,
                          children: const [Text('تطوير: يوسف محمد')],
                        )),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editName(BuildContext context) async {
    final c = TextEditingController(text: AppState.I.userName);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسمك'),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true && c.text.trim().isNotEmpty) {
      await AppState.I.setUserName(c.text);
    }
  }

  Future<void> _pickTheme(BuildContext context) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (k, l, i) in const [
              ('light', 'فاتح', Icons.light_mode_rounded),
              ('dark', 'داكن', Icons.dark_mode_rounded),
              ('system', 'زي الموبايل', Icons.phone_android_rounded),
            ])
              ListTile(
                leading: Icon(i),
                title: Text(l),
                trailing: AppState.I.themeMode == k
                    ? const Icon(Icons.check_rounded, color: AppColors.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, k),
              ),
          ],
        ),
      ),
    );
    if (v != null) await AppState.I.setThemeMode(v);
  }

  Future<void> _pickCurrency(BuildContext context) async {
    final v = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in const {
              'SAR': 'ريال سعودي',
              'EGP': 'جنيه مصري',
              'USD': 'دولار',
              'AED': 'درهم إماراتي',
              'KWD': 'دينار كويتي',
              'QAR': 'ريال قطري',
            }.entries)
              ListTile(
                title: Text('${e.value} (${currencyLabel(e.key)})'),
                trailing: AppState.I.currency == e.key
                    ? const Icon(Icons.check_rounded, color: AppColors.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, e.key),
              ),
          ],
        ),
      ),
    );
    if (v != null) await AppState.I.setCurrency(v);
  }

  Future<void> _toggleLock(BuildContext context, bool on) async {
    if (!on) {
      await AppState.I.setLock(false);
      return;
    }
    try {
      final auth = LocalAuthentication();
      final supported = await auth.isDeviceSupported();
      if (!context.mounted) return;
      if (!supported) {
        toast(context, 'فعّل قفل الشاشة أو البصمة في إعدادات الموبايل الأول');
        return;
      }
      final ok = await auth.authenticate(
          localizedReason: 'أكد هويتك علشان نفعّل القفل');
      if (ok) await AppState.I.setLock(true);
    } catch (_) {
      if (context.mounted) toast(context, 'ماقدرتش أفعّل القفل');
    }
  }

  Future<void> _backup(BuildContext context) async {
    try {
      final json = await AppState.I.exportBackup();
      const name = 'mizaniyati-backup.json';
      final res = await _native.invokeMethod<String>('saveBackup',
          {'name': name, 'content': json, 'overwrite': true});
      if (context.mounted) {
        toast(context, 'اتحفظت النسخة: ${res ?? name} (في Download)');
      }
    } catch (_) {
      if (context.mounted) toast(context, 'ماقدرتش أحفظ النسخة');
    }
  }

  Future<void> _restore(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('استرجاع نسخة احتياطية'),
        content: const Text(
            'هيتم استبدال كل البيانات الحالية بالنسخة اللي تختارها. تكمل؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('كمل')),
        ],
      ),
    );
    if (sure != true) return;
    try {
      final content = await _native.invokeMethod<String>('pickBackup');
      if (content == null || content.isEmpty) return;
      final err = await AppState.I.importBackup(content);
      if (context.mounted) {
        toast(context, err ?? 'تم الاسترجاع بنجاح');
      }
    } catch (_) {
      if (context.mounted) toast(context, 'ماقدرتش أقرا الملف');
    }
  }
}

