import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/insights.dart';
import '../services/notification_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';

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

class BudgetsScreen extends StatelessWidget {
  const BudgetsScreen({super.key});

  Future<void> _edit(BuildContext context, String cat) async {
    final c = TextEditingController(
        text: AppState.I.budgets[cat] == null
            ? ''
            : AppState.I.budgets[cat]!.toStringAsFixed(0));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ميزانية $cat'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
              hintText: 'الحد الشهري بالعملة (سيبه فاضي للإلغاء)'),
        ),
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
    if (ok == true) {
      final v = double.tryParse(c.text.trim().replaceAll(',', ''));
      await AppState.I.setBudget(cat, v);
    }
  }

  Future<void> _addLimit(BuildContext context) async {
    final free = [
      for (final c in kExpenseCategories)
        if (AppState.I.budgets[c] == null) c
    ];
    final cat = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('اختار التصنيف',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.textDark)),
            ),
            for (final c in free)
              ListTile(
                leading: Icon(categoryIcon(c), color: categoryColor(c)),
                title: Text(c),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (cat != null && context.mounted) await _edit(context, cat);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الميزانيات'),
        actions: [
          IconButton(
              tooltip: 'حد جديد',
              onPressed: () => _addLimit(context),
              icon: const Icon(Icons.add_rounded)),
        ],
      ),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final now = DateTime.now();
          final totals = AppState.I.categoryTotals(now.year, now.month);
          final cats = [
            for (final c in kExpenseCategories)
              if (AppState.I.budgets[c] != null) c
          ];
          if (cats.isEmpty) {
            return const EmptyState(
              icon: Icons.pie_chart_rounded,
              title: 'مفيش حدود لسه',
              subtitle: 'دوس + وحدد حد شهري لأي تصنيف (مثلا مطاعم وكافيهات)',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              for (final cat in cats)
                Builder(builder: (_) {
                  final spent = totals[cat] ?? 0;
                  final limit = AppState.I.budgets[cat]!;
                  final r = spent / limit;
                  final color = r >= 1
                      ? AppColors.expense
                      : r >= 0.8
                          ? const Color(0xFFEA580C)
                          : AppColors.primary;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => _edit(context, cat),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Icon(categoryIcon(cat),
                                    color: categoryColor(cat), size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: Text(cat,
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textDark))),
                                Text('${money(spent)} / ${money(limit)}',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textMuted)),
                              ]),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: r.clamp(0, 1).toDouble(),
                                  minHeight: 8,
                                  color: color,
                                  backgroundColor: AppColors.track,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('اضغط على أي حد علشان تعدله أو تشيله.',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------------ goals

class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final n = TextEditingController();
    final t = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('هدف جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: n,
                decoration:
                    const InputDecoration(hintText: 'اسم الهدف (مثلا: عربية)')),
            const SizedBox(height: 10),
            TextField(
                controller: t,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(hintText: 'المبلغ المطلوب بالعملة')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إضافة')),
        ],
      ),
    );
    final target = double.tryParse(t.text.trim().replaceAll(',', ''));
    if (ok == true &&
        n.text.trim().isNotEmpty &&
        target != null &&
        target > 0) {
      await AppState.I.addGoal(n.text.trim(), target);
    }
  }

  Future<void> _contribute(BuildContext context, Goal g) async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('أضف لـ ${g.name}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                'المتاح في الرصيد: ${money(AppState.I.availableBalance)} ${curLabel()}',
                style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
            const SizedBox(height: 10),
            TextField(
                controller: c,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                    signed: true, decimal: true),
                decoration: const InputDecoration(
                    hintText: 'المبلغ (اكتب - قبله للسحب)')),
          ],
        ),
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
    final v = double.tryParse(c.text.trim().replaceAll(',', ''));
    if (ok == true && v != null && v != 0) {
      final done = await AppState.I.contributeGoal(g.id, v);
      if (!done && context.mounted) {
        toast(context, v > 0
            ? 'المبلغ أكبر من المتاح في الرصيد'
            : 'مفيش المبلغ ده جوه الهدف');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الأهداف'),
        actions: [
          IconButton(
              onPressed: () => _add(context),
              icon: const Icon(Icons.add_rounded)),
        ],
      ),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final goals = AppState.I.goals;
          if (goals.isEmpty) {
            return const EmptyState(
              icon: Icons.flag_rounded,
              title: 'مفيش أهداف لسه',
              subtitle: 'دوس + وحط هدفك، والتطبيق هيشجعك كل ما تقرب منه',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                  'المتاح في الرصيد: ${money(AppState.I.availableBalance)} ${curLabel()}. اللي تحوّله للهدف بينقص من المتاح وبيفضل ضمن كل فلوسك.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              const SizedBox(height: 10),
              for (final g in goals)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text(g.name,
                                    style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textDark))),
                            IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => AppState.I.removeGoal(g.id),
                                icon: Icon(Icons.delete_outline_rounded,
                                    size: 20, color: AppColors.textMuted)),
                          ]),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: g.target <= 0
                                  ? 0
                                  : (AppState.I.savedOf(g.id) / g.target)
                                      .clamp(0.0, 1.0),
                              minHeight: 8,
                              color: AppColors.primary,
                              backgroundColor: AppColors.track,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                              '${money(AppState.I.savedOf(g.id))} من ${money(g.target)} ${curLabel()} (${(g.target <= 0 ? 0 : (AppState.I.savedOf(g.id) / g.target * 100).clamp(0, 100)).round()}%)',
                              style: TextStyle(
                                  fontSize: 13, color: AppColors.textMuted)),
                          const SizedBox(height: 10),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: FilledButton.icon(
                              onPressed: () => _contribute(context, g),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('ادّخر'),
                              style: FilledButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 8)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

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
