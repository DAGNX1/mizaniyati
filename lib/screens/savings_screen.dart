import 'package:flutter/material.dart';

import '../services/insights.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import 'more_screens.dart' show toast;

double? _num(String s) => double.tryParse(s.trim().replaceAll(',', ''));

/// Savings: main savings (moves in and out of the general account) and the
/// goals that live under it.
class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  Future<String?> _ask(BuildContext context, String title, String hint,
      {String? note, String ok = 'حفظ', String initial = ''}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(note,
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
            ),
          TextField(
            key: const ValueKey('askField'),
            controller: c,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(hintText: hint),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
              key: const ValueKey('askOk'),
              onPressed: () => Navigator.pop(ctx, c.text),
              child: Text(ok)),
        ],
      ),
    );
  }

  Future<void> _move(BuildContext context, bool toSavings) async {
    final st = AppState.I;
    final r = await _ask(
        context,
        toSavings ? 'حوّل للادخار' : 'اسحب من الادخار',
        'المبلغ',
        note: toSavings
            ? 'المتاح للصرف: ${money(st.availableToSpend)} ${curLabel()}'
            : 'الادخار الرئيسي: ${money(st.mainSavings)} ${curLabel()}');
    final v = r == null ? null : _num(r);
    if (v == null || v <= 0) return;
    final err = await st.moveSavings(toSavings ? v : -v);
    if (err != null && context.mounted) toast(context, err);
  }

  Future<void> _add(BuildContext context) async {
    final n = TextEditingController();
    final t = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('هدف جديد'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              key: const ValueKey('goalName'),
              controller: n,
              decoration:
                  const InputDecoration(hintText: 'اسم الهدف (مثلا: عربية)')),
          const SizedBox(height: 10),
          TextField(
              key: const ValueKey('goalTarget'),
              controller: t,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(hintText: 'المبلغ المطلوب')),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              key: const ValueKey('goalAdd'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إضافة')),
        ],
      ),
    );
    final target = _num(t.text);
    if (ok == true && n.text.trim().isNotEmpty && target != null && target > 0) {
      await AppState.I.addGoal(n.text.trim(), target);
    }
  }

  Future<void> _contribute(BuildContext context, Goal g, bool into) async {
    final st = AppState.I;
    final r = await _ask(context, into ? 'ادّخر لـ ${g.name}' : 'اسحب من ${g.name}',
        'المبلغ',
        note: into
            ? 'الادخار الرئيسي: ${money(st.mainSavings)} ${curLabel()}'
            : 'جوه الهدف: ${money(st.savedOf(g.id))} ${curLabel()}');
    final v = r == null ? null : _num(r);
    if (v == null || v <= 0) return;
    final done = await st.contributeGoal(g.id, into ? v : -v);
    if (!done && context.mounted) {
      toast(context,
          into ? 'المبلغ أكبر من الادخار الرئيسي' : 'مفيش المبلغ ده جوه الهدف');
    }
  }

  Future<void> _edit(BuildContext context, Goal g) async {
    final n = TextEditingController(text: g.name);
    final t = TextEditingController(text: money(g.target).replaceAll(',', ''));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل الهدف'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              key: const ValueKey('editName'),
              controller: n,
              decoration: const InputDecoration(labelText: 'الاسم')),
          const SizedBox(height: 10),
          TextField(
              key: const ValueKey('editTarget'),
              controller: t,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  labelText: 'المبلغ المطلوب',
                  helperText: 'لو قللته عن اللي جواه، الزيادة بترجع للادخار')),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              key: const ValueKey('editOk'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حفظ')),
        ],
      ),
    );
    if (ok == true) {
      await AppState.I.editGoal(g.id, name: n.text, target: _num(t.text));
    }
  }

  Future<void> _auto(BuildContext context, Goal g) async {
    final a = TextEditingController(
        text: g.autoAmount > 0 ? money(g.autoAmount).replaceAll(',', '') : '');
    final d = TextEditingController(text: '${g.autoDay}');
    var on = g.autoOn;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text('تحويل شهري لـ ${g.name}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(
              key: const ValueKey('autoSwitch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('تحويل تلقائي كل شهر'),
              value: on,
              onChanged: (v) => set(() => on = v),
            ),
            if (on) ...[
              TextField(
                  key: const ValueKey('autoAmount'),
                  controller: a,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'المبلغ')),
              TextField(
                  key: const ValueKey('autoDay'),
                  controller: d,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'اليوم من الشهر (1-28)')),
              const SizedBox(height: 8),
              Text('بيتحول من الادخار الرئيسي. لو مفيش كفاية هيجيلك إشعار.',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
                key: const ValueKey('autoOk'),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('حفظ')),
          ],
        ),
      ),
    );
    if (ok == true) {
      await AppState.I.setGoalAuto(g.id,
          on: on, amount: _num(a.text) ?? 0, day: int.tryParse(d.text) ?? 1);
    }
  }

  Future<void> _delete(BuildContext context, Goal g) async {
    final saved = AppState.I.savedOf(g.id);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('حذف ${g.name}؟'),
        content: Text(saved > 0.005
            ? '${money(saved)} ${curLabel()} هترجع للادخار الرئيسي.'
            : 'الهدف فاضي.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              key: const ValueKey('deleteOk'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true) await AppState.I.removeGoal(g.id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الادخار والأهداف')),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('addGoal'),
        heroTag: 'addGoal',
        onPressed: () => _add(context),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('هدف جديد'),
      ),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final st = AppState.I;
          final goals = st.goals.where((g) => g.status != 'done').toList();
          final main = st.mainSavings;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFF0F766E), Color(0xFF14B8A6)],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft),
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('إجمالي المدخر',
                        style: TextStyle(color: Colors.white70)),
                    const SizedBox(height: 4),
                    Text('${money(st.savingsTotal)} ${curLabel()}',
                        key: const ValueKey('savingsTotal'),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: Text(
                            'الادخار الرئيسي ${money(main)}  •  في الأهداف ${money(st.goalsTotal)}',
                            style: TextStyle(
                                color: main < 0
                                    ? const Color(0xFFFECACA)
                                    : Colors.white70,
                                fontSize: 12.5)),
                      ),
                    ]),
                    if (main < -0.005) ...[
                      const SizedBox(height: 6),
                      const Text(
                          'الادخار الرئيسي بالسالب بسبب تحويل دولي. حوّل مبلغ للادخار.',
                          style: TextStyle(
                              color: Color(0xFFFECACA), fontSize: 12)),
                    ],
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey('toSavings'),
                          onPressed: () => _move(context, true),
                          style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppColors.primary),
                          child: const Text('حوّل للادخار'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          key: const ValueKey('fromSavings'),
                          onPressed: () => _move(context, false),
                          style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white70)),
                          child: const Text('اسحب للمتاح'),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (goals.isEmpty)
                const EmptyState(
                  icon: Icons.flag_rounded,
                  title: 'مفيش أهداف لسه',
                  subtitle: 'دوس "هدف جديد" وحط هدفك',
                ),
              for (final g in goals) _goalCard(context, st, g),
            ],
          );
        },
      ),
    );
  }

  Widget _goalCard(BuildContext context, AppState st, Goal g) {
    final saved = st.savedOf(g.id);
    final p = g.target <= 0 ? 0.0 : (saved / g.target).clamp(0.0, 1.0);
    final complete = g.target > 0 && saved + 0.005 >= g.target;
    final asking = complete && g.status == 'active';
    String? autoLine;
    if (g.autoOn && g.autoAmount > 0) {
      final left = g.target - saved;
      final months = left > 0 ? (left / g.autoAmount).ceil() : 0;
      autoLine =
          'تحويل شهري: ${money(g.autoAmount)} ${curLabel()} • يوم ${g.autoDay}${months > 0 ? ' • باقي حوالي $months شهر' : ''}';
    }
    return Padding(
      key: ValueKey('goal-${g.id}'),
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(24),
          border: asking ? Border.all(color: AppColors.income, width: 1.6) : null,
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(complete ? '${g.name} • اكتمل' : g.name,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textDark)),
                    Text('الهدف ${money(g.target)} ${curLabel()}',
                        style: TextStyle(
                            fontSize: 12.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                key: ValueKey('menu-${g.id}'),
                onSelected: (v) {
                  if (v == 'edit') _edit(context, g);
                  if (v == 'auto') _auto(context, g);
                  if (v == 'out') _contribute(context, g, false);
                  if (v == 'del') _delete(context, g);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('تعديل')),
                  PopupMenuItem(value: 'auto', child: Text('تحويل شهري')),
                  PopupMenuItem(value: 'out', child: Text('سحب من الهدف')),
                  PopupMenuItem(value: 'del', child: Text('حذف')),
                ],
              ),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: p,
                minHeight: 9,
                color: complete ? AppColors.income : AppColors.primary,
                backgroundColor: AppColors.track,
              ),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Text('${money(saved)} ${curLabel()}',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
              const Spacer(),
              Text('${(p * 100).floor()}%',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 13)),
            ]),
            if (autoLine != null) ...[
              const SizedBox(height: 6),
              Text(autoLine,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
            ],
            const SizedBox(height: 10),
            if (asking)
              Row(children: [
                Expanded(
                  child: FilledButton(
                    key: ValueKey('withdraw-${g.id}'),
                    onPressed: () =>
                        st.completeGoal(g.id, withdraw: true),
                    child: const Text('سحب للادخار'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonal(
                    key: ValueKey('keep-${g.id}'),
                    onPressed: () =>
                        st.completeGoal(g.id, withdraw: false),
                    child: const Text('إبقاء'),
                  ),
                ),
              ])
            else
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton(
                  key: ValueKey('save-${g.id}'),
                  onPressed: () => _contribute(context, g, true),
                  child: const Text('ادّخر'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
