import 'package:flutter/material.dart';

import '../services/notif_center.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'notif_settings_screen.dart';

IconData iconForType(String key) {
  switch (key) {
    case 'lowBalance':
      return Icons.warning_amber_rounded;
    case 'expense':
      return Icons.arrow_upward_rounded;
    case 'income':
      return Icons.arrow_downward_rounded;
    case 'unknownCat':
      return Icons.help_outline_rounded;
    case 'ownTransfer':
      return Icons.swap_horiz_rounded;
    case 'intl':
      return Icons.flight_takeoff_rounded;
    case 'unparsed':
      return Icons.sms_failed_outlined;
    case 'instWeek':
    case 'instDue':
    case 'instLate':
    case 'instNew':
    case 'instLinked':
    case 'instAsk':
    case 'subDue':
      return Icons.payments_outlined;
    case 'goalAuto':
    case 'goalAutoFail':
    case 'goalDone':
    case 'goalMilestone':
      return Icons.flag_rounded;
    case 'backupFail':
      return Icons.backup_outlined;
  }
  return Icons.notifications_none_rounded;
}

Color colorForType(String key) {
  switch (key) {
    case 'lowBalance':
    case 'instLate':
    case 'goalAutoFail':
    case 'backupFail':
      return AppColors.expense;
    case 'income':
    case 'goalDone':
    case 'goalAuto':
      return AppColors.income;
    default:
      return AppColors.primary;
  }
}

String _filterOf(String key) {
  if (key.startsWith('inst') || key == 'subDue') return 'inst';
  if (key.startsWith('goal')) return 'goal';
  if (key == 'backupFail') return 'sys';
  return 'txn';
}

/// The in-app list of every notification that was sent.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _f = 'all';

  static const _filters = {
    'all': 'الكل',
    'txn': 'عمليات',
    'inst': 'أقساط',
    'goal': 'أهداف',
    'sys': 'النظام',
  };

  String _time(int ts) {
    final d = DateTime.fromMillisecondsSinceEpoch(ts);
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour >= 12 ? 'م' : 'ص'}';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        final list = [
          for (final n in s.notifs)
            if (_f == 'all' || _filterOf(n.type) == _f) n
        ];
        final children = <Widget>[];
        String? lastDay;
        for (final n in list) {
          final d = DateTime.fromMillisecondsSinceEpoch(n.ts);
          final day = dayLabel(d);
          if (day != lastDay) {
            lastDay = day;
            children.add(Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              child: Text(day,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textMuted)),
            ));
          }
          children.add(_tile(context, n));
        }
        return Scaffold(
          appBar: AppBar(
            title: const Text('الإشعارات'),
            actions: [
              IconButton(
                tooltip: 'إعدادات الإشعارات',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const NotifSettingsScreen())),
              ),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'read') await s.markAllNotifsRead();
                  if (v == 'clear') await s.clearNotifs();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'read', child: Text('اعتبر الكل مقروء')),
                  PopupMenuItem(value: 'clear', child: Text('امسح الكل')),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final e in _filters.entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        child: ChoiceChip(
                          label: Text(e.value),
                          selected: _f == e.key,
                          onSelected: (_) => setState(() => _f = e.key),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: list.isEmpty
                    ? Center(
                        child: Text('مفيش إشعارات',
                            style: TextStyle(color: AppColors.textMuted)))
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                        children: children),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _tile(BuildContext context, AppNotification n) {
    final c = colorForType(n.type);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          AppState.I.markNotifRead(n.id); // saved in the background
          Navigator.of(context).pop();
          AppState.I.routeRequest.value = n.route;
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                    color: c.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14)),
                child: Icon(iconForType(n.type), color: c, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(n.title,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: n.read ? FontWeight.w600 : FontWeight.w800,
                            color: AppColors.textDark)),
                    if (n.body.isNotEmpty)
                      Text(n.body,
                          style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_time(n.ts),
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                  const SizedBox(height: 6),
                  if (!n.read)
                    Container(
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(
                            color: AppColors.expense, shape: BoxShape.circle)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
