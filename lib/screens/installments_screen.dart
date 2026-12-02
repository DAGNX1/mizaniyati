import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/installment_schedule.dart';
import '../services/notification_service.dart' show daysWord;
import '../services/sms_parser.dart';
import '../services/sms_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';

class InstallmentsScreen extends StatelessWidget {
  const InstallmentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الأقساط'),
          bottom: TabBar(
            indicatorColor: AppColors.primary,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.textMuted,
            labelStyle:
                const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
            tabs: const [Tab(text: 'الأقساط'), Tab(text: 'الاشتراكات')],
          ),
        ),
        body: const TabBarView(children: [_InstallmentsTab(), _SubscriptionsTab()]),
      ),
    );
  }
}

class _InstallmentsTab extends StatelessWidget {
  const _InstallmentsTab();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ListenableBuilder(
          listenable: AppState.I,
          builder: (context, _) {
            final list = AppState.I.installments;
            if (list.isEmpty) {
              return const EmptyState(
                icon: Icons.payments_rounded,
                title: 'مفيش أقساط لسه',
                subtitle:
                    'ضيف قسط (موبايل، عربية، أجهزة...) والتطبيق هيتابع الدفعات، ويقدر يعرف من رسائل البنك لو دفعت',
              );
            }
            final reserved = AppState.I.reservedForInstallments();
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('المتبقي الشهر ده',
                            style: TextStyle(
                                fontSize: 13, color: AppColors.textMuted)),
                        const SizedBox(height: 2),
                        Text('${money(reserved)} ${curLabel()}',
                            style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                for (final i in list) _InstallmentRow(installment: i),
              ],
            );
          },
        ),
        Positioned(
          left: 16,
          bottom: 16,
          child: FloatingActionButton(
            heroTag: 'addInstallment',
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            onPressed: () => openInstallmentSheet(context),
            child: const Icon(Icons.add_rounded),
          ),
        ),
      ],
    );
  }
}

class _Ring extends StatelessWidget {
  final double progress;
  final Color color;
  final String label;
  const _Ring(
      {required this.progress, required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 50,
      height: 50,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: 50,
            height: 50,
            child: CircularProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              strokeWidth: 5,
              color: color,
              backgroundColor: AppColors.track,
            ),
          ),
          Text(label,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark)),
        ],
      ),
    );
  }
}

/// The slim installment card. Tap for months, SMS check and delete.
class _InstallmentRow extends StatelessWidget {
  final Installment installment;
  const _InstallmentRow({required this.installment});

  @override
  Widget build(BuildContext context) {
    final st = AppState.I;
    final paid = st.paidMonthsOf(installment.id!).length;
    final nd = st.nextDueOf(installment);
    final today = DateTime.now();
    final left = nd == null
        ? 0
        : nd.date
            .difference(DateTime(today.year, today.month, today.day))
            .inDays;
    final done = nd == null;
    final urgent = !done && left <= 3;
    final due = done
        ? 'خلص ✓'
        : left < 0
            ? 'متأخر ${daysWord(-left)}'
            : left == 0
                ? 'يستحق النهاردة'
                : 'يستحق ${dayMonth(nd.date)}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          builder: (_) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: ListenableBuilder(
                listenable: AppState.I,
                builder: (ctx, _) => AppState.I.installments
                        .any((e) => e.id == installment.id)
                    ? _InstallmentCard(installment: installment)
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _Ring(
                progress:
                    installment.months == 0 ? 0 : paid / installment.months,
                color: done
                    ? AppColors.income
                    : (urgent ? const Color(0xFFF59E0B) : AppColors.primary),
                label: '$paid/${installment.months}',
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(installment.name,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15.5,
                            color: AppColors.textDark)),
                    const SizedBox(height: 2),
                    Text(due,
                        style: TextStyle(
                            fontSize: 12.5,
                            color: urgent
                                ? AppColors.expense
                                : AppColors.textMuted)),
                  ],
                ),
              ),
              Text(money(installment.monthlyAmount),
                  style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: AppColors.textDark)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubscriptionsTab extends StatelessWidget {
  const _SubscriptionsTab();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final st = AppState.I;
        final live = st.subsConfirmedLive;
        final liveKeys = {for (final s in live) s.key};
        final cands = st.subCandidates;
        if (live.isEmpty && cands.isEmpty && st.subsOk.isEmpty) {
          return const EmptyState(
            icon: Icons.repeat_rounded,
            title: 'مفيش اشتراكات',
            subtitle:
                'لو لقينا خدمة بتتخصم كل شهر هنسألك لو دي اشتراك. مش هنحسب حاجة غير اللي تأكدها.',
          );
        }
        Widget title(String t) => Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
              child: Text(t,
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted)),
            );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (st.subsOk.isNotEmpty) ...[
              title('اشتراكات أكدتها'),
              for (final s in live)
                _SubRow(
                  name: s.name,
                  amount: s.amount,
                  sub: 'الخصم الجاي تقريبا: ${dayLabel(s.next)}',
                  onRemove: () => st.dismissSub(s.key),
                ),
              for (final e in st.subsOk.entries)
                if (!liveKeys.contains(e.key))
                  _SubRow(
                    name: (e.value['n'] ?? '').toString(),
                    amount: (e.value['a'] as num?)?.toDouble() ?? 0,
                    sub: 'مفيش خصم جديد ظاهر (مش محسوب)',
                    onRemove: () => st.dismissSub(e.key),
                  ),
            ],
            if (cands.isNotEmpty) ...[
              title('ممكن تكون اشتراكات'),
              for (final s in cands)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.name,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark)),
                      const SizedBox(height: 2),
                      Text(
                          'اتخصم ${money(s.amount)} ${curLabel()} في ${s.months} شهور ورا بعض',
                          style: TextStyle(
                              fontSize: 12.5, color: AppColors.textMuted)),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text('هل ده اشتراك؟',
                                style: TextStyle(color: AppColors.textDark)),
                          ),
                          FilledButton(
                            onPressed: () => st.confirmSub(s),
                            style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 8)),
                            child: const Text('أيوه'),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () => st.dismissSub(s.key),
                            child: const Text('تجاهل'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 6),
            Text(
                'الاشتراكات اللي مش مؤكدة مش بتتحسب في المتاح للصرف ومفيش لها تنبيهات.',
                style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        );
      },
    );
  }
}

