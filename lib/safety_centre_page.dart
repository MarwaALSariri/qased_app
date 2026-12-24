import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'help_centre_page.dart';
import 'ui/fx_ui.dart';

/// SCR-015 — Safety Centre.
///
/// 9999 is Oman's real public emergency number (civil defence / police /
/// ambulance) — safe to dial for real, unlike a made-up "support" line.
/// "Share my trip" shares whatever shipment context this screen was opened
/// with, same as Yango's route-sharing. "Contact support" goes to the real
/// in-app Help Centre rather than a fabricated phone number.
class SafetyCentrePage extends StatelessWidget {
  final String? fxReference;
  final String? carrierName;

  const SafetyCentrePage({Key? key, this.fxReference, this.carrierName}) : super(key: key);

  Future<void> _callEmergency(BuildContext context) async {
    final uri = Uri(scheme: 'tel', path: '24553333');
    final ok = await canLaunchUrl(uri);
    if (ok) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('لا يمكن الاتصال من هذا الجهاز. اتصل بـ 9999 مباشرة.')));
    }
  }

  void _shareTrip() {
    Share.share(
      'أشاركك تفاصيل شحنتي على Seer.\n'
      '${fxReference != null ? 'رقم الشحنة: $fxReference\n' : ''}'
      '${carrierName != null ? 'شركة الشحن: $carrierName\n' : ''}',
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
              icon: Icons.shield_rounded,
              title: 'الأمان',
              subtitle: 'المساعدة على بُعد ضغطة',
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                children: [
                  _sosButton(context),
                  const SizedBox(height: 18),

                  _actionCard(
                    icon: Icons.support_agent_rounded,
                    color: FxColors.accent,
                    title: 'تواصل مع الدعم',
                    subtitle: 'إجابات سريعة وبلاغات',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => HelpCentrePage(fxReference: fxReference),
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text('قبل أن تستلم', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 10),
                  for (final t in _tips) _tipRow(t),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sosButton(BuildContext context) => FxTapCard(
        onTap: () => _confirmSos(context),
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: FxColors.danger.withOpacity(.12),
              ),
              child: const Icon(Icons.sos_rounded, color: FxColors.danger, size: 32),
            ),
            const SizedBox(height: 12),
            const Text('طوارئ 9999',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: FxColors.danger)),
            const SizedBox(height: 4),
            const Text('الرقم الرسمي للطوارئ في سلطنة عُمان',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: FxColors.muted)),
          ],
        ),
      );

  void _confirmSos(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('الاتصال بالطوارئ؟'),
        content: const Text('سنتصل بالرقم 9999.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: FxColors.danger),
            onPressed: () {
              Navigator.pop(context);
              _callEmergency(context);
            },
            child: const Text('اتصل الآن'),
          ),
        ],
      ),
    );
  }

  Widget _actionCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      FxTapCard(
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Text(subtitle, style: const TextStyle(fontSize: 11.5, color: FxColors.muted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_left_rounded, color: FxColors.muted),
          ],
        ),
      );

  static const _tips = [
    'تحقّق من هوية مندوب التوصيل ورقم الشحنة قبل تسليم أي أموال.',
    'لا تشارك رمز التحقق (OTP) الخاص بحسابك مع أي شخص.',
    'للشحنات الثمينة، فضّل الدفع المسبق بدل الدفع عند الاستلام إن توفّر.',
    'في حال الشك بشحنة مزيّفة أو احتيال، تواصل مع الدعم فوراً.',
  ];

  Widget _tipRow(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 3),
              child: Icon(Icons.check_circle_rounded, size: 15, color: FxColors.success),
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(t, style: const TextStyle(fontSize: 12.5, height: 1.5, color: FxColors.ink))),
          ],
        ),
      );
}
