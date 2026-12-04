import 'package:flutter/material.dart';

import '../screens/analytics_screen.dart';
import '../screens/installments_screen.dart';
import '../screens/intl_screen.dart';
import '../screens/more_screens.dart';
import '../screens/notifications_screen.dart';
import '../screens/settings_screen.dart';
import '../state/app_state.dart';
import '../theme.dart';

/// The side menu: everything that is not used every day.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  void _open(BuildContext c, Widget w) {
    Navigator.of(c).pop();
    Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    Widget item(IconData icon, String title, Widget page, {String? sub}) =>
        ListTile(
          leading: Icon(icon, color: AppColors.textMuted),
          title: Text(title,
              style: TextStyle(
                  fontWeight: FontWeight.w600, color: AppColors.textDark)),
          trailing: sub == null
              ? null
              : Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(sub,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.primary)),
                ),
          onTap: () => _open(context, page),
        );
    return Drawer(
      backgroundColor: AppColors.card,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ميزانيتي',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark)),
                  Text(s.userName,
                      style:
                          TextStyle(fontSize: 13, color: AppColors.textMuted)),
                ],
              ),
            ),
            Divider(height: 1, color: AppColors.line),
            const SizedBox(height: 8),
            item(Icons.payments_outlined, 'الأقساط', const InstallmentsScreen(),
                sub: '+ الاشتراكات'),
            item(Icons.flag_outlined, 'الادخار والأهداف', const GoalsScreen()),
            item(Icons.insights_rounded, 'التحليل', const AnalyticsScreen()),
            item(Icons.flight_takeoff_rounded, 'الحوالات الدولية',
                const IntlScreen()),
            item(Icons.notifications_none_rounded, 'الإشعارات',
                const NotificationsScreen()),
            item(Icons.settings_outlined, 'الإعدادات',
                const SettingsScreen()),
          ],
        ),
      ),
    );
  }
}
