import 'package:flutter/material.dart';

import '../models/models.dart';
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
    return ListenableBuilder(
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
        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 90),
          itemCount: list.length,
          itemBuilder: (context, i) => _InstallmentCard(installment: list[i]),
        );
      },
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
                  },
                  icon: Icon(Icons.delete_outline_rounded,
                      color: AppColors.textMuted, size: 20),
                ),
              ],
            ),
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
    _start = DateTime(now.year, now.month);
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
                  setState(() =>
                      _start = DateTime(picked.year, picked.month, 1));
                }
              },
              icon: const Icon(Icons.calendar_month_rounded),
              label: Text('أول قسط: ${monthLabel(_start)}'),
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