class _SubRow extends StatelessWidget {
  final String name;
  final double amount;
  final String sub;
  final VoidCallback onRemove;
  const _SubRow(
      {required this.name,
      required this.amount,
      required this.sub,
      required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const Icon(Icons.repeat_rounded, color: AppColors.primary),
        title: Text(name,
            style: TextStyle(
                fontWeight: FontWeight.w700, color: AppColors.textDark)),
        subtitle: Text(sub,
            style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${money(amount)} ${curLabel()}',
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: AppColors.textDark)),
            IconButton(
              tooltip: 'مش اشتراك',
              onPressed: onRemove,
              icon: Icon(Icons.close_rounded,
                  size: 18, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstallmentCard extends StatelessWidget {
  final Installment installment;

  const _InstallmentCard({required this.installment});

  Future<void> _detectFromSms(BuildContext context) async {
    final service = SmsService();
    var ok = await service.checkPermission();
    if (!ok) ok = await service.requestPermission();
    if (!ok) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('محتاجين إذن قراءة الرسائل علشان نفحص الدفعات')));
      }
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('بنفحص الرسائل...')));
    }
    final inbox = await service.getInbox(maxCount: 800, sinceDays: 400);
    final parsed = inbox.map((m) => parseSms(m, AppState.I.currency)).toList();
    var found = 0;
    for (final month in installment.monthKeys()) {
      if (AppState.I.isPaid(installment.id!, month)) continue;
      final parts = month.split('-');
      final y = int.parse(parts[0]);
      final m = int.parse(parts[1]);
      for (final p in parsed) {
        final d = p.sms.date;
        if (d.year == y &&
            d.month == m &&
            smsMatchesInstallment(
                p, installment.keyword, installment.monthlyAmount)) {
          await AppState.I.markPayment(
            installment.id!,
            month,
            p.amount ?? installment.monthlyAmount,
            source: 'sms',
            smsKey: p.sms.key,
            paidAt: p.sms.date,
          );
          found++;
          break;
        }
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(found == 0
              ? 'ملقناش دفعات جديدة في الرسائل'
              : 'اتسجلت $found دفعة من الرسائل')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final paid = AppState.I.paidMonthsOf(installment.id!);
    final monthKeys = installment.monthKeys();
    final paidCount = paid.length;
    final progress = installment.months == 0
        ? 0.0
        : paidCount / installment.months;
    final remaining =
        (installment.months - paidCount) * installment.monthlyAmount;

    final nd = AppState.I.nextDueOf(installment);
    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.payments_rounded,
                      color: AppColors.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(installment.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                      Text(
                        'القسط: ${money(installment.monthlyAmount)} • الإجمالي: ${money(installment.totalAmount)}',
                        style: TextStyle(
                            fontSize: 12, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () async {
                    await AppState.I.deleteInstallment(installment.id!);
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  icon: Icon(Icons.delete_outline_rounded,
                      color: AppColors.textMuted, size: 20),
                ),
              ],
            ),
            if (nd != null) _NextDueBanner(nd: nd),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: AppColors.track,
                valueColor:
                    const AlwaysStoppedAnimation(AppColors.primary),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('$paidCount من ${installment.months} شهر',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark)),
                Text('متبقي ${money(remaining)}',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textMuted)),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final mk in monthKeys)
                  _MonthChip(
                    label: monthKeyLabel(mk).split(' ').first,
                    paid: paid.contains(mk),
                    onTap: () {
                      if (paid.contains(mk)) {
                        AppState.I.unmarkPayment(installment.id!, mk);
                      } else {
                        AppState.I.markPayment(
                            installment.id!, mk, installment.monthlyAmount);
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _detectFromSms(context),
                icon: const Icon(Icons.sms_rounded, size: 18),
                label: Text(installment.keyword.isEmpty
                    ? 'تحقق من الدفع بالرسائل'
                    : 'تحقق من الدفع بالرسائل («${installment.keyword}»)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NextDueBanner extends StatelessWidget {
  final NextDue nd;
  const _NextDueBanner({required this.nd});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final left = nd.date.difference(today).inDays;
    final late = left < 0;
    final when = late
        ? 'متأخر ${daysWord(-left)}'
        : left == 0
            ? 'النهاردة'
            : 'بعد ${daysWord(left)}';
    final color = late || left <= 3 ? AppColors.expense : AppColors.primary;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.event_rounded, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'القسط القادم: ${shortDate(nd.date)} ($when)',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: color),
            ),
          ),
          Text(
            nd.assumed ? '${nd.cadenceLabel} (تقدير)' : nd.cadenceLabel,
            style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _MonthChip extends StatelessWidget {
  final String label;
  final bool paid;
  final VoidCallback onTap;

  const _MonthChip({
    required this.label,
    required this.paid,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: paid
              ? AppColors.primary.withValues(alpha: 0.15)
              : AppColors.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: paid ? AppColors.primary : AppColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (paid) ...[
              const Icon(Icons.check_rounded,
                  size: 13, color: AppColors.primary),
              const SizedBox(width: 3),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: paid ? AppColors.primary : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> openInstallmentSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _InstallmentSheet(),
  );
}

class _InstallmentSheet extends StatefulWidget {
  const _InstallmentSheet();

  @override
  State<_InstallmentSheet> createState() => _InstallmentSheetState();
}

class _InstallmentSheetState extends State<_InstallmentSheet> {
  final _name = TextEditingController();
  final _total = TextEditingController();
  final _monthly = TextEditingController();
  final _months = TextEditingController();
  final _keyword = TextEditingController();
  late DateTime _start;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _start = DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _name.dispose();
    _total.dispose();
    _monthly.dispose();
    _months.dispose();
    _keyword.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final total = double.tryParse(_total.text.trim()) ?? 0;
    final months = int.tryParse(_months.text.trim()) ?? 0;
    var monthly = double.tryParse(_monthly.text.trim()) ?? 0;
    if (monthly <= 0 && total > 0 && months > 0) monthly = total / months;
    if (_name.text.trim().isEmpty || monthly <= 0 || months <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('كمل الاسم والقسط الشهري وعدد الشهور')));
      return;
    }
    setState(() => _saving = true);
    await AppState.I.addInstallment(Installment(
      name: _name.text.trim(),
      totalAmount: total > 0 ? total : monthly * months,
      monthlyAmount: monthly,
      months: months,
      startDate: _start,
      keyword: _keyword.text.trim(),
    ));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.handle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('قسط جديد',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                  hintText: 'اسم القسط (مثال: موبايل، عربية)'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _monthly,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        const InputDecoration(hintText: 'القسط الشهري'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _months,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: 'عدد الشهور'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _total,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                  hintText: 'الإجمالي (اختياري، بيتحسب لوحده)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _keyword,
              decoration: const InputDecoration(
                  hintText:
                      'كلمة في رسالة البنك (اختياري، مثال: اسم المتجر)'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _start,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) {
                  setState(() => _start = picked);
                }
              },
              icon: const Icon(Icons.calendar_month_rounded),
              label: Text('أول قسط: ${shortDate(_start)}'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textDark,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: const Text('حفظ القسط'),
            ),
          ],
        ),
      ),
    );
  }
}
