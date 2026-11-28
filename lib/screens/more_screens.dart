import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../models/models.dart';
import '../services/insights.dart';
import '../services/sms_parser.dart' show currencyLabel;
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import 'all_money_screen.dart';
import 'developer_screen.dart';
import 'trash_screens.dart';

const _native = MethodChannel('mizaniyati/native');

void _toast(BuildContext c, String m) {
  if (!c.mounted) return;
  ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));
}

Widget _tile(BuildContext context,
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

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  void _open(BuildContext c, Widget w) =>
      Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        return Scaffold(
          appBar: AppBar(title: const Text('المزيد')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: Column(
                  children: [
                    _tile(context,
                        icon: Icons.account_balance_wallet_rounded,
                        title: 'كل فلوسي',
                        subtitle: 'المتاح + أهداف الادخار في مكان واحد',
                        onTap: () =>
                            _open(context, const AllMoneyScreen())),
                    _tile(context,
                        icon: Icons.pie_chart_rounded,
                        title: 'الميزانيات الشهرية',
                        subtitle: 'حد لكل تصنيف وتنبيه قبل ما تعدّيه',
                        onTap: () => _open(context, const BudgetsScreen())),
                    _tile(context,
                        icon: Icons.flag_rounded,
                        title: 'أهداف الادخار',
                        subtitle: s.goals.isEmpty
                            ? 'حط هدفك (عربية، سفر...) وتابع تقدمك'
                            : '${s.goals.length} هدف',
                        onTap: () => _open(context, const GoalsScreen())),
                    _tile(context,
                        icon: Icons.repeat_rounded,
                        title: 'الاشتراكات المتكررة',
                        subtitle: 'التطبيق بيكتشفها من رسايل البنك',
                        onTap: () =>
                            _open(context, const SubscriptionsScreen())),
                    _tile(context,
                        icon: Icons.calendar_view_week_rounded,
                        title: 'ملخص الأسبوع',
                        onTap: () => _open(context, const WeeklyScreen())),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Column(
                  children: [
                    _tile(context,
                        icon: Icons.person_rounded,
                        title: 'الاسم',
                        subtitle: s.userName,
                        onTap: () => _editName(context)),
                    _tile(context,
                        icon: Icons.tune_rounded,
                        title: 'تعديل الرصيد',
                        subtitle: 'صحّح الرصيد المتاح (بيظهر كعملية في القايمة)',
                        onTap: () =>
                            _open(context, const AdjustBalanceScreen())),
                    _tile(context,
                        icon: Icons.payments_rounded,
                        title: 'العملة',
                        subtitle:
                            '${currencyLabel(s.currency)}: التطبيق بيقرا الرسايل بالعملة دي بس',
                        onTap: () => _pickCurrency(context)),
                    _tile(context,
                        icon: Icons.dark_mode_rounded,
                        title: 'المظهر',
                        subtitle: switch (s.themeMode) {
                          'dark' => 'داكن',
                          'light' => 'فاتح',
                          _ => 'زي الموبايل',
                        },
                        onTap: () => _pickTheme(context)),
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
                    _tile(context,
                        icon: Icons.code_rounded,
                        title: 'المطوّر',
                        subtitle: 'يوسف محمد',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const DeveloperScreen()))),
                    _tile(context,
                        icon: Icons.account_balance_wallet_rounded,
                        title: 'تعديل الرصيد',
                        subtitle: 'غيّر الرصيد من غير ما يتحسب دخل أو مصروف',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const AdjustBalanceScreen()))),
                    _tile(context,
                        icon: Icons.restore_from_trash_rounded,
                        title: 'المحذوفات',
                        subtitle: AppState.I.trash.isEmpty
                            ? 'مفيش حاجة محذوفة'
                            : '${AppState.I.trash.length} عملية تقدر ترجعها',
                        onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => const TrashScreen()))),
                    _tile(context,
                        icon: Icons.upload_file_rounded,
                        title: 'نسخة احتياطية',
                        subtitle: s.lastAutoBackup.isEmpty
                            ? 'تتحفظ في Download (وفيه نسخة تلقائية مرة كل يوم عند فتح التطبيق)'
                            : 'نسخة تلقائية يومية. آخر واحدة: ${s.lastAutoBackup} (Download/mizaniyati-auto-backup.json)',
                        onTap: () => _backup(context)),
                    _tile(context,
                        icon: Icons.download_rounded,
                        title: 'استرجاع من نسخة احتياطية',
                        subtitle: 'اختار ملف النسخة (بيستبدل البيانات الحالية)',
                        onTap: () => _restore(context)),
                  ],
                ),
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
      if (!await auth.isDeviceSupported()) {
        _toast(context, 'فعّل قفل الشاشة أو البصمة في إعدادات الموبايل الأول');
        return;
      }
      final ok = await auth.authenticate(
          localizedReason: 'أكد هويتك علشان نفعّل القفل');
      if (ok) await AppState.I.setLock(true);
    } catch (_) {
      if (context.mounted) _toast(context, 'ماقدرتش أفعّل القفل');
    }
  }

  Future<void> _backup(BuildContext context) async {
    try {
      final json = await AppState.I.exportBackup();
      final t = DateTime.now();
      String p(int v) => v.toString().padLeft(2, '0');
      final name =
          'mizaniyati-backup-${t.year}${p(t.month)}${p(t.day)}-${p(t.hour)}${p(t.minute)}.json';
      final res = await _native
          .invokeMethod<String>('saveBackup', {'name': name, 'content': json});
      if (context.mounted) {
        _toast(context, 'اتحفظت النسخة: ${res ?? name} (في Download)');
      }
    } catch (_) {
      if (context.mounted) _toast(context, 'ماقدرتش أحفظ النسخة');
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
        _toast(context, err ?? 'تم الاسترجاع بنجاح');
      }
    } catch (_) {
      if (context.mounted) _toast(context, 'ماقدرتش أقرا الملف');
    }
  }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الميزانيات الشهرية')),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final now = DateTime.now();
          final totals = AppState.I.categoryTotals(now.year, now.month);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text('اضغط على أي تصنيف علشان تحدد له حد شهري.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              const SizedBox(height: 10),
              for (final cat in kExpenseCategories)
                Builder(builder: (_) {
                  final spent = totals[cat] ?? 0;
                  final limit = AppState.I.budgets[cat];
                  final r = limit == null ? 0.0 : spent / limit;
                  final color = r >= 1
                      ? AppColors.expense
                      : r >= 0.8
                          ? const Color(0xFFEA580C)
                          : AppColors.primary;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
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
                                Text(
                                    limit == null
                                        ? '${money(spent)} ${curLabel()}'
                                        : '${money(spent)} / ${money(limit)}',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: AppColors.textMuted)),
                              ]),
                              if (limit != null) ...[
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
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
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
        _toast(context, v > 0
            ? 'المبلغ أكبر من المتاح في الرصيد'
            : 'مفيش المبلغ ده جوه الهدف');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('أهداف الادخار'),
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
                                onPressed: () => _contribute(context, g),
                                icon: const Icon(Icons.add_circle_rounded,
                                    color: AppColors.primary)),
                            IconButton(
                                onPressed: () => AppState.I.removeGoal(g.id),
                                icon: Icon(Icons.delete_outline_rounded,
                                    color: AppColors.textMuted)),
                          ]),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: g.target <= 0
                                  ? 0
                                  : (AppState.I.savedOf(g.id) / g.target)
                                      .clamp(0.0, 1.0),
                              minHeight: 10,
                              color: AppColors.primary,
                              backgroundColor: AppColors.track,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                              '${money(AppState.I.savedOf(g.id))} من ${money(g.target)} ${curLabel()} (${(g.target <= 0 ? 0 : (AppState.I.savedOf(g.id) / g.target * 100).clamp(0, 100)).round()}%)',
                              style: TextStyle(
                                  fontSize: 13, color: AppColors.textMuted)),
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

