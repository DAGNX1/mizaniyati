import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/sms_parser.dart';
import '../services/sms_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/common.dart';
import 'add_txn_sheet.dart';

class SmsScreen extends StatefulWidget {
  const SmsScreen({super.key});

  @override
  State<SmsScreen> createState() => _SmsScreenState();
}

class _SmsScreenState extends State<SmsScreen> {
  final _service = SmsService();
  bool _permitted = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final ok = await _service.checkPermission();
    if (!mounted) return;
    setState(() {
      _permitted = ok;
      _checked = true;
    });
  }

  Future<void> _requestPermission() async {
    final ok = await _service.requestPermission();
    if (!mounted) return;
    setState(() => _permitted = ok);
    if (ok) {
      AppState.I.scanSms();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('من غير إذن الرسائل مش هينفع نقراها')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!_permitted) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const EmptyState(
              icon: Icons.sms_rounded,
              title: 'استيراد من رسائل البنك',
              subtitle:
                  'التطبيق يقرا رسائل البنك بس (بيتجاهل أي رسالة تانية) ويطلع منها المبلغ والعملية والتصنيف تلقائي. كل حاجة على موبايلك ومتتبعتش لأي حد.',
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _requestPermission,
              icon: const Icon(Icons.lock_open_rounded),
              label: const Text('السماح بقراءة الرسائل'),
            ),
          ],
        ),
      );
    }
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        final imported = s.txns.where((t) => t.source == 'sms').take(40).toList();
        final groups = <String, List<ParsedSms>>{};
        for (final p in s.pending) {
          final mk = merchantKey(p.merchant ?? '');
          groups.putIfAbsent(mk.isEmpty ? p.sms.key : mk, () => []).add(p);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 90),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.scanning
                            ? 'بقرا رسايل البنك...'
                            : (s.lastScanInfo.isEmpty
                                ? 'دوس فحص علشان أقرا رسايل البنك'
                                : s.lastScanInfo),
                        style: TextStyle(
                            fontSize: 13, color: AppColors.textMuted),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: s.scanning ? null : s.scanSms,
                      icon: s.scanning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('فحص'),
                    ),
                  ],
                ),
              ),
            ),
            if (s.payAsk.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionTitle('الدفع كان كاش ولا قسط؟'),
              const SizedBox(height: 8),
              for (final p in s.payAsk) _PayAskCard(p: p),
            ],
            if (groups.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionTitle('محتاج تصنيفك (مرة واحدة بس)'),
              const SizedBox(height: 8),
              for (final e in groups.entries)
                _PendingCard(list: e.value),
            ],
            const SizedBox(height: 16),
            const SectionTitle('اتضافت من الرسايل'),
            const SizedBox(height: 8),
            if (imported.isEmpty)
              const EmptyState(
                icon: Icons.mark_email_read_outlined,
                title: 'مفيش عمليات من الرسايل لسه',
                subtitle: 'لما توصلك رسالة من البنك هتظهر هنا لوحدها',
              )
            else
              Card(
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Column(
                    children: [
                      for (final t in imported)
                        TxnTile(
                          txn: t,
                          onTap: () => openTxnSheet(context, existing: t),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

const _kAllChoices = [...kExpenseCategories, 'بين حساباتي'];

class _PendingCard extends StatelessWidget {
  final List<ParsedSms> list;
  const _PendingCard({required this.list});

  @override
  Widget build(BuildContext context) {
    final named = (list.first.merchant ?? '').trim().isNotEmpty;
    final title = named ? list.first.merchant! : 'عملية بدون اسم تاجر';
    var total = 0.0;
    for (final p in list) {
      total += p.amount ?? 0;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openDetails(context, title),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark)),
                    ),
                    Icon(Icons.chevron_left_rounded,
                        color: AppColors.textMuted),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                    '${list.length} عملية بإجمالي ${money(total)} ${curLabel()}. دوس لتشوف التفاصيل، أو اختار التصنيف لكلهم:',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in _kAllChoices)
                      ActionChip(
                        label: Text(c),
                        onPressed: () =>
                            AppState.I.classifyPending(list, c, learn: named),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openDetails(BuildContext context, String title) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: AppState.I,
        builder: (ctx, _) {
          final keys = list.map((e) => e.sms.key).toSet();
          final left =
              AppState.I.pending.where((e) => keys.contains(e.sms.key)).toList();
          if (left.isEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ctx.mounted) Navigator.of(ctx).maybePop();
            });
          }
          final named = (list.first.merchant ?? '').trim().isNotEmpty;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.8,
            maxChildSize: 0.95,
            builder: (ctx, sc) => ListView(
              controller: sc,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                    'صنّف كل عملية لوحدها، أو كلهم مرة واحدة. التطبيق هيفتكر اختيارك.',
                    style:
                        TextStyle(fontSize: 12, color: AppColors.textMuted)),
                const SizedBox(height: 12),
                Text('كلهم (${left.length})',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final c in _kAllChoices)
                    ActionChip(
                      label: Text(c),
                      onPressed: () => AppState.I
                          .classifyPending(left, c, learn: named),
                    ),
                ]),
                const Divider(height: 28),
                for (final p in left)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.line),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('${money(p.amount ?? 0)} ${curLabel()}',
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800)),
                              Text(dayLabel(p.sms.date),
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textMuted)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            p.sms.body,
                            style: TextStyle(
                                fontSize: 12.5,
                                height: 1.5,
                                color: AppColors.textMuted),
                          ),
                          const SizedBox(height: 8),
                          Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final c in _kAllChoices)
                              ActionChip(
                                visualDensity: VisualDensity.compact,
                                label: Text(c),
                                onPressed: () => AppState.I.classifyPending(
                                    [p], c,
                                    learn: named),
                              ),
                          ]),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}


class _PayAskCard extends StatelessWidget {
  final ParsedSms p;
  const _PayAskCard({required this.p});

  Future<void> _installment(BuildContext context) async {
    final m = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(14),
            child: Text('على كام شهر؟',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
          for (final n in const [2, 3, 4, 6, 9, 12])
            ListTile(
              title: Text('$n شهور'),
              subtitle: Text(
                  'القسط حوالي ${money(((p.amount ?? 0) / n * 100).round() / 100)}'),
              onTap: () => Navigator.pop(ctx, n),
            ),
        ]),
      ),
    );
    if (m != null) {
      await AppState.I.answerPurchase(p, installment: true, months: m);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${money(p.amount ?? 0)} ${curLabel()}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800)),
              Text(dayLabel(p.sms.date),
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
          ),
          const SizedBox(height: 6),
          SelectableText(p.sms.body,
              style: TextStyle(
                  fontSize: 12.5, height: 1.5, color: AppColors.textMuted)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: FilledButton(
                onPressed: () =>
                    AppState.I.answerPurchase(p, installment: false),
                child: const Text('كاش'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _installment(context),
                child: const Text('قسط'),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
              'لو قسط: المبلغ الكامل مش بيتحسب مصروف. بيتحسب كل قسط لما يتدفع.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
        ]),
      ),
    );
  }
}

void openSmsScreen(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(
      appBar: AppBar(title: const Text('رسائل البنك')),
      body: const SmsScreen(),
    ),
  ));
}
