import 'package:flutter/material.dart';

import '../services/installment_schedule.dart' show dayMonth;
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import 'add_txn_sheet.dart';
import 'installments_screen.dart';
import 'intl_screen.dart';
import 'more_screens.dart';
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
        final recent = st.txns.take(8).toList();
        final monthStart = DateTime(now.year, now.month, 1);
        final nextMonth = DateTime(now.year, now.month + 1, 1);
        final intl = st.intlTotal(monthStart, nextMonth);
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 90),
          children: [
            Text(
              '${now.day} ${monthName(now.month)} ${now.year}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            if (st.pending.isNotEmpty || st.payAsk.isNotEmpty) ...[
              InkWell(
                onTap: () => openSmsScreen(context),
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
                          '${st.pending.length + st.payAsk.length} عملية محتاجة ردك (تصنيف أو كاش/قسط). دوس علشان تختار.',
                          style: TextStyle(color: AppColors.textDark)),
                    ),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
            ],
            _AvailableCard(
              available: st.availableToSpend,
              total: st.totalBalance,
              goals: st.goalsTotal,
              reserved: st.reservedTotal,
              daysLeft: DateTime(now.year, now.month + 1, 0).day - now.day + 1,
              hidden: st.hideBalance,
              onToggleHidden: () => st.setHideBalance(!st.hideBalance),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _ReservedCard.installments(st, context)),
                const SizedBox(width: 10),
                Expanded(child: _ReservedCard.goals(st, context)),
              ],
            ),
            if (intl > 0) ...[
              const SizedBox(height: 10),
              Card(
                child: ListTile(
                  dense: true,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const IntlScreen())),
                  leading: Icon(Icons.flight_takeoff_rounded,
                      size: 20, color: AppColors.textMuted),
                  title: Text('حوّلت للخارج الشهر ده',
                      style:
                          TextStyle(fontSize: 13, color: AppColors.textMuted)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${money(intl)} ${curLabel()}',
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark)),
                      Icon(Icons.chevron_left_rounded,
                          color: AppColors.textMuted),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                _QuickAction(
                  icon: Icons.arrow_upward_rounded,
                  label: 'مصروف',
                  color: AppColors.expense,
                  onTap: () => openTxnSheet(context, prefillType: 'expense'),
                ),
                const SizedBox(width: 10),
                _QuickAction(
                  icon: Icons.arrow_downward_rounded,
                  label: 'دخل',
                  color: AppColors.income,
                  onTap: () => openTxnSheet(context, prefillType: 'income'),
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


class _AvailableCard extends StatelessWidget {
  final double available;
  final double total;
  final double goals;
  final double reserved;
  final int daysLeft;
  final bool hidden;
  final VoidCallback onToggleHidden;

  const _AvailableCard({
    required this.available,
    required this.total,
    required this.goals,
    required this.reserved,
    required this.daysLeft,
    required this.hidden,
    required this.onToggleHidden,
  });

  @override
  Widget build(BuildContext context) {
    final perDay = daysLeft > 0 && available > 0 ? available / daysLeft : 0.0;
    String m(double v) => hidden ? '••••' : money(v);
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
          Row(
            children: [
              const Expanded(
                child: Text('المتاح لك تصرفه',
                    style: TextStyle(color: Colors.white70, fontSize: 14)),
              ),
              InkWell(
                onTap: onToggleHidden,
                child: Icon(
                  hidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: Colors.white70,
                  size: 22,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            textDirection: TextDirection.rtl,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  m(available),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Colors.white,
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
          const SizedBox(height: 8),
          Text(
            'رصيدك ${m(total)} − أهدافك ${m(goals)} − أقساط الشهر ${m(reserved)}',
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          if (!hidden && perDay > 0) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'تقدر تصرف حوالي ${money(perDay)} ${curLabel()} في اليوم لحد آخر الشهر',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A small card for money that is set aside.
class _ReservedCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String sub;
  final double? progress;
  final VoidCallback onTap;

  const _ReservedCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.sub,
    required this.onTap,
    this.progress,
  });

  factory _ReservedCard.installments(AppState st, BuildContext context) {
    final inst = st.reservedForInstallments();
    final subs = st.reservedForSubs();
    DateTime? soon;
    String? name;
    for (final i in st.installments) {
      final nd = st.nextDueOf(i);
      if (nd != null &&
          (soon == null || nd.date.isBefore(soon))) {
        soon = nd.date;
        name = i.name;
      }
    }
    return _ReservedCard(
      icon: Icons.payments_rounded,
      color: const Color(0xFFF59E0B),
      label: subs > 0 ? 'محجوز للأقساط والاشتراكات' : 'محجوز للأقساط',
      value: st.hideBalance ? '••••' : money(inst + subs),
      sub: soon == null ? 'مفيش أقساط' : '$name • ${dayMonth(soon)}',
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const InstallmentsScreen())),
    );
  }

  factory _ReservedCard.goals(AppState st, BuildContext context) {
    var target = 0.0;
    for (final g in st.goals) {
      target += g.target;
    }
    return _ReservedCard(
      icon: Icons.flag_rounded,
      color: const Color(0xFF8B5CF6),
      label: 'في الأهداف',
      value: st.hideBalance ? '••••' : money(st.goalsTotal),
      sub: st.goals.isEmpty
          ? 'ضيف هدف'
          : st.goals.map((g) => g.name).take(2).join(' • '),
      progress: target <= 0 ? 0 : (st.goalsTotal / target).clamp(0.0, 1.0),
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const GoalsScreen())),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 12, color: AppColors.textMuted)),
                ),
              ]),
              const SizedBox(height: 6),
              Row(
                textDirection: TextDirection.rtl,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    child: Text(value,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark)),
                  ),
                  const SizedBox(width: 4),
                  Text(curLabel(),
                      style:
                          TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
              const SizedBox(height: 4),
              Text(sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
              if (progress != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    color: color,
                    backgroundColor: AppColors.track,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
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
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 6),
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