// ---------------------------------------------------------- subscriptions

class SubscriptionsScreen extends StatelessWidget {
  const SubscriptionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الاشتراكات المتكررة')),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final now = DateTime.now();
          final subs = detectSubscriptions(AppState.I.txns, now);
          if (subs.isEmpty) {
            return const EmptyState(
              icon: Icons.repeat_rounded,
              title: 'مفيش اشتراكات متكررة لسه',
              subtitle:
                  'لما نفس الخدمة تتخصم 3 شهور ورا بعض بنفس المبلغ تقريبا هتظهر هنا',
            );
          }
          var total = 0.0;
          for (final s in subs) {
            total += s.amount;
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text('إجمالي الاشتراكات: ${money(total)} ${curLabel()} في الشهر تقريبا',
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: AppColors.textDark)),
              const SizedBox(height: 10),
              for (final s in subs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.repeat_rounded,
                          color: AppColors.primary),
                      title: Text(s.name,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark)),
                      subtitle: Text(
                          'الخصم الجاي تقريبا: ${dayLabel(s.next)} (${s.months} شهور متتالية)',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.textMuted)),
                      trailing: Text('${money(s.amount)} ${curLabel()}',
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark)),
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

class WeeklyScreen extends StatelessWidget {
  const WeeklyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ملخص الأسبوع')),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: const [WeeklyCard()],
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
        for (final i in list.take(4))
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
                ],
              ),
            ),
          ),
      ],
    );
  }
}
