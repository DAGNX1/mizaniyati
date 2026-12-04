class Txn {
  final int? id;
  final String title;
  final double amount;
  final String type; // 'expense' | 'income' | 'transfer'
  final String category;
  final DateTime date;
  final String note;
  final String source; // 'manual' | 'sms'
  final String? smsKey;
  final String? goalId; // set on goal transfers (type 'goal')

  const Txn({
    this.id,
    required this.title,
    required this.amount,
    required this.type,
    required this.category,
    required this.date,
    this.note = '',
    this.source = 'manual',
    this.smsKey,
    this.goalId,
  });

  bool get isExpense => type == 'expense';
  bool get isTransfer => type == 'transfer';
  /// International transfer out: money sent abroad. It leaves the balance but
  /// is reported in its own section, not inside the living expenses.
  bool get isIntl => type == 'expense' && category == 'تحويلات';
  /// An expense that counts in expense totals, reports and summaries.
  bool get countsExpense => isExpense && !isIntl;
  // 'adjustment': manual balance correction, amount is signed.
  // 'goal': money moved between the main savings and a goal: negative = into
  // the goal (main savings goes down), positive = back to the main savings.
  // It never touches the general account.
  bool get isAdjustment => type == 'adjustment';
  bool get isGoalMove => type == 'goal' || type == 'save';
  /// 'save': money moved between the general account and the main savings
  /// (amount < 0: general -> savings, amount > 0: savings -> general).
  bool get isSave => type == 'save';

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'amount': amount,
        'type': type,
        'category': category,
        'date': date.millisecondsSinceEpoch,
        'note': note,
        'source': source,
        'sms_key': smsKey,
        'goal_id': goalId,
      };

  factory Txn.fromMap(Map<String, Object?> m) => Txn(
        id: m['id'] as int?,
        title: (m['title'] as String?) ?? '',
        amount: (m['amount'] as num?)?.toDouble() ?? 0,
        type: (m['type'] as String?) ?? 'expense',
        category: (m['category'] as String?) ?? 'أخرى',
        date: DateTime.fromMillisecondsSinceEpoch((m['date'] as int?) ?? 0),
        note: (m['note'] as String?) ?? '',
        source: (m['source'] as String?) ?? 'manual',
        smsKey: m['sms_key'] as String?,
        goalId: m['goal_id'] as String?,
      );

  Txn copyWith({
    int? id,
    String? title,
    double? amount,
    String? type,
    String? category,
    DateTime? date,
    String? note,
    String? source,
    String? smsKey,
    String? goalId,
  }) =>
      Txn(
        id: id ?? this.id,
        title: title ?? this.title,
        amount: amount ?? this.amount,
        type: type ?? this.type,
        category: category ?? this.category,
        date: date ?? this.date,
        note: note ?? this.note,
        source: source ?? this.source,
        smsKey: smsKey ?? this.smsKey,
        goalId: goalId ?? this.goalId,
      );
}

class Installment {
  final int? id;
  final String name;
  final double totalAmount;
  final double monthlyAmount;
  final int months;
  final DateTime startDate; // first of the first month
  final String keyword; // optional SMS matching keyword

  const Installment({
    this.id,
    required this.name,
    required this.totalAmount,
    required this.monthlyAmount,
    required this.months,
    required this.startDate,
    this.keyword = '',
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'total_amount': totalAmount,
        'monthly_amount': monthlyAmount,
        'months': months,
        'start_date': startDate.millisecondsSinceEpoch,
        'keyword': keyword,
      };

  factory Installment.fromMap(Map<String, Object?> m) => Installment(
        id: m['id'] as int?,
        name: (m['name'] as String?) ?? '',
        totalAmount: (m['total_amount'] as num?)?.toDouble() ?? 0,
        monthlyAmount: (m['monthly_amount'] as num?)?.toDouble() ?? 0,
        months: (m['months'] as int?) ?? 0,
        startDate: DateTime.fromMillisecondsSinceEpoch((m['start_date'] as int?) ?? 0),
        keyword: (m['keyword'] as String?) ?? '',
      );

  /// Month keys "yyyy-MM" covered by this installment plan.
  List<String> monthKeys() {
    final out = <String>[];
    for (var i = 0; i < months; i++) {
      final d = DateTime(startDate.year, startDate.month + i, 1);
      out.add(monthKeyOf(d));
    }
    return out;
  }
}

String monthKeyOf(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

class InstallmentPayment {
  final int? id;
  final int installmentId;
  final String month; // yyyy-MM
  final double amount;
  final String source; // 'manual' | 'sms'
  final String? smsKey;
  final DateTime paidAt;

  const InstallmentPayment({
    this.id,
    required this.installmentId,
    required this.month,
    required this.amount,
    this.source = 'manual',
    this.smsKey,
    required this.paidAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'installment_id': installmentId,
        'month': month,
        'amount': amount,
        'source': source,
        'sms_key': smsKey,
        'paid_at': paidAt.millisecondsSinceEpoch,
      };

  factory InstallmentPayment.fromMap(Map<String, Object?> m) =>
      InstallmentPayment(
        id: m['id'] as int?,
        installmentId: (m['installment_id'] as int?) ?? 0,
        month: (m['month'] as String?) ?? '',
        amount: (m['amount'] as num?)?.toDouble() ?? 0,
        source: (m['source'] as String?) ?? 'manual',
        smsKey: m['sms_key'] as String?,
        paidAt: DateTime.fromMillisecondsSinceEpoch((m['paid_at'] as int?) ?? 0),
      );
}

/// Domestic person-to-person transfers (international ones stay 'تحويلات').
const kDomesticTransfer = 'تحويلات داخلية';

const kExpenseCategories = [
  'بنزين',
  'مطاعم وكافيهات',
  'بقالة',
  'مواصلات',
  'تسوق',
  'فواتير',
  'سكن',
  'صحة',
  'ترفيه',
  'تعليم',
  'أقساط',
  kDomesticTransfer,
  'عائلة وأصحاب',
  'تحويلات',
  'نقد',
  'رسوم',
  'أخرى',
];

const kTransferCategories = ['بين حساباتي'];

const kIncomeCategories = [
  'راتب',
  'حوالة',
  'استرجاع',
  'مكافأة',
  'أخرى',
];
