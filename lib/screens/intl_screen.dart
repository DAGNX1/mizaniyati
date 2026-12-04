import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import 'add_txn_sheet.dart';

/// International transfers: kept out of the expense totals, listed here.
class IntlScreen extends StatelessWidget {
  const IntlScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الحوالات الدولية')),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final list = AppState.I.txns.where((t) => t.isIntl).toList();
          final now = DateTime.now();
          final month = AppState.I.intlTotal(
              DateTime(now.year, now.month, 1),
              DateTime(now.year, now.month + 1, 1));
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.flight_takeoff_rounded,
              title: 'مفيش حوالات دولية',
              subtitle: 'الحوالات اللي بتبعتها بره بتظهر هنا، مش بتتحسب في المصاريف، وبتتخصم من الادخار الرئيسي',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('حوّلت بره الشهر ده',
                          style: TextStyle(
                              fontSize: 13, color: AppColors.textMuted)),
                      const SizedBox(height: 4),
                      Text('${money(month)} ${curLabel()}',
                          style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark)),
                      const SizedBox(height: 6),
                      Text('مش محسوبة في المصاريف والتقارير • بتتخصم من الادخار الرئيسي',
                          style: TextStyle(
                              fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Column(
                    children: [
                      for (final t in list)
                        TxnTile(
                            txn: t,
                            onTap: () => openTxnSheet(context, existing: t)),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
