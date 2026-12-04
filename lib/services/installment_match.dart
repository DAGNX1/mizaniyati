import '../models/models.dart';
import 'installment_schedule.dart';
import 'sms_parser.dart';

/// Why a payment message may belong to an installment plan.
class MatchSignals {
  final bool amount; // within +-5 of the plan's monthly amount
  final bool bnpl; // from Tabby / Tamara
  final bool word; // says "قسط" / "اقساط" / installment
  final bool merchant; // same shop as the plan (or its keyword)
  const MatchSignals(this.amount, this.bnpl, this.word, this.merchant);
  int get count =>
      (amount ? 1 : 0) + (bnpl ? 1 : 0) + (word ? 1 : 0) + (merchant ? 1 : 0);
}

/// How far (in currency units) a payment may be from the plan's amount.
const kMatchAmountRoom = 5.0;

String? planMerchantOf(Installment i) {
  var n = i.name.trim();
  if (n.endsWith('(قسط)')) n = n.substring(0, n.length - 5).trim();
  return n.isEmpty ? null : n;
}

MatchSignals signalsFor(ParsedSms p, Installment i) {
  final amt = p.amount ?? 0;
  final body = normalizeText(p.sms.body).toLowerCase();
  final kw = i.keyword.trim().toLowerCase();
  final word = RegExp('قسط|اقساط|أقساط|installment').hasMatch(body) ||
      p.kind == SmsKind.loanInstallment ||
      p.category == 'أقساط';
  final merchant = sameMerchant(p.merchant, planMerchantOf(i)) ||
      (kw.isNotEmpty &&
          (body.contains(kw) || (p.merchant ?? '').toLowerCase().contains(kw)));
  return MatchSignals((amt - i.monthlyAmount).abs() <= kMatchAmountRoom,
      mentionsBnpl(p), word, merchant);
}

class MatchCandidate {
  final Installment plan;
  final MatchSignals signals;
  final double diff; // |payment - monthly|
  final NextDue due; // the first unpaid month of the plan
  const MatchCandidate(this.plan, this.signals, this.diff, this.due);
}

class MatchResult {
  final MatchCandidate? best;
  final List<MatchCandidate> candidates; // ranked, best first
  /// Two plans cannot be told apart: the user must choose.
  final bool ambiguous;
  const MatchResult(this.best, this.candidates, this.ambiguous);
}

/// Finds which installment plan a bank payment belongs to.
/// A plan is a candidate when at least 2 of 4 signals hold (amount within
/// +-5, Tabby/Tamara, the word "قسط", same shop). Candidates are ranked by
/// number of signals, then the closest amount, then the oldest due date.
/// If the top two cannot be separated (same signals, amounts within 0.5 and
/// due dates within 3 days) the result is ambiguous and the user is asked.
/// Early payments count: the payment goes to the first unpaid month.
MatchResult matchPayment({
  required ParsedSms p,
  required List<Installment> plans,
  required List<InstallmentPayment> payments,
  required List<Txn> txns,
}) {
  if (!p.isFinancial ||
      p.isExpense != true ||
      p.amount == null ||
      p.kind == SmsKind.transferOut ||
      p.kind == SmsKind.transferIn ||
      p.kind == SmsKind.refund ||
      p.kind == SmsKind.withdrawal ||
      isPurchaseConfirmation(p)) {
    return const MatchResult(null, [], false);
  }
  final out = <MatchCandidate>[];
  for (final i in plans) {
    if (i.id == null) continue;
    final due = nextDueFor(i, payments, txns);
    if (due == null) continue; // fully paid
    final s = signalsFor(p, i);
    if (s.count < 2) continue;
    out.add(MatchCandidate(i, s, (p.amount! - i.monthlyAmount).abs(), due));
  }
  if (out.isEmpty) return const MatchResult(null, [], false);
  out.sort((a, b) {
    final c = b.signals.count.compareTo(a.signals.count);
    if (c != 0) return c;
    if ((a.diff - b.diff).abs() > 0.5) return a.diff.compareTo(b.diff);
    return a.due.date.compareTo(b.due.date);
  });
  var ambiguous = false;
  if (out.length > 1) {
    final a = out[0], b = out[1];
    ambiguous = a.signals.count == b.signals.count &&
        (a.diff - b.diff).abs() <= 0.5 &&
        a.due.date.difference(b.due.date).inDays.abs() <= 3;
  }
  return MatchResult(out.first, out, ambiguous);
}
