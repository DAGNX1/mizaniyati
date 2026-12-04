export 'savings_screen.dart' show GoalsScreen;
import 'package:flutter/material.dart';

import '../services/insights.dart';
import '../services/notification_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';

void toast(BuildContext c, String m) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

Widget settingsTile(BuildContext context,
    {required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap}) {
  return ListTile(
    onTap: onTap,
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: AppColors.primary, size: 20),
    ),
    title: Text(title,
        style: TextStyle(
            fontWeight: FontWeight.w700, color: AppColors.textDark)),
    subtitle: subtitle == null
        ? null
        : Text(subtitle,
            style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
    trailing: trailing ??
        Icon(Icons.chevron_left_rounded, color: AppColors.textMuted),
  );
}

// ---------------------------------------------------------------- budgets

// ----------------------------------------------------------------- weekly

class WeeklyCard extends StatelessWidget {
  const WeeklyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final w = weeklySummary(AppState.I.txns, DateTime.now());
    final intlWeek = AppState.I.intlTotal(
        DateTime.now().subtract(const Duration(days: 7)),
        DateTime.now().add(const Duration(seconds: 1)));
    final change = w.previous <= 0
        ? null
        : ((w.spent - w.previous) / w.previous * 100).round();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ملخص آخر 7 أيام',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: AppColors.textDark)),
            const SizedBox(height: 8),
            Text('صرفت ${money(w.spent)} ${curLabel()} في ${w.count} عملية',
                style: TextStyle(fontSize: 15, color: AppColors.textDark)),
            if (w.topCategory != null) ...[
              const SizedBox(height: 4),
              Text('أكتر تصنيف: ${w.topCategory} (${money(w.topAmount)} ${curLabel()})',
                  style: TextStyle(color: AppColors.textMuted)),
            ],
            if (intlWeek > 0) ...[
              const SizedBox(height: 4),
              Text('حوالات دولية: ${money(intlWeek)} ${curLabel()} (مش محسوبة في المصاريف)',
                  style: TextStyle(color: AppColors.textMuted)),
            ],
            if (change != null) ...[
              const SizedBox(height: 4),
              Text(
                  change > 0
                      ? 'أعلى بـ $change% من الأسبوع اللي قبله'
                      : change < 0
                          ? 'أقل بـ ${-change}% من الأسبوع اللي قبله'
                          : 'زي الأسبوع اللي قبله',
                  style: TextStyle(
                      color:
                          change > 0 ? AppColors.expense : AppColors.income,
                      fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- insights

IconData insightIcon(String k) {
  switch (k) {
    case 'celebrate':
      return Icons.celebration_rounded;
    case 'alarm':
      return Icons.alarm_rounded;
    case 'trend_up':
      return Icons.trending_up_rounded;
    case 'trend_down':
      return Icons.trending_down_rounded;
    case 'restaurant':
      return Icons.restaurant_rounded;
    case 'flag':
      return Icons.flag_rounded;
    case 'repeat':
      return Icons.repeat_rounded;
    default:
      return Icons.lightbulb_rounded;
  }
}

class InsightsSection extends StatelessWidget {
  const InsightsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final list = AppState.I.insights;
    if (list.isEmpty) return const SizedBox.shrink();
    Color toneColor(String t) => t == 'warn'
        ? const Color(0xFFEA580C)
        : t == 'good'
            ? AppColors.primary
            : const Color(0xFF2563EB);
    return Column(
      children: [
        for (final i in list.take(6))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: toneColor(i.tone)
                    .withValues(alpha: AppColors.dark ? 0.18 : 0.10),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(insightIcon(i.icon), size: 20, color: toneColor(i.tone)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(i.text,
                        style: TextStyle(
                            fontSize: 13.5,
                            height: 1.5,
                            color: AppColors.textDark)),
                  ),
                  if (i.installmentId != null && i.monthKey != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: TextButton(
                        onPressed: () {
                          final inst = AppState.I.installments
                              .where((e) => e.id == i.installmentId);
                          if (inst.isEmpty) return;
                          AppState.I.markPayment(i.installmentId!, i.monthKey!,
                              inst.first.monthlyAmount);
                        },
                        style: TextButton.styleFrom(
                            foregroundColor: toneColor(i.tone),
                            visualDensity: VisualDensity.compact,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 10)),
                        child: const Text('تم السداد',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}


String hm(int h, int m) {
  final hh = h % 12 == 0 ? 12 : h % 12;
  final mm = m.toString().padLeft(2, '0');
  return '$hh:$mm ${h < 12 ? 'الصبح' : (h < 17 ? 'الضهر' : 'المغرب')}';
}

/// Settings for the installment reminders: days before, time, due-day
/// reminder and a test button. Changes reschedule the phone notifications.
class ReminderSettingsScreen extends StatefulWidget {
  const ReminderSettingsScreen({super.key});

  @override
  State<ReminderSettingsScreen> createState() => _ReminderSettingsScreenState();
}

class _ReminderSettingsScreenState extends State<ReminderSettingsScreen>
    with WidgetsBindingObserver {
  bool? _allowed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final ok = await NotificationService.I.enabled();
    if (mounted) setState(() => _allowed = ok);
  }

  ReminderSettings get _r => AppState.I.reminder;

  Future<void> _save(
      {bool? on, int? days, int? hour, int? minute, bool? dueDay}) {
    return AppState.I.setReminder(ReminderSettings(
      on: on ?? _r.on,
      daysBefore: days ?? _r.daysBefore,
      hour: hour ?? _r.hour,
      minute: minute ?? _r.minute,
      dueDay: dueDay ?? _r.dueDay,
    ));
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: _r.hour, minute: _r.minute));
    if (t != null) await _save(hour: t.hour, minute: t.minute);
  }

  Future<void> _allow() async {
    final ok = await NotificationService.I.requestPermission();
    if (!ok) await NotificationService.I.openSystemSettings();
    await _check();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final r = _r;
        return Scaffold(
          appBar: AppBar(title: const Text('تنبيهات الأقساط')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: SwitchListTile(
                  value: r.on,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) async {
                    await _save(on: v);
                    if (v && _allowed != true) await _allow();
                  },
                  title: Text('فعّل التنبيهات',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark)),
                  subtitle:
                      const Text('بتوصلك على الموبايل حتى لو التطبيق مقفول'),
                ),
              ),
              if (r.on && _allowed == false) ...[
                const SizedBox(height: 10),
                Card(
                  color: AppColors.expense.withValues(alpha: 0.10),
                  child: ListTile(
                    leading: Icon(Icons.notifications_off_rounded,
                        color: AppColors.expense),
                    title: const Text('الإشعارات مقفولة للتطبيق',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('اسمح بيها علشان توصلك التنبيهات'),
                    trailing: TextButton(
                        onPressed: _allow, child: const Text('السماح')),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Opacity(
                opacity: r.on ? 1 : 0.45,
                child: IgnorePointer(
                  ignoring: !r.on,
                  child: Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.event_available_rounded,
                              color: AppColors.primary),
                          title: Text('قبل الموعد بكام يوم',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textDark)),
                          subtitle: Text(r.daysBefore == 0
                              ? 'يوم الاستحقاق بس'
                              : daysWord(r.daysBefore)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                  onPressed: r.daysBefore <= 0
                                      ? null
                                      : () => _save(days: r.daysBefore - 1),
                                  icon: const Icon(
                                      Icons.remove_circle_outline_rounded)),
                              SizedBox(
                                  width: 26,
                                  child: Text('${r.daysBefore}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16))),
                              IconButton(
                                  onPressed: r.daysBefore >= 30
                                      ? null
                                      : () => _save(days: r.daysBefore + 1),
                                  icon: const Icon(
                                      Icons.add_circle_outline_rounded)),
                            ],
                          ),
                        ),
                        ListTile(
                          leading: const Icon(Icons.schedule_rounded,
                              color: AppColors.primary),
                          title: Text('وقت التنبيه',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textDark)),
                          subtitle: Text(hm(r.hour, r.minute)),
                          trailing: const Icon(Icons.chevron_left_rounded),
                          onTap: _pickTime,
                        ),
                        SwitchListTile(
                          value: r.dueDay,
                          activeThumbColor: AppColors.primary,
                          onChanged: (v) => _save(dueDay: v),
                          secondary: const Icon(Icons.today_rounded,
                              color: AppColors.primary),
                          title: Text('نبّهني يوم الاستحقاق كمان',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textDark)),
                          subtitle: const Text(
                              'ولو القسط اتأخر بيفكّرك 3 أيام ورا بعض'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  if (_allowed != true) await _allow();
                  await NotificationService.I.showTest();
                },
                icon: const Icon(Icons.notifications_active_outlined),
                label: const Text('جرّب تنبيه دلوقتي'),
              ),
              const SizedBox(height: 10),
              Text(
                'التنبيه بيتحسب من موعد القسط القادم، وبيتحدّث لوحده لما رسالة البنك تأكد الدفع. تقدر تدوس «تم السداد» من التنبيه نفسه.',
                style: TextStyle(
                    fontSize: 12, height: 1.6, color: AppColors.textMuted),
              ),
            ],
          ),
        );
      },
    );
  }
}
