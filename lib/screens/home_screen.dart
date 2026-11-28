import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import 'add_txn_sheet.dart';
import 'all_money_screen.dart';
import 'more_screens.dart';

class HomeScreen extends StatelessWidget {
  final void Function(int tab) onNavigate;

  const HomeScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final now = DateTime.now();
        final (income, expense) = AppState.I.monthSummary(now.year, now.month);
        final recent = AppState.I.txns.take(8).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(
              '${now.day} ${monthName(now.month)} ${now.year}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            if (AppState.I.pending.isNotEmpty || AppState.I.payAsk.isNotEmpty) ...[
              InkWell(
                onTap: () => onNavigate(4),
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
                      child: Text(
                          '${AppState.I.pending.length + AppState.I.payAsk.length} عملية محتاجة ردك (تصنيف أو كاش/قسط). دوس علشان تختار.',
                          style: TextStyle(color: AppColors.textDark)),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _BalanceCard(
              balance: AppState.I.availableBalance,
              income: income,
              expense: expense,
              month: monthName(now.month),
              hidden: AppState.I.hideBalance,
              onToggleHidden: () =>
                  AppState.I.setHideBalance(!AppState.I.hideBalance),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                _QuickAction(
                  icon: Icons.arrow_upward_rounded,
                  label: 'مصروف',
                  color: AppColors.expense,
                  onTap: () =>
                      openTxnSheet(context, prefillType: 'expense'),
                ),
                const SizedBox(width: 10),
                _QuickAction(
                  icon: Icons.arrow_downward_rounded,
                  label: 'دخل',
                  color: AppColors.income,
                  onTap: () => openTxnSheet(context, prefillType: 'income'),
                ),
                const SizedBox(width: 10),
                _QuickAction(
                  icon: Icons.sms_rounded,
                  label: 'الرسائل',
                  color: AppColors.primary,
                  onTap: () => onNavigate(4),
                ),
                const SizedBox(width: 10),
                _QuickAction(
                  icon: Icons.account_balance_wallet_rounded,
                  label: 'كل فلوسي',
                  color: const Color(0xFF7C3AED),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const AllMoneyScreen())),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const InsightsSection(),
            const WeeklyCard(),
            const SizedBox(height: 24),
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
                          onTap: (t.isAdjustment || t.isGoalMove)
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

class _BalanceCard extends StatelessWidget {
  final double balance;
  final double income;
  final double expense;
  final String month;
  final bool hidden;
  final VoidCallback onToggleHidden;

  const _BalanceCard({
    required this.balance,
    required this.income,
    required this.expense,
    required this.month,
    required this.hidden,
    required this.onToggleHidden,
  });

  @override
  Widget build(BuildContext context) {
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
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('الرصيد المتاح',
              style: TextStyle(color: Colors.white70, fontSize: 14)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Row(
                  textDirection: TextDirection.rtl,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        hidden ? '••••' : money(balance),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 36,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (!hidden) ...[
                      const SizedBox(width: 6),
                      Text(
                        curLabel(),
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 16),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: onToggleHidden,
                icon: Icon(
                  hidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _MiniStat(
                    icon: Icons.arrow_downward_rounded,
                    label: 'دخل $month',
                    value: hidden ? '••••' : money(income),
                    color: const Color(0xFFBBF7D0),
                  ),
                ),
                Container(
                    width: 1,
                    height: 34,
                    color: Colors.white.withValues(alpha: 0.25)),
                Expanded(
                  child: _MiniStat(
                    icon: Icons.arrow_upward_rounded,
                    label: 'مصروف $month',
                    value: hidden ? '••••' : money(expense),
                    color: const Color(0xFFFECACA),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _MiniStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
            Text(value,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                const SizedBox(height: 8),
                Text(label,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
