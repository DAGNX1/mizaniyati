import 'package:flutter/material.dart';

import '../services/notif_center.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';

/// One switch for every kind of notification, plus quiet hours and the
/// low-balance limit.
class NotifSettingsScreen extends StatelessWidget {
  const NotifSettingsScreen({super.key});

  Future<void> _pickHour(BuildContext c, int cur, ValueChanged<int> done) async {
    final t = await showTimePicker(
        context: c, initialTime: TimeOfDay(hour: cur, minute: 0));
    if (t != null) done(t.hour);
  }

  Future<void> _limit(BuildContext c) async {
    final ctrl = TextEditingController(text: money(AppState.I.lowBalanceLimit));
    final ok = await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: const Text('حد تنبيه المتاح للصرف'),
        content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: 'مثلا 100 (صفر = مقفول)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );
    final v = double.tryParse(ctrl.text.trim().replaceAll(',', ''));
    if (ok == true && v != null && v >= 0) await AppState.I.setLowLimit(v);
  }

  String _h(int h) {
    final x = h % 12 == 0 ? 12 : h % 12;
    return '$x ${h >= 12 ? 'م' : 'ص'}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        final groups = <String, List<NType>>{};
        for (final t in NType.values) {
          groups.putIfAbsent(t.group, () => []).add(t);
        }
        return Scaffold(
          appBar: AppBar(title: const Text('إعدادات الإشعارات')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: Column(children: [
                  ListTile(
                    leading: const Icon(Icons.bedtime_outlined),
                    title: const Text('وقت الصمت'),
                    subtitle: Text('كل الإشعارات من غير صوت من ${_h(s.quietFrom)} لـ ${_h(s.quietTo)}'),
                    onTap: () => _pickHour(context, s.quietFrom, (from) {
                      _pickHour(context, s.quietTo, (to) => s.setQuiet(from, to));
                      s.setQuiet(from, s.quietTo);
                    }),
                  ),
                  ListTile(
                    leading: const Icon(Icons.warning_amber_rounded),
                    title: const Text('تنبيه المتاح للصرف'),
                    subtitle: Text(s.lowBalanceLimit <= 0
                        ? 'مقفول'
                        : 'لما ينزل تحت ${money(s.lowBalanceLimit)} ${curLabel()}'),
                    onTap: () => _limit(context),
                  ),
                ]),
              ),
              for (final e in groups.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
                  child: Text(e.key,
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.textMuted)),
                ),
                Card(
                  child: Column(children: [
                    for (final t in e.value)
                      SwitchListTile(
                        title: Text(t.label),
                        value: s.typeOn(t),
                        onChanged: (v) => s.setTypeOn(t, v),
                      ),
                  ]),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
