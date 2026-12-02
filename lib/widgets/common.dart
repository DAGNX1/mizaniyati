import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import '../utils.dart';

IconData categoryIcon(String category) {
  switch (category) {
    case 'بنزين':
      return Icons.local_gas_station_rounded;
    case 'مطاعم وكافيهات':
    case 'أكل وشرب':
      return Icons.restaurant_rounded;
    case 'بقالة':
      return Icons.shopping_cart_rounded;
    case 'تحويلات داخلية':
    case 'دفع لأشخاص':
      return Icons.send_rounded;
    case 'عائلة وأصحاب':
      return Icons.groups_rounded;
    case 'تحويلات':
    case 'تحويلات دولية':
      return Icons.public_rounded;
    case 'بين حساباتي':
      return Icons.sync_alt_rounded;
    case 'نقد':
      return Icons.atm_rounded;
    case 'رسوم':
      return Icons.receipt_rounded;
    case 'استرجاع':
      return Icons.undo_rounded;
    case 'X_UNUSED':
      return Icons.restaurant_rounded;
    case 'مواصلات':
      return Icons.directions_car_rounded;
    case 'تسوق':
      return Icons.shopping_bag_rounded;
    case 'فواتير':
      return Icons.receipt_long_rounded;
    case 'سكن':
      return Icons.home_rounded;
    case 'صحة':
      return Icons.favorite_rounded;
    case 'ترفيه':
      return Icons.sports_esports_rounded;
    case 'تعليم':
      return Icons.school_rounded;
    case 'أقساط':
      return Icons.payments_rounded;
    case 'تعديل الرصيد':
      return Icons.tune_rounded;
    case 'ادخار':
      return Icons.savings_rounded;
    case 'راتب':
      return Icons.work_rounded;
    case 'حوالة':
      return Icons.swap_horiz_rounded;
    case 'مكافأة':
      return Icons.card_giftcard_rounded;
    default:
      return Icons.category_rounded;
  }
}

Color categoryColor(String category) {
  const palette = [
    Color(0xFF0F766E),
    Color(0xFF7C3AED),
    Color(0xFFDB2777),
    Color(0xFFEA580C),
    Color(0xFF2563EB),
    Color(0xFF65A30D),
    Color(0xFF0891B2),
    Color(0xFFCA8A04),
  ];
  final idx = category.codeUnits.fold<int>(0, (a, b) => a + b) % palette.length;
  return palette[idx];
}

class TxnTile extends StatelessWidget {
  final Txn txn;
  final VoidCallback? onTap;

  const TxnTile({super.key, required this.txn, this.onTap});

  @override
  Widget build(BuildContext context) {
    final special = txn.isAdjustment || txn.isGoalMove;
    final color = txn.isTransfer || txn.isAdjustment
        ? AppColors.textMuted
        : (txn.isGoalMove
            ? AppColors.primary
            : (txn.isExpense ? AppColors.expense : AppColors.income));
    final sign = txn.isTransfer
        ? ''
        : (special
            ? (txn.amount < 0 ? '-' : '+')
            : (txn.isExpense ? '-' : '+'));
    final shown = special ? txn.amount.abs() : txn.amount;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: categoryColor(txn.category).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(categoryIcon(txn.category),
                  color: categoryColor(txn.category), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    txn.title.isEmpty ? txn.category : txn.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: AppColors.textDark),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${txn.category} • ${dayLabel(txn.date)}',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                if (txn.isTransfer) ...[
                  Icon(Icons.sync_alt_rounded, size: 15, color: color),
                  const SizedBox(width: 4),
                ] else
                  Text(
                    '$sign ',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: color,
                    ),
                  ),
                Text(
                  money(shown),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: color,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textDark)),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13, color: AppColors.textMuted, height: 1.6)),
            ],
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionTitle(this.text, {super.key, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(text,
            style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark)),
        if (actionLabel != null)
          GestureDetector(
            onTap: onAction,
            child: Text(actionLabel!,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary)),
          ),
      ],
    );
  }
}
