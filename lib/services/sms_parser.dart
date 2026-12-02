import 'sms_service.dart';

/// Kinds follow the standard transaction terms banks in Saudi Arabia use in
/// their SMS notices (SAMA unified notification terms).
enum SmsKind {
  purchase,
  authorization,
  refund,
  transferOut,
  transferIn,
  salary,
  deposit,
  withdrawal,
  bill,
  loanInstallment,
  fee,
}

String kindLabel(SmsKind k) {
  switch (k) {
    case SmsKind.purchase:
      return 'شراء';
    case SmsKind.authorization:
      return 'تفويض';
    case SmsKind.refund:
      return 'استرجاع';
    case SmsKind.transferOut:
      return 'حوالة صادرة';
    case SmsKind.transferIn:
      return 'حوالة واردة';
    case SmsKind.salary:
      return 'راتب';
    case SmsKind.deposit:
      return 'إيداع';
    case SmsKind.withdrawal:
      return 'سحب';
    case SmsKind.bill:
      return 'سداد فاتورة';
    case SmsKind.loanInstallment:
      return 'قسط';
    case SmsKind.fee:
      return 'رسوم';
  }
}

class ParsedSms {
  final SmsMessage sms;
  final double? amount;
  final bool? isExpense;
  final String? merchant;
  final SmsKind? kind;
  final String? category; // suggested by keywords, null when unknown
  final String? card;
  final bool international;
  final String? fromName;
  final String? toName;

  const ParsedSms({
    required this.sms,
    this.amount,
    this.isExpense,
    this.merchant,
    this.kind,
    this.category,
    this.card,
    this.international = false,
    this.fromName,
    this.toName,
  });

  bool get isFinancial =>
      kind != null && amount != null && amount! > 0 && isExpense != null;

  /// A merchant purchase whose category the app could not work out.
  bool get needsCategory =>
      isFinancial && isExpense == true && category == null;
}

String normalizeText(String s) {
  const ar = '٠١٢٣٤٥٦٧٨٩';
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final r in s.runes) {
    final c = String.fromCharCode(r);
    final i = ar.indexOf(c);
    final j = fa.indexOf(c);
    if (i >= 0) {
      b.write(i);
    } else if (j >= 0) {
      b.write(j);
    } else if (r == 0x061C ||
        r == 0x200E ||
        r == 0x200F ||
        (r >= 0x202A && r <= 0x202E) ||
        (r >= 0x2066 && r <= 0x2069)) {
      // direction marks: dropped
    } else if (r == 0x066B) {
      b.write('.');
    } else if (r == 0x066C) {
      b.write(',');
    } else {
      b.write(c);
    }
  }
  return b.toString().replaceAll('\r', '');
}

/// Key used to remember a merchant -> category choice.
String merchantKey(String m) => m
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

