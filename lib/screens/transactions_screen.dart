import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import '../models/models.dart';
import 'add_txn_sheet.dart';

const _quickCats = [
  'بقالة',
  'مطاعم وكافيهات',
  'مواصلات',
  'تسوق',
  'عائلة وأصحاب',
  'أخرى',
];

/// Tap on a domestic transfer: pick what it was for (or keep it as is).
void _quickClassify(BuildContext context, Txn t) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('التحويل ده كان على إيه؟',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _quickCats)
                ActionChip(
                  label: Text(c),
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await AppState.I.updateTxn(t.copyWith(category: c));
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              openTxnSheet(context, existing: t);
            },
            child: const Text('تعديل كامل'),
          ),
        ],
      ),
    ),
  );
}

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  late DateTime _month;
  String _filter = 'all'; // all | expense | income

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  void _shiftMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isCurrentMonth =
        _month.year == now.year && _month.month == now.month;
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final items = AppState.I.txnsOfMonth(
          _month.year,
          _month.month,
          type: _filter == 'all' ? null : _filter,
        );
        final (income, expense) =
            AppState.I.monthSummary(_month.year, _month.month);
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => _shiftMonth(-1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                  Text(monthLabel(_month),
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700)),
                  IconButton(
                    onPressed: isCurrentMonth ? null : () => _shiftMonth(1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  _FilterChip(
                    label: 'الكل',
                    selected: _filter == 'all',
                    onTap: () => setState(() => _filter = 'all'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'مصاريف ${money(expense)}',
                    selected: _filter == 'expense',
                    onTap: () => setState(() => _filter = 'expense'),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'دخل ${money(income)}',
                    selected: _filter == 'income',
                    onTap: () => setState(() => _filter = 'income'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: items.isEmpty
                  ? const EmptyState(
                      icon: Icons.receipt_long_rounded,
                      title: 'مفيش عمليات في الشهر ده',
                      subtitle: 'دوس + علشان تضيف أول عملية',
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 90),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final t = items[i];
                        return Dismissible(
                          key: ValueKey('txn-${t.id}'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerLeft,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 20),
                            decoration: BoxDecoration(
                              color: AppColors.expense.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(Icons.delete_outline_rounded,
                                color: AppColors.expense),
                          ),
                          onDismissed: (_) async {
                            await AppState.I.deleteTxn(t.id!);
                            if (context.mounted) {
                              final m = ScaffoldMessenger.of(context);
                              m.hideCurrentSnackBar();
                              m.showSnackBar(
                                SnackBar(
                                  content: const Text('اتمسحت'),
                                  action: SnackBarAction(
                                    label: 'تراجع',
                                    onPressed: () =>
                                        AppState.I.restoreLastDeleted(),
                                  ),
                                ),
                              );
                            }
                          },
                          child: TxnTile(
                            txn: t,
                            onTap: (t.isAdjustment || t.isGoalMove)
                                ? null
                                : () => t.category == kDomesticTransfer
                                    ? _quickClassify(context, t)
                                    : openTxnSheet(context, existing: t),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? AppColors.primary : AppColors.line),
        ),
        child: Text(
          label,
          textDirection: TextDirection.ltr,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textDark,
          ),
        ),
      ),
    );
  }
}
