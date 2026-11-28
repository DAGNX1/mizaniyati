import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';

Future<void> openTxnSheet(
  BuildContext context, {
  Txn? existing,
  String? prefillTitle,
  double? prefillAmount,
  String? prefillType,
  DateTime? prefillDate,
  String? prefillSmsKey,
}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TxnSheet(
      existing: existing,
      prefillTitle: prefillTitle,
      prefillAmount: prefillAmount,
      prefillType: prefillType,
      prefillDate: prefillDate,
      prefillSmsKey: prefillSmsKey,
    ),
  );
}

class _TxnSheet extends StatefulWidget {
  final Txn? existing;
  final String? prefillTitle;
  final double? prefillAmount;
  final String? prefillType;
  final DateTime? prefillDate;
  final String? prefillSmsKey;

  const _TxnSheet({
    this.existing,
    this.prefillTitle,
    this.prefillAmount,
    this.prefillType,
    this.prefillDate,
    this.prefillSmsKey,
  });

  @override
  State<_TxnSheet> createState() => _TxnSheetState();
}

class _TxnSheetState extends State<_TxnSheet> {
  late String _type;
  late TextEditingController _title;
  late TextEditingController _amount;
  late TextEditingController _note;
  late String _category;
  late DateTime _date;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = e?.type ?? widget.prefillType ?? 'expense';
    _title = TextEditingController(text: e?.title ?? widget.prefillTitle ?? '');
    _amount = TextEditingController(
        text: e != null
            ? (e.amount % 1 == 0
                ? e.amount.toStringAsFixed(0)
                : e.amount.toString())
            : (widget.prefillAmount != null
                ? (widget.prefillAmount! % 1 == 0
                    ? widget.prefillAmount!.toStringAsFixed(0)
                    : widget.prefillAmount!.toString())
                : ''));
    _note = TextEditingController(text: e?.note ?? '');
    _category = e?.category ??
        (_type == 'expense'
            ? kExpenseCategories.first
            : (_type == 'transfer'
                ? kTransferCategories.first
                : kIncomeCategories.first));
    _date = e?.date ?? widget.prefillDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  List<String> get _categories =>
      _type == 'expense'
          ? kExpenseCategories
          : (_type == 'transfer' ? kTransferCategories : kIncomeCategories);

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _date = DateTime(
          picked.year, picked.month, picked.day, _date.hour, _date.minute));
    }
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اكتب مبلغ صحيح الأول')));
      return;
    }
    setState(() => _saving = true);
    final e = widget.existing;
    final txn = Txn(
      id: e?.id,
      title: _title.text.trim(),
      amount: amount,
      type: _type,
      category: _category,
      date: _date,
      note: _note.text.trim(),
      source: e?.source ?? (widget.prefillSmsKey != null ? 'sms' : 'manual'),
      smsKey: e?.smsKey ?? widget.prefillSmsKey,
    );
    if (e == null) {
      await AppState.I.addTxn(txn);
    } else {
      await AppState.I.updateTxn(txn);
    }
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
            Text(
              widget.existing == null ? 'عملية جديدة' : 'تعديل العملية',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                    value: 'expense',
                    label: Text('مصروف'),
                    icon: Icon(Icons.arrow_upward_rounded)),
                ButtonSegment(
                    value: 'income',
                    label: Text('دخل'),
                    icon: Icon(Icons.arrow_downward_rounded)),
                ButtonSegment(
                    value: 'transfer',
                    label: Text('بين حساباتي'),
                    icon: Icon(Icons.sync_alt_rounded)),
              ],
              selected: {_type},
              onSelectionChanged: (s) {
                setState(() {
                  _type = s.first;
                  if (!_categories.contains(_category)) {
                    _category = _categories.first;
                  }
                });
              },
              style: ButtonStyle(
                textStyle: WidgetStateProperty.all(const TextStyle(
                    fontFamily: 'Cairo', fontWeight: FontWeight.w600)),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))
              ],
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark),
              decoration: const InputDecoration(hintText: '0.00'),
              autofocus: widget.existing == null && widget.prefillAmount == null,
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _title,
              decoration: const InputDecoration(hintText: 'الوصف (اختياري)'),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in _categories)
                  ChoiceChip(
                    label: Text(c),
                    selected: _category == c,
                    onSelected: (_) => setState(() => _category = c),
                    selectedColor: AppColors.primary.withValues(alpha: 0.15),
                    labelStyle: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight:
                          _category == c ? FontWeight.w700 : FontWeight.w500,
                      color: _category == c
                          ? AppColors.primary
                          : AppColors.textDark,
                    ),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_month_rounded),
              label: Text(dayLabel(_date)),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textDark,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              decoration: const InputDecoration(hintText: 'ملاحظة (اختياري)'),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(widget.existing == null ? 'حفظ' : 'حفظ التعديل'),
            ),
          ],
        ),
      ),
    );
  }
}