const _kCategoryRules = <(String, List<String>)>[
  ('أقساط', ['tabby', 'تابي', 'tamara', 'تمارا', 'قسط', 'instal']),
  ('بنزين', [
    'aramco', 'أرامكو', 'ارامكو', 'petrol', 'sasco', 'ساسكو', 'adnoc',
    'naft', 'نفط', 'بنزين', 'وقود', 'aldrees', 'الدريس', 'wafi', 'وافي',
    'petromin', 'بترومين', 'fuel', 'gas station',
  ]),
  ('مواصلات', [
    'jeeny', 'جيني', 'uber', 'careem', 'كريم', 'bolt', 'ubar', 'taxi',
    'تاكسي', 'metro', 'مترو', 'saptco', 'سابتكو', 'parking', 'مواقف',
    'airlines', 'طيران', 'flynas', 'saudia', 'riyadh air', 'lyft',
    'darb', 'car wash', 'مغسلة',
  ]),
  ('بقالة', [
    'panda', 'بنده', 'danube', 'دانوب', 'tamimi', 'التميمي', 'othaim',
    'العثيم', 'lulu', 'لولو', 'carrefour', 'كارفور', 'hyper', 'هايبر',
    'supermarket', 'سوبر', 'بقالة', 'grocery', 'market', 'ماركت', 'suppl',
    'farm', 'مزرعة', 'mart', 'خضار', 'فواكه', 'tayyib', 'طيبة',
  ]),
  ('مطاعم وكافيهات', [
    'restaurant', 'مطعم', 'cafe', 'café', 'كافيه', 'كافي', 'coffee', 'قهوة',
    'starbucks', 'ستاربكس', 'mcdonald', 'ماكدونالدز', 'kfc', 'burger',
    'برجر', 'albaik', 'البيك', 'hungerstation', 'هنقرستيشن', 'jahez',
    'جاهز', 'keeta', 'كيتا', 'toyou', 'mrsool', 'مرسول', 'shawarma',
    'شاورما', 'bakery', 'مخبز', 'pizza', 'بيتزا', 'dunkin', 'tim hortons',
    'kudu', 'كودو', 'herfy', 'هرفي', 'baskin', 'domino', 'subway', 'juice',
    'عصير', 'sweets', 'حلويات', 'dessert', 'ice cream', 'bistro', 'grill',
    'مشويات', 'kitchen', 'مطبخ', 'food', 'eats',
  ]),
  ('صحة', [
    'pharmacy', 'صيدلية', 'nahdi', 'النهدي', 'dawaa', 'الدواء', 'hospital',
    'مستشفى', 'clinic', 'عيادة', 'dental', 'medical', 'مستوصف', 'مختبر',
  ]),
  ('فواتير', [
    'stc', 'mobily', 'موبايلي', 'zain', 'زين', 'electric', 'الكهرباء',
    'water', 'المياه', 'sadad', 'سداد', 'فاتورة', 'bill', 'salam', 'سلام',
    'virgin', 'فيرجن', 'اتصالات', 'telecom',
  ]),
  ('ترفيه', [
    'netflix', 'spotify', 'shahid', 'شاهد', 'playstation', 'steam',
    'apple.com', 'google play', 'youtube', 'cinema', 'سينما', 'vox', 'amc',
    'boulevard', 'بوليفارد', 'game', 'anghami', 'أنغامي', 'osn', 'disney',
    'gym', 'نادي',
  ]),
  ('تعليم', [
    'school', 'مدرسة', 'university', 'جامعة', 'udemy', 'coursera', 'course',
    'دورة', 'academy', 'أكاديمية', 'مكتبة', 'bookstore', 'kindle',
  ]),
  ('سكن', ['rent', 'إيجار', 'ايجار', 'ejar', 'furniture', 'أثاث']),
  ('تسوق', [
    'amazon', 'أمازون', 'noon', 'نون', 'namshi', 'shein', 'ikea', 'إيكيا',
    'extra', 'إكسترا', 'jarir', 'جرير', 'zara', 'h&m', 'centrepoint',
    'سنتربوينت', 'max', 'ماكس', 'store', 'متجر', 'mall', 'مول', 'fashion',
    'salla', 'سلة', 'aliexpress', 'temu', 'perfume', 'عطور', 'optic',
    'نظارات', 'mobile', 'جوال', 'electronics', 'الكترونيات', 'shop',
  ]),
];

String? suggestCategory(String text) {
  final t = text.toLowerCase();
  for (final (cat, words) in _kCategoryRules) {
    for (final w in words) {
      if (t.contains(w)) return cat;
    }
  }
  return null;
}

const _numPat = r'(\d{1,3}(?:,\d{3})+(?:\.\d+)?|\d+(?:\.\d+)?)';

/// Currencies the app can work in: code -> (Arabic label, SMS patterns).
const kCurrencies = <String, (String, String)>{
  'SAR': ('ر.س', r'SAR|SR|ر\s?\.?\s?س|ريال(?:\s+سعودي)?'),
  'EGP': ('ج.م', r'EGP|L\.?E|ج\s?\.?\s?م|جنيه(?:\s+مصري)?'),
  'USD': ('\$', r'USD|US\$|\$|دولار(?:\s+أمريكي)?'),
  'AED': ('د.إ', r'AED|د\s?\.?\s?إ|درهم(?:\s+إماراتي)?'),
  'KWD': ('د.ك', r'KWD|KD|د\s?\.?\s?ك|دينار(?:\s+كويتي)?'),
  'QAR': ('ر.ق', r'QAR|QR|ر\s?\.?\s?ق|ريال\s+قطري'),
};

