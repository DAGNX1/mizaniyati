import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import 'add_txn_sheet.dart';
import 'installments_screen.dart';
import 'sms_screen.dart';

class HomeScreen extends StatelessWidget {
  final void Function(int tab) onNavigate;

  const HomeScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final st = AppState.I;
        final now = DateTime.now();
        final recent = st.txns.where((t) => !t.isAdjustment).take(8).toList();
        final (inc, exp) = st.monthSummary(now.year, now.month);
        final asks = st.pending.length + st.payAsk.length + st.instAsks.length;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
          children: [
            if (asks > 0) ...[
              InkWell(
                key: const ValueKey('homeAsks'),
                onTap: () {
                  if (st.instAsks.isNotEmpty && st.pending.isEmpty && st.payAsk.isEmpty) {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const InstallmentsScreen()));
                  } else {
                    openSmsScreen(context);
                  }
                },
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(children: [
                    const Icon(Icons.help_outline_rounded,
                        color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('$asks عملية محتاجة ردك. دوس علشان تختار.',
                          style: TextStyle(color: AppColors.textDark)),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _AvailableCard(
              available: st.availableToSpend,
              spent: exp,
              income: inc,
              hidden: st.hideBalance,
              onToggleHidden: () => st.setHideBalance(!st.hideBalance),
            ),
            const SizedBox(height: 12),
            _NextInstallment(st: st),
            const SizedBox(height: 20),
            SectionTitle(
              'آخر العمليات',
              actionLabel: 'عرض الكل',
              onAction: () => onNavigate(1),
            ),
            const SizedBox(height: 8),
            if (recent.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: EmptyState(
                    icon: Icons.receipt_long_rounded,
                    title: 'لسه مفيش عمليات',
                    subtitle:
                        'ابدأ بإضافة أول مصروف أو دخل، أو استورد من رسائل البنك',
                  ),
                ),
              )
            else
              Card(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Column(
                    children: [
                      for (final t in recent)
                        TxnTile(
                          txn: t,
                          onTap: t.isGoalMove
                              ? null
                              : () => openTxnSheet(context, existing: t),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _NextInstallment extends StatelessWidget {
  final AppState st;
  const _NextInstallment({required this.st});

  @override
  Widget build(BuildContext context) {
    DateTime? soon;
    String? name;
    double amount = 0;
    for (final i in st.installments) {
      final nd = st.nextDueOf(i);
      if (nd != null && (soon == null || nd.date.isBefore(soon))) {
        soon = nd.date;
        name = i.name;
        amount = i.monthlyAmount;
      }
    }
    if (soon == null) return const SizedBox.shrink();
    final today = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final left = DateTime(soon.year, soon.month, soon.day).difference(today).inDays;
    final when = left < 0
        ? 'متأخر ${-left} يوم'
        : left == 0
            ? 'النهاردة'
            : left == 1
                ? 'بكرة'
                : 'بعد $left أيام';
    return Card(
      child: InkWell(
        key: const ValueKey('homeNextInst'),
        borderRadius: BorderRadius.circular(22),
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const InstallmentsScreen())),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.payments_rounded,
                  color: Color(0xFFF59E0B)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('أقرب قسط: $name',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark)),
                  Text(
                      st.hideBalance
                          ? when
                          : '$when • ${money(amount)} ${curLabel()}',
                      style: TextStyle(
                          fontSize: 12.5, color: AppColors.textMuted)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14)),
              child: const Text('عرض',
                  style: TextStyle(
                      color: AppColors.primary, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _AvailableCard extends StatelessWidget {
  final double available;
  final double spent;
  final double income;
  final bool hidden;
  final VoidCallback onToggleHidden;

  const _AvailableCard({
    required this.available,
    required this.spent,
    required this.income,
    required this.hidden,
    required this.onToggleHidden,
  });

  @override
  Widget build(BuildContext context) {
    String m(double v) => hidden ? '••••' : money(v);
    Widget mini(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                const SizedBox(height: 4),
                Text(value,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF14B8A6)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.30),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('المتاح للصرف',
              style: TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 4),
          Row(
            textDirection: TextDirection.rtl,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  m(available),
                  key: const ValueKey('availableValue'),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    color: available < 0 ? const Color(0xFFFECACA) : Colors.white,
                    fontSize: 44,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!hidden) ...[
                const SizedBox(width: 6),
                Text(curLabel(),
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 16)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          InkWell(
            key: const ValueKey('toggleHide'),
            borderRadius: BorderRadius.circular(20),
            onTap: onToggleHidden,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(
                    hidden
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: Colors.white,
                    size: 18),
                const SizedBox(width: 6),
                Text(hidden ? 'إظهار الرصيد' : 'إخفاء الرصيد',
                    style: const TextStyle(color: Colors.white, fontSize: 13)),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            mini('صرفت هذا الشهر', m(spent)),
            const SizedBox(width: 10),
            mini('دخل هذا الشهر', m(income)),
          ]),
        ],
      ),
    );
  }
}
