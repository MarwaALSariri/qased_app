import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'ui/fx_ui.dart';

/// SCR-022 — Help Centre.
///
/// FAQs are static content (no backend table backs them yet). "Report an
/// issue" is honest about what actually happens: FictionX has no support-
/// ticket table or endpoint today, so instead of pretending to file a ticket
/// this hands the user a filled-in message they can send themselves — by
/// their own email or WhatsApp — to whichever support contact the operator
/// sets up. That's a real action, not a fabricated one.
class HelpCentrePage extends StatefulWidget {
  /// Optional shipment to pre-fill "report an issue" with.
  final String? fxReference;
  const HelpCentrePage({Key? key, this.fxReference}) : super(key: key);

  @override
  State<HelpCentrePage> createState() => _HelpCentrePageState();
}

class _HelpCentrePageState extends State<HelpCentrePage> {
  final _messageCtl = TextEditingController();
  int? _expanded;

  static const _faqs = [
    ('كيف أتابع حالة شحنتي؟', 'افتح "شحناتي" من القائمة واختر الشحنة. ستجد حالتها الآن وكل تحديث من شركة الشحن.'),
    ('ما معنى "الدفع عند الاستلام"؟', 'المبلغ يُحصَّل من المستلم عند تسليم الشحنة فعلياً، وليس عند إنشائها. تنعكس الفوترة لدى الوكيل بعد تأكيد التسليم فقط.'),
    ('هل يمكنني إلغاء شحنة بعد إنشائها؟', 'نعم، ما دامت لم تُسلَّم بعد. افتح تفاصيل الشحنة واختر إلغاء — سيصل الإلغاء إلى شركة الشحن مباشرة.'),
    ('فقدت طردي أو تأخر كثيراً، ماذا أفعل؟', 'أرسل بلاغًا من الأسفل مع رقم الشحنة، ونتابع الأمر مع شركة الشحن.'),
    ('هل يمكنني تغيير شركة الشحن بعد إنشاء الطلب؟', 'لا — شركة الشحن تُحدَّد عند إنشاء الطلب لأن السعر والتتبع مرتبطان بها. يمكنك الإلغاء وإعادة الإنشاء بشركة أخرى إن لزم.'),
  ];

  @override
  void dispose() {
    _messageCtl.dispose();
    super.dispose();
  }

  void _sendReport() {
    final msg = _messageCtl.text.trim();
    if (msg.isEmpty) return;
    final ref = widget.fxReference;
    Share.share(
      'بلاغ دعم Seer\n'
      '${ref != null ? 'رقم الشحنة: $ref\n' : ''}'
      'الرسالة: $msg',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: FxColors.surface,
        body: Column(
          children: [
            const FxGradientHeader(
              icon: Icons.support_agent_rounded,
              title: 'المساعدة',
              subtitle: 'كيف نقدر نساعدك؟',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  const Text('أسئلة شائعة',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 10),
                  for (int i = 0; i < _faqs.length; i++) _faqTile(i),
                  const SizedBox(height: 22),
                  const Text('أبلغ عن مشكلة',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 10),
                  FxTapCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.fxReference != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: FxColors.primary.withOpacity(.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text('بخصوص الشحنة: ${widget.fxReference}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: FxColors.primary)),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: _messageCtl,
                          maxLines: 4,
                          decoration: InputDecoration(
                            hintText: 'ماذا حدث؟',
                            filled: true,
                            fillColor: FxColors.surface,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FxGradientButton(
                          label: 'إرسال',
                          icon: Icons.send_rounded,
                          onPressed: _sendReport,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _faqTile(int i) {
    final (q, a) = _faqs[i];
    final open = _expanded == i;
    return FxFadeIn(
      index: i,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: FxTapCard(
          onTap: () => setState(() => _expanded = open ? null : i),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(q,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  ),
                  Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: FxColors.muted),
                ],
              ),
              if (open) ...[
                const SizedBox(height: 8),
                Text(a, style: const TextStyle(fontSize: 12.5, height: 1.6, color: FxColors.muted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
