import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import 'more_screens.dart';

/// "كل فلوسي": everything the user owns - the available spending balance
/// plus every savings goal, with the grand total on top.
class AllMoneyScreen extends StatelessWidget {
  const AllMoneyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('كل فلوسي')),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final s = AppState.I;
          final total = s.totalBalance;
          final available = s.availableBalance;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF7C3AED), Color(0xFFA78BFA)],
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                  ),
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('إجمالي كل فلوسك',
                        style:
                            TextStyle(color: Colors.white70, fontSize: 14)),
                    const SizedBox(height: 6),
                    Text(
                      s.hideBalance ? '••••' : money(total),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('المتاح + أهداف الادخار',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const SectionTitle('حساب المصاريف الشهرية'),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.account_balance_wallet_rounded,
                        color: AppColors.primary, size: 22),
                  ),
                  title: Text('الرصيد المتاح',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: AppColors.textDark)),
                  subtitle: Text('اللي تصرف منه يوميا',
                      style:
                          TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  trailing: Text(
                    s.hideBalance ? '••••' : money(available),
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: AppColors.textDark),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SectionTitle(
                'أهداف الادخار',
                actionLabel: 'إدارة',
                onAction: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const GoalsScreen())),
              ),
              const SizedBox(height: 8),
              if (s.goals.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: EmptyState(
                      icon: Icons.savings_rounded,
                      title: 'مفيش أهداف لسه',
                      subtitle: 'اعمل هدف (عربية، سفر...) وحوّل له من رصيدك',
                    ),
                  ),
                )
              else
                Card(
                  child: Column(
                    children: [
                      for (final g in s.goals) ...[
                        ListTile(
                          onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                  builder: (_) => const GoalsScreen())),
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: const Color(0xFF7C3AED)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(Icons.savings_rounded,
                                color: Color(0xFF7C3AED), size: 22),
                          ),
                          title: Text(g.name,
                              style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15,
                                  color: AppColors.textDark)),
                          subtitle: Text(
                              'الهدف ${s.hideBalance ? '••••' : money(g.target)} ${curLabel()} (${(g.target <= 0 ? 0 : (s.savedOf(g.id) / g.target * 100).clamp(0, 100)).round()}%)',
                              style: TextStyle(
                                  fontSize: 12, color: AppColors.textMuted)),
                          trailing: Text(
                            s.hideBalance
                                ? '••••'
                                : money(s.savedOf(g.id)),
                            style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                                color: AppColors.textDark),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
