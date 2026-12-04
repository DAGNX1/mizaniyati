import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';

String _dt(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${d.day}/${d.month}/${d.year}';
}

/// Row under the balance card: shows the last adjustment, tap to edit.
class BalanceAdjustBanner extends StatelessWidget {
  const BalanceAdjustBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final log = AppState.I.adjLog;
    final text = log.isEmpty
        ? 'تعديل الرصيد الأساسي'
        : 'الرصيد كان ${money((log.first['from'] as num).toDouble())} وانت عدلته لـ ${money((log.first['to'] as num).toDouble())}';
    return InkWell(
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => const AdjustBalanceScreen())),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          const Icon(Icons.tune_rounded, color: AppColors.primary, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 13, color: AppColors.textDark)),
          ),
        ]),
      ),
    );
  }
}

class AdjustBalanceScreen extends StatefulWidget {
  const AdjustBalanceScreen({super.key});

  @override
  State<AdjustBalanceScreen> createState() => _AdjustBalanceScreenState();
}

class _AdjustBalanceScreenState extends State<AdjustBalanceScreen> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    final b = AppState.I.generalBalance;
    _c = TextEditingController(
        text: b % 1 == 0 ? b.toStringAsFixed(0) : b.toStringAsFixed(2));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double? _parse() {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    var t = _c.text.trim().replaceAll('٫', '.').replaceAll(',', '');
    for (var i = 0; i < 10; i++) {
      t = t.replaceAll(ar[i], '$i');
    }
    return double.tryParse(t);
  }

  Future<void> _save() async {
    final v = _parse();
    if (v == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('اكتب رقم صحيح')));
      return;
    }
    await AppState.I.setBalance(v);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('تعديل الرصيد')),
        body: ListenableBuilder(
          listenable: AppState.I,
          builder: (context, _) {
            final log = AppState.I.adjLog;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'رصيد الحساب العام: ${money(AppState.I.generalBalance)}\n'
                  'التعديل بيصحّح الحساب العام بس (مش الادخار)، ومش بيتحسب دخل ولا مصروف ولا بيظهر في التقارير.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _c,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true),
                  decoration: const InputDecoration(labelText: 'الرصيد الصح'),
                ),
                const SizedBox(height: 14),
                FilledButton(onPressed: _save, child: const Text('حفظ التعديل')),
                if (log.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  const SectionTitle('سجل التعديلات'),
                  const SizedBox(height: 8),
                  for (final e in log)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.tune_rounded,
                            color: AppColors.primary),
                        title: Text(
                            'كان ${money((e['from'] as num).toDouble())} وعدلته لـ ${money((e['to'] as num).toDouble())}'),
                        subtitle: Text(_dt(e['at'] as int)),
                      ),
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('المحذوفات'),
          actions: [
            TextButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('تفضي المحذوفات؟'),
                    content: const Text('مش هتقدر ترجعهم بعد كده.'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('تفضية')),
                    ],
                  ),
                );
                if (ok == true) await AppState.I.emptyTrash();
              },
              child: const Text('تفضية'),
            ),
          ],
        ),
        body: ListenableBuilder(
          listenable: AppState.I,
          builder: (context, _) {
            final items = AppState.I.trash;
            if (items.isEmpty) {
              return const EmptyState(
                icon: Icons.delete_outline_rounded,
                title: 'مفيش حاجة محذوفة',
                subtitle: 'أي عملية تمسحها هتلاقيها هنا وترجعها',
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final m = items[i];
                final t = Txn.fromMap(Map<String, Object?>.from(m));
                return Card(
                  child: ListTile(
                    title: Text(t.title.isEmpty ? t.category : t.title),
                    subtitle: Text(
                        '${t.isTransfer ? '⇄' : (t.isExpense ? '-' : '+')} ${money(t.amount)} • اتمسحت ${_dt((m['deletedAt'] as num?)?.toInt() ?? 0)}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        tooltip: 'رجّع',
                        icon: const Icon(Icons.restore_rounded,
                            color: AppColors.primary),
                        onPressed: () async {
                          final ok = await AppState.I.restoreTxn(i);
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('ماقدرتش أرجعها')));
                          }
                        },
                      ),
                      IconButton(
                        tooltip: 'مسح نهائي',
                        icon: Icon(Icons.close_rounded,
                            color: AppColors.textMuted),
                        onPressed: () => AppState.I.purgeTrashItem(i),
                      ),
                    ]),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