String currencyLabel(String code) => kCurrencies[code]?.$1 ?? code;

final _curRegs = <String, List<RegExp>>{
  for (final e in kCurrencies.entries)
    e.key: [
      RegExp('(?<![A-Za-z])(?:${e.value.$2})(?![A-Za-z])\\s*:?\\s*$_numPat',
          caseSensitive: false),
      RegExp('$_numPat\\s*(?:${e.value.$2})(?![A-Za-z])',
          caseSensitive: false),
    ],
};
final _kwFirst =
    RegExp('(?:مبلغ|amount)\\s*:?\\s*$_numPat', caseSensitive: false);

double? _num(String? raw) {
  if (raw == null) return null;
  final v = double.tryParse(raw.replaceAll(',', ''));
  if (v == null || v <= 0) return null;
  return v;
}

/// Amount and the currency code it is written in (null code = no currency
/// mark, assumed to be the user's currency).
(double?, String?) _extractAmount(String text) {
  // Drop "balance" parts so they are never mistaken for the amount.
  final cleaned = text
      .split('\n')
      .map((l) => l.replaceAll(
          RegExp(r'(?:الرصيد|رصيد|balance|المتاح|available).*',
              caseSensitive: false),
          ''))
      .join('\n');
  Match? best;
  String? bestCode;
  for (final e in _curRegs.entries) {
    for (final re in e.value) {
      final m = re.firstMatch(cleaned);
      if (m != null && (best == null || m.start < best.start)) {
        best = m;
        bestCode = e.key;
      }
    }
  }
  if (best != null) return (_num(best.group(1)), bestCode);
  return (_num(_kwFirst.firstMatch(cleaned)?.group(1)), null);
}

bool _has(String t, List<String> words) => words.any(t.contains);

String _cleanName(String s) {
  var v = s
      .replaceAll(RegExp(r'\d{3,5};'), '')
      .replaceAll(RegExp(r'\s+في\s*:.*$'), '')
      .replaceAll(RegExp(r'\d{1,4}[/\-.]\d{1,2}[/\-.]\d{1,4}.*$'), '')
      .replaceAll(RegExp('[\u0640]'), '')
      .trim();
  v = v.replaceAll(RegExp(r'^[:\-\s]+'), '').trim();
  if (v.length > 40) v = v.substring(0, 40).trim();
  return v;
}

String? _firstLine(String text, List<String> patterns) {
  for (final p in patterns) {
    final m = RegExp(p, caseSensitive: false, multiLine: true).firstMatch(text);
    if (m != null) {
      final v = _cleanName(m.group(1) ?? '');
      if (v.isNotEmpty && RegExp(r'[A-Za-z\u0600-\u06FF]').hasMatch(v)) {
        return v;
      }
    }
  }
  return null;
}

final _noiseLine = RegExp(
    r'^(?:شراء|استرجاع|تفويض|عبر|بطاقة|مدى|مبلغ|المبلغ|بـ|من\s*\d|من:|في:|الرصيد|رصيد|pos|sar|sr|amount|card|date|balance|الى|إلى)',
    caseSensitive: false);

/// Last-resort merchant name: the first line that is not an amount, date,
/// card, account or label line.
String? _guessMerchantLine(String text) {
  for (final raw in text.split('\n')) {
    var l = raw.trim();
    if (l.isEmpty) continue;
    if (_noiseLine.hasMatch(l)) continue;
    if (RegExp(r'^\W*\d').hasMatch(l) && !RegExp(r'[A-Za-z\u0600-\u06FF]{3}').hasMatch(l)) continue;
    if (RegExp(r'\d{1,4}[/\-.]\d{1,2}[/\-.]\d{1,4}').hasMatch(l) &&
        !RegExp(r'[A-Za-z\u0600-\u06FF]{4}').hasMatch(l.replaceAll(RegExp(r'\d{1,4}[/\-.]\d{1,2}[/\-.]\d{1,4}'), ''))) {
      continue;
    }
    l = l.replaceFirst(RegExp(r'^(?:لـ|لدى|ل)\s*:?\s*'), '');
    final v = _cleanName(l);
    if (v.length >= 2 && RegExp(r'[A-Za-z\u0600-\u06FF]{2}').hasMatch(v)) {
      return v;
    }
  }
  return null;
}

