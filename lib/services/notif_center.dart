/// Every kind of notification the app can send. Each one has its own switch
/// in the notification settings.
enum NType {
  lowBalance('lowBalance', 'المتاح للصرف نزل تحت الحد', 'الرئيسية', true),
  expense('expense', 'صرف جديد', 'المصاريف والدخل', true),
  income('income', 'دخل جديد', 'المصاريف والدخل', true),
  unknownCat('unknownCat', 'عملية محتاجة تصنيف', 'المصاريف والدخل', true),
  ownTransfer('ownTransfer', 'تحويل بين حساباتك', 'المصاريف والدخل', true),
  intl('intl', 'حوالة دولية', 'المصاريف والدخل', true),
  unparsed('unparsed', 'رسالة بنك مش مفهومة', 'المصاريف والدخل', true),
  instWeek('instWeek', 'قسط قبل موعده', 'الأقساط والاشتراكات', true),
  instDue('instDue', 'قسط يوم الاستحقاق', 'الأقساط والاشتراكات', true),
  instLate('instLate', 'قسط متأخر', 'الأقساط والاشتراكات', true),
  instNew('instNew', 'قسط جديد من تابي/تمارا', 'الأقساط والاشتراكات', true),
  instLinked('instLinked', 'دفعة اتربطت بقسط', 'الأقساط والاشتراكات', true),
  instAsk('instAsk', 'دفعة محتاجة تحدد قسطها', 'الأقساط والاشتراكات', true),
  subDue('subDue', 'اشتراك قرّب أو موعده النهاردة', 'الأقساط والاشتراكات', true),
  goalAuto('goalAuto', 'تحويل شهري لهدف اتنفذ', 'الأهداف والادخار', true),
  goalAutoFail('goalAutoFail', 'التحويل التلقائي فشل', 'الأهداف والادخار', true),
  goalDone('goalDone', 'هدف اكتمل', 'الأهداف والادخار', true),
  goalMilestone('goalMilestone', 'وصول هدف لـ50% و75%', 'الأهداف والادخار', false),
  backupFail('backupFail', 'النسخة الاحتياطية فشلت', 'النظام', true);

  final String key;
  final String label;
  final String group;
  final bool defaultOn;
  const NType(this.key, this.label, this.group, this.defaultOn);
}

/// One entry of the in-app notification list.
class AppNotification {
  final String id;
  final String type; // NType.key
  final String title;
  final String body;
  final int ts; // epoch ms
  final bool read;
  /// Where a tap goes: home | expenses | reports | installments | goals |
  /// savings | intl | settings | notifSettings | txn:<id> | inst:<id> |
  /// txns:<ids>
  final String route;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.ts,
    this.read = false,
    this.route = 'home',
  });

  AppNotification markRead() => AppNotification(
      id: id, type: type, title: title, body: body, ts: ts, read: true, route: route);

  Map<String, Object?> toJson() => {
        'id': id,
        'type': type,
        'title': title,
        'body': body,
        'ts': ts,
        'read': read,
        'route': route,
      };

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: (j['id'] ?? '').toString(),
        type: (j['type'] ?? '').toString(),
        title: (j['title'] ?? '').toString(),
        body: (j['body'] ?? '').toString(),
        ts: (j['ts'] as num?)?.toInt() ?? 0,
        read: j['read'] == true,
        route: (j['route'] ?? 'home').toString(),
      );
}

/// Quiet hours: everything is silent (no sound, no vibration) between
/// [fromHour] and [toHour] (default 23:00 to 07:00).
bool isQuietHour(DateTime t, {int fromHour = 23, int toHour = 7}) {
  final h = t.hour;
  if (fromHour == toHour) return false;
  return fromHour > toHour ? (h >= fromHour || h < toHour) : (h >= fromHour && h < toHour);
}
