import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aggregator_api.dart';
import 'api_client.dart';
import 'login.dart';
import 'ui/fx_ui.dart';

/// SCR-020 — Promotions and Referrals.
///
/// The promo list is real: `GET /promo-codes` reads the same `promo_codes`
/// table the admin and agent portals manage (platform-wide codes, plus any
/// belonging to a carrier the signed-in user already has an account with).
///
/// The "invite a friend" section below is deliberately scoped to sharing
/// only — FictionX has no referral-credit tracking today, so this doesn't
/// promise a reward for a code with nothing behind it.
class PromotionsPage extends StatefulWidget {
  const PromotionsPage({Key? key}) : super(key: key);

  @override
  State<PromotionsPage> createState() => _PromotionsPageState();
}

class _PromotionsPageState extends State<PromotionsPage> {
  bool _loading = true;
  bool _isLoggedIn = false;
  String? _error;
  List<Map<String, dynamic>> _codes = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await aggregator.init();
    final prefs = await SharedPreferences.getInstance();
    final logged = aggregator.isAuthenticated || (prefs.getBool('is_logged_in') ?? false);
    if (!mounted) return;
    setState(() => _isLoggedIn = logged);
    if (logged) {
      await _load();
    } else {
      setState(() => _loading = false);
    }
  }

  Future<void> _load() async {
    try {
      final codes = await api.promoCodes();
      if (!mounted) return;
      setState(() {
        _codes = codes;
        _error = null;
        _loading = false;
      });
    } on AggregatorException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.firstError;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _copyCode(String code) {
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('نُسخ الرمز $code')));
  }

  void _shareApp() {
    Share.share('أرسل شحناتك وتابعها من مكان واحد مع Seer.');
  }

  String _discount(Map<String, dynamic> c) {
    final type = (c['discount_type'] ?? '').toString();
    final value = double.tryParse((c['discount_value'] ?? '0').toString()) ?? 0;
    if (type == 'percentage') return '${value.toStringAsFixed(0)}% خصم';
    return '${value.toStringAsFixed(3)} ر.ع خصم';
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
              icon: Icons.local_offer_rounded,
              title: 'العروض',
              subtitle: 'رموز خصم تقدر تستخدمها الآن',
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(16), child: FxSkeletonList(count: 3));
    }
    if (!_isLoggedIn) {
      return FxEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'سجّل دخولك لترى العروض',
        message: 'رموز الخصم مرتبطة بحسابك.',
        action: FxGradientButton(
          label: 'تسجيل الدخول',
          icon: Icons.login_rounded,
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Login())),
        ),
      );
    }
    if (_error != null) {
      return FxEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'لم نتمكن من جلب العروض',
        message: _error!,
        action: FxGradientButton(label: 'حاول مجددًا', icon: Icons.refresh_rounded, onPressed: () {
          setState(() => _loading = true);
          _load();
        }),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        if (_codes.isEmpty)
          const FxEmptyState(
            icon: Icons.local_offer_outlined,
            title: 'لا عروض الآن',
            message: 'العروض الجديدة تظهر هنا تلقائيًا.',
          )
        else ...[
          const Text('متاحة لك', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          const SizedBox(height: 10),
          for (int i = 0; i < _codes.length; i++) _promoCard(_codes[i], i),
        ],
        const SizedBox(height: 24),
        const Text('ادعُ صديقًا', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 10),
        FxTapCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('شارك Seer مع أصدقائك',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              const SizedBox(height: 6),
              const Text('مشاركة للتطبيق فقط، لا ترتبط بمكافأة حاليًا.',
                  style: TextStyle(fontSize: 11.5, color: FxColors.muted, height: 1.5)),
              const SizedBox(height: 12),
              FxGradientButton(label: 'شارك التطبيق', icon: Icons.ios_share_rounded, onPressed: _shareApp),
            ],
          ),
        ),
      ],
    );
  }

  Widget _promoCard(Map<String, dynamic> c, int index) {
    final code = (c['code'] ?? '').toString();
    final expires = (c['expires_at'] ?? '').toString();
    final carrierName = (c['carrier_name'] ?? '').toString();
    return FxFadeIn(
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: FxTapCard(
          onTap: () => _copyCode(code),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: FxColors.accent.withOpacity(.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.sell_rounded, color: FxColors.accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(code,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, letterSpacing: .5)),
                    Text(
                      (c['description'] ?? (carrierName.isNotEmpty ? 'خاص بـ $carrierName' : 'لكل الشحنات')).toString(),
                      style: const TextStyle(fontSize: 11.5, color: FxColors.muted),
                    ),
                    if (expires.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text('ينتهي $expires', style: const TextStyle(fontSize: 10.5, color: FxColors.muted)),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(_discount(c),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: FxColors.success)),
                  const SizedBox(height: 4),
                  const Icon(Icons.copy_rounded, size: 15, color: FxColors.muted),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