/// Parses one bank SMS. Non-financial messages (OTP, promos, balance
/// notices, chat) come back with isFinancial == false.
ParsedSms parseSms(SmsMessage sms, [String currency = 'SAR']) {
  final text = normalizeText(sms.body);
  final lower = text.toLowerCase();
  ParsedSms notFinancial() => ParsedSms(sms: sms);

  // One-time codes and security messages are never transactions.
  if (_has(lower, [
    'رمز مؤقت', 'رمز التحقق', 'رمز التفعيل', 'كلمة المرور', 'كلمة السر',
    'otp', 'one time', 'one-time', 'verification code', 'passcode',
    'do not share', 'لا تشارك',
  ])) {
    return notFinancial();
  }
  // "Adding money to a wallet" notice: the card purchase message is the record.
  if (isWalletTopUpNotice(text)) return notFinancial();
  final txnWords = _has(text, [
        'بطاقة', 'مدى', 'حوالة', 'شراء', 'سحب', 'إيداع', 'ايداع', 'تفويض',
        'خصم', 'سداد', 'تحويل', 'استرجاع', 'راتب',
      ]) ||
      _has(lower, ['purchase', 'debit', 'credit', 'withdraw', 'pos']);
  if (!txnWords) return notFinancial();
  // Promos: percent signs / offer words without card or transfer wording.
  if (_has(lower, ['عرض', 'كود', 'promo', 'خصم حتى', 'discount', 'اشترك الآن']) &&
      text.contains('%') &&
      !_has(text, ['بطاقة:', 'عبر', 'حوالة'])) {
    return notFinancial();
  }

  final (amount, curCode) = _extractAmount(text);
  if (amount == null) return notFinancial();
  // Only the chosen currency is read; other currencies are ignored.
  if (curCode != null && curCode != currency) return notFinancial();

  SmsKind? kind;
  bool? isExpense;
  if (_has(lower,
      ['استرجاع', 'استرداد', 'refund', 'مرتجع', 'عكسية', 'reverse'])) {
    kind = SmsKind.refund;
    isExpense = false;
  } else if (_has(lower, ['قسط', 'instalment', 'installment'])) {
    kind = SmsKind.loanInstallment;
    isExpense = true;
  } else if (_has(lower, ['سداد', 'sadad', 'bill payment', 'مدفوعات وزارة'])) {
    kind = SmsKind.bill;
    isExpense = true;
  } else if (_has(lower, ['خصم رسوم', 'رسوم', 'transaction fee'])) {
    kind = SmsKind.fee;
    isExpense = true;
  } else if (_has(lower, ['سحب', 'withdraw', 'atm'])) {
    kind = SmsKind.withdrawal;
    isExpense = true;
  } else if (RegExp(
          r'حوالة[^\n]{0,20}صادر|صادرة|تحويل صادر|التحويل الدولي|تحويل إلى|تحويل الى|transfer to')
      .hasMatch(lower)) {
    kind = SmsKind.transferOut;
    isExpense = true;
  } else if (_has(lower, ['راتب', 'salary'])) {
    kind = SmsKind.salary;
    isExpense = false;
  } else if (_has(lower, [
    'حوالة واردة', 'تحويل وارد', 'حوالة', 'received', 'credit transfer',
  ])) {
    kind = SmsKind.transferIn;
    isExpense = false;
  } else if (_has(lower,
      ['إيداع', 'ايداع', 'deposit', 'credited', 'اضافة', 'إضافة'])) {
    kind = SmsKind.deposit;
    isExpense = false;
  } else if (_has(lower, ['تفويض', 'authorization', 'authorisation'])) {
    kind = SmsKind.authorization;
    isExpense = true;
  } else if (_has(lower, [
    'شراء', 'pos', 'purchase', 'مشتريات', 'دفع', 'payment', 'خصم', 'debit',
  ])) {
    kind = SmsKind.purchase;
    isExpense = true;
  }
  if (kind == null) return notFinancial();

  // Merchant / counterparty.
  String? merchant;
  final intl = kind == SmsKind.transferOut &&
      (_has(lower, ['دولي', 'international', 'swift', 'remit']) ||
          RegExp(r'rmt\d').hasMatch(lower));
  String? fromName;
  String? toName;
  if (kind == SmsKind.transferOut) {
    toName = _firstLine(text, [
      r'^\s*(?:الى|إلى|to)\s*:?\s*(.+)$',
      r'^\s*لـ?\s*:?\s*(?:\d{3,5};)?(.+)$',
    ]);
    fromName = _firstLine(text, [r'^\s*(?:من|from)\s*:\s*(.+)$']);
    final base = intl ? 'حوالة دولية' : 'حوالة';
    merchant = toName == null ? base : '$base إلى $toName';
  } else if (kind == SmsKind.transferIn ||
      kind == SmsKind.salary ||
      kind == SmsKind.deposit) {
    merchant = _firstLine(text, [r'^\s*(?:من|from)\s*:?\s*(.+)$']);
    fromName = merchant;
    if (kind == SmsKind.salary) merchant ??= 'راتب';
  } else if (kind == SmsKind.withdrawal) {
    merchant = 'سحب نقدي';
  } else if (kind == SmsKind.loanInstallment) {
    merchant = _firstLine(text, [r'^\s*(?:لـ?|لدى|التاجر)\s*:?\s*(.+)$']) ??
        'قسط تمويل';
  } else {
    merchant = _firstLine(text, [
      r'(?:التاجر|merchant)\s*:?\s*(.+)$',
      r'^\s*لدى\s*:?\s*(.+)$',
      r'^\s*لـ\s*:?\s*(.+)$',
      r'^\s*ل\s*:?\s*([A-Za-z].*)$',
      r'\bat\s+(.+)$',
      r'(?:^|\s)(?:لـ|لدى)\s*:?\s*([^\n]+?)(?:\s+(?:في|على|بتاريخ)\s|$)',
    ]);
    if (kind == SmsKind.purchase ||
        kind == SmsKind.authorization ||
        kind == SmsKind.refund) {
      merchant ??= _guessMerchantLine(text);
    }
  }

  final cardM = RegExp(r'(?:عبر|بطاقة\s*:?)\s*(\d{4});').firstMatch(text);

  String? category;
  switch (kind) {
    case SmsKind.salary:
      category = 'راتب';
    case SmsKind.refund:
      category = 'استرجاع';
    case SmsKind.transferIn:
    case SmsKind.deposit:
      category = 'حوالة';
    case SmsKind.transferOut:
      category = intl ? 'تحويلات' : 'تحويلات داخلية';
    case SmsKind.withdrawal:
      category = 'نقد';
    case SmsKind.bill:
      category = 'فواتير';
    case SmsKind.loanInstallment:
      category = 'أقساط';
    case SmsKind.fee:
      category = 'رسوم';
    case SmsKind.purchase:
    case SmsKind.authorization:
      category = suggestCategory(merchant ?? '');
  }

  return ParsedSms(
    sms: sms,
    amount: amount,
    isExpense: isExpense,
    merchant: merchant,
    kind: kind,
    category: category,
    card: cardM?.group(1),
    international: intl,
    fromName: fromName,
    toName: toName,
  );
}

