import 'package:intl/intl.dart';

final _moneyFmt = NumberFormat('#,##0.##', 'en');

String money(double v) => _moneyFmt.format(v);

const kArabicMonths = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

String monthName(int month) => kArabicMonths[month - 1];

String monthLabel(DateTime d) => '${monthName(d.month)} ${d.year}';

String monthKeyLabel(String key) {
  final parts = key.split('-');
  final y = int.tryParse(parts[0]) ?? 0;
  final m = int.tryParse(parts.length > 1 ? parts[1] : '1') ?? 1;
  return '${monthName(m)} $y';
}

String dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  if (day == today) return 'اليوم';
  if (day == today.subtract(const Duration(days: 1))) return 'أمس';
  return '${d.day} ${monthName(d.month)} ${d.year}';
}

String timeLabel(DateTime d) {
  final h = d.hour.toString().padLeft(2, '0');
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

String changeLabel(double current, double previous) {
  if (previous <= 0) {
    return current > 0 ? 'مقارنة جديدة' : 'زي الفترة اللي فاتت';
  }
  final diff = (current - previous) / previous * 100;
  final abs = diff.abs();
  final pct = abs >= 10 ? abs.toStringAsFixed(0) : abs.toStringAsFixed(1);
  if (abs < 0.5) return 'زي الفترة اللي فاتت';
  return diff > 0 ? 'أعلى بـ $pct%' : 'أقل بـ $pct%';
}

String greetingFor(DateTime now, String name) {
  final h = now.hour;
  final n = name.trim();
  final who = n.isEmpty ? '' : ' $n';
  if (h >= 5 && h < 12) return 'صباح الخير$who';
  if (h >= 12 && h < 17) return 'مرحبا$who';
  return 'مساء الخير$who';
}

String _curLabel = 'ر.س';
String curLabel() => _curLabel;
void setCurrencyLabel(String l) => _curLabel = l;