bool isWalletTopUpNotice(String text) {
  final l = normalizeText(text).toLowerCase();
  return RegExp(r'[اإ]ضافة\s+[اأ]موال\s+(?:ل|إلى|الى)').hasMatch(l) ||
      l.contains('wallet top') ||
      l.contains('top up wallet');
}

bool isBarqMerchant(String? m) {
  final l = (m ?? '').toLowerCase();
  return l.contains('barq') || l.contains('برق');
}

/// Removes duplicates: the same transfer announced by two SMS, or an
/// online authorization followed by its final purchase message.
List<ParsedSms> dedupeParsed(List<ParsedSms> input) {
  var items = input.where((p) => p.isFinancial).toList()
    ..sort((a, b) => a.sms.date.compareTo(b.sms.date));
  // A "purchase confirmed" message followed by the real bank debit of the
  // same amount is one purchase: keep the debit, drop the confirmation.
  items = items.where((c) {
    if (!isPurchaseConfirmation(c)) return true;
    return !items.any((o) =>
        !identical(o, c) &&
        !isPurchaseConfirmation(o) &&
        o.isExpense == true &&
        (o.amount! - c.amount!).abs() < 0.001 &&
        o.sms.date.difference(c.sms.date).inHours.abs() <= 48);
  }).toList();
  bool isTransfer(SmsKind? k) =>
      k == SmsKind.transferOut || k == SmsKind.transferIn;
  final kept = <ParsedSms>[];
  for (final p in items) {
    var dup = false;
    for (final q in kept) {
      if (q.isExpense != p.isExpense) continue;
      if ((q.amount! - p.amount!).abs() > 0.001) continue;
      final dt = p.sms.date.difference(q.sms.date).inMinutes.abs();
      if (isTransfer(p.kind) && isTransfer(q.kind) && dt <= 60) {
        dup = true;
        break;
      }
      final pm = merchantKey(p.merchant ?? '');
      final qm = merchantKey(q.merchant ?? '');
      final authPair = (p.kind == SmsKind.authorization ||
              q.kind == SmsKind.authorization) &&
          pm.isNotEmpty &&
          pm == qm &&
          dt <= 3 * 24 * 60;
      if (authPair) {
        dup = true;
        break;
      }
      if (p.kind == q.kind && pm == qm && dt <= 2) {
        dup = true;
        break;
      }
    }
    if (!dup) kept.add(p);
  }
  return kept;
}

/// True when the SMS looks like it paid [monthlyAmount] for [keyword].
/// "تم تأكيد عملية الشراء بقيمة ..." messages do not say how it was paid
/// (cash or installments), so the app asks instead of guessing.
bool isPurchaseConfirmation(ParsedSms p) {
  if (!p.isFinancial || p.isExpense != true) return false;
  final t = normalizeText(p.sms.body).toLowerCase();
  return RegExp(r'تأكيد[^\n]{0,20}شراء').hasMatch(t) ||
      RegExp(r'تاكيد[^\n]{0,20}شراء').hasMatch(t) ||
      RegExp(r'purchase[^\n]{0,12}confirm|confirm[^\n]{0,20}purchase')
          .hasMatch(t);
}

/// Common installment counts. total / n == one payment (small rounding).
const kInstallmentCounts = [2, 3, 4, 6, 12];

/// True when the message is about Tabby / Tamara (they add small fees).
bool mentionsBnpl(ParsedSms p) {
  final t = '${normalizeText(p.sms.body)} ${p.merchant ?? ''}'.toLowerCase();
  return ['tabby', 'تابي', 'tamara', 'تمارا'].any(t.contains);
}

/// If [part] looks like one installment of [total], returns the number of
/// installments (for example 41 and 10.25 -> 4), otherwise null.
/// [feeRoom] is the extra a payment may have over total / n because of a
/// fee (Tabby adds a few riyals). The payment is never lower than total / n.
int? inferInstallmentMonths(double total, double part, {double feeRoom = 0}) {
  if (total <= 0 || part <= 0 || part >= total) return null;
  int? best;
  var bestDiff = 1e9;
  for (final n in kInstallmentCounts) {
    final exp = total / n;
    final diff = part - exp;
    final room = feeRoom <= 0
        ? 0.03
        : (exp * feeRoom < 1 ? 1.0 : exp * feeRoom);
    if (diff >= -0.03 && diff <= room && diff.abs() < bestDiff) {
      best = n;
      bestDiff = diff.abs();
    }
  }
  return best;
}

/// True when two merchant names look like the same shop.
bool sameMerchant(String? a, String? b) {
  final x = merchantKey(a ?? '').replaceAll(' ', '');
  final y = merchantKey(b ?? '').replaceAll(' ', '');
  if (x.length < 3 || y.length < 3) return false;
  return x == y || x.contains(y) || y.contains(x);
}

/// A debit may count as an installment payment of a plan that has no
/// keyword only when it clearly belongs to it: a Tabby/Tamara style payment,
/// an installment/loan message, or the same shop as the purchase. Amount
/// alone is never enough (any 12 SAR meal can equal an installment).
bool installmentSourceOk(ParsedSms q, String? planMerchant) =>
    mentionsBnpl(q) ||
    q.kind == SmsKind.loanInstallment ||
    q.category == 'أقساط' ||
    sameMerchant(q.merchant, planMerchant);

bool smsMatchesInstallment(
    ParsedSms parsed, String keyword, double monthlyAmount,
    {bool loose = false, double tol = 0.03, String? planMerchant}) {
  if (!parsed.isFinancial) return false;
  if (parsed.isExpense != true) return false;
  final amount = parsed.amount!;
  final tolerance = monthlyAmount * 0.02 < 1 ? 1.0 : monthlyAmount * 0.02;
  if ((amount - monthlyAmount).abs() > tolerance) return false;
  if (keyword.trim().isEmpty) {
    if (loose &&
        (amount - monthlyAmount).abs() <= tol &&
        installmentSourceOk(parsed, planMerchant) &&
        parsed.kind != SmsKind.transferOut &&
        parsed.kind != SmsKind.transferIn &&
        parsed.kind != SmsKind.refund) {
      return true;
    }
    return parsed.kind == SmsKind.loanInstallment ||
        parsed.category == 'أقساط';
  }
  final k = keyword.trim().toLowerCase();
  return normalizeText(parsed.sms.body).toLowerCase().contains(k) ||
      (parsed.merchant ?? '').toLowerCase().contains(k);
}


bool _sameSet(Iterable<String> a, Iterable<String> b) {
  final sa = a.toSet(), sb = b.toSet();
  return sa.isNotEmpty && sb.isNotEmpty && sa.intersection(sb).length >= 2;
}

List<String> _nameTokens(String? n) => (n ?? '')
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z\u0600-\u06FF ]'), ' ')
    .split(RegExp(r'\s+'))
    .where((e) => e.length > 1)
    .toList();

/// True when two names look like the same person.
bool sameNames(String? a, String? b) =>
    _sameSet(_nameTokens(a), _nameTokens(b));

/// SMS keys of transfers between the user's own accounts: a transfer out
/// that has a matching transfer in (same amount, within a day), or a
/// transfer addressed to the user's own name. International transfers are
/// never matched here (no matching SAR deposit exists).
bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

Set<String> findOwnTransfers(List<ParsedSms> items, String userName) {
  final own = <String>{};
  final outs = items
      .where((p) => p.isFinancial && p.kind == SmsKind.transferOut && !p.international)
      .toList();
  final ins = items
      .where((p) =>
          p.isFinancial &&
          (p.kind == SmsKind.transferIn || p.kind == SmsKind.deposit))
      .toList();
  final usedIn = <String>{};
  for (final o in outs) {
    final named = o.toName != null &&
        (sameNames(o.toName, userName) || sameNames(o.toName, o.fromName));
    if (named) own.add(o.sms.key);
    // Same amount, same calendar day, one-to-one: money that left one of the
    // user's accounts and landed in another. Closest in time wins.
    ParsedSms? best;
    for (final i in ins) {
      if (usedIn.contains(i.sms.key)) continue;
      if ((i.amount! - o.amount!).abs() > 0.001) continue;
      if (!_sameDay(i.sms.date, o.sms.date)) continue;
      if (best == null ||
          i.sms.date.difference(o.sms.date).abs() <
              best.sms.date.difference(o.sms.date).abs()) {
        best = i;
      }
    }
    if (best != null) {
      usedIn.add(best.sms.key);
      own.add(o.sms.key);
      own.add(best.sms.key);
    }
  }
  for (final i in ins) {
    if (i.fromName != null && sameNames(i.fromName, userName)) {
      own.add(i.sms.key);
    }
  }
  own.addAll(_walletLegs(items));
  return own;
}


/// Money moving between the user's own accounts and the Barq wallet, in
/// either direction (card top-ups, refunds or withdrawals back to the bank),
/// is never an expense or income. Only the international transfer sent out
/// of the wallet counts.
Set<String> _walletLegs(List<ParsedSms> items) {
  final res = <String>{};
  for (final p in items) {
    if (!p.isFinancial) continue;
    if (p.kind == SmsKind.transferOut && p.international) continue;
    if (isBarqMerchant(p.merchant) ||
        isBarqMerchant(p.fromName) ||
        isBarqMerchant(p.toName) ||
        isBarqMerchant(normalizeText(p.sms.body))) {
      res.add(p.sms.key);
    }
  }
  return res;
}
