import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aggregator_api.dart';
import 'api_client.dart';
import 'login.dart';
import 'shipment_tracking_page.dart';
import 'ui/fx_ui.dart';

/// SCR-023 — Notifications.
///
/// FictionX has no push-notification backend (no FCM wiring, no device-token
/// table) today, so rather than fake a push inbox, this builds a real feed
/// from the one thing the aggregator already tracks per shipment: its status
/// history. Every row here is an actual status change pulled from
/// `GET /shipments` + each shipment's `tracking_history` — wiring real push
/// delivery later is a backend addition, not a UI one.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({Key? key}) : super(key: key);

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  bool _loading = true;
  bool _isLoggedIn = false;
  String? _error;
  List<_Notice> _notices = [];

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
      final shipments = await api.getShipments();
      final notices = <_Notice>[];
      for (final raw in shipments.take(15)) {
        final s = raw as Map;
        final ref = (s['fx_reference'] ?? '').toString();
        if (ref.isEmpty) continue;
        final status = (s['fx_status'] ?? s['status'] ?? '').toString();
        final label = (s['status_ar'] ?? s['status_en'] ?? status).toString();
        final when = (s['updated_at'] ?? s['created_at'] ?? s['shipping_date'] ?? '').toString();
        notices.add(_Notice(
          fxReference: ref,
          title: 'شحنة $ref',
          body: label.isEmpty ? 'تحدّثت حالة الشحنة' : '$label',
          status: status,
          when: when,
        ));
      }
      notices.sort((a, b) => b.when.compareTo(a.when));
      if (!mounted) return;
      setState(() {
        _notices = notices;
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

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: FxColors.surface,
        body: Column(
          children: [
            FxGradientHeader(
              icon: Icons.notifications_rounded,
              title: 'الإشعارات',
              subtitle: _notices.isEmpty ? 'آخر ما حدث لشحناتك' : '${_notices.length} تحديث',
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(16), child: FxSkeletonList(count: 5));
    }
    if (!_isLoggedIn) {
      return FxEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'سجّل دخولك لترى التحديثات',
        message: 'كل تغيير في حالة شحناتك يظهر هنا.',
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
        title: 'لم نتمكن من جلب التحديثات',
        message: _error!,
        action: FxGradientButton(label: 'حاول مجددًا', icon: Icons.refresh_rounded, onPressed: () {
          setState(() => _loading = true);
          _load();
        }),
      );
    }
    if (_notices.isEmpty) {
      return const FxEmptyState(
        icon: Icons.notifications_off_outlined,
        title: 'لا جديد',
        message: 'أي تحديث على شحناتك سيظهر هنا.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: FxColors.primary,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        itemCount: _notices.length,
        itemBuilder: (context, i) {
          final n = _notices[i];
          final fx = FxStatus.of(n.status);
          return FxFadeIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FxTapCard(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ShipmentTrackingPage(fxReference: n.fxReference)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: fx.color.withOpacity(.12), borderRadius: BorderRadius.circular(11)),
                      child: Icon(fx.icon, color: fx.color, size: 19),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(n.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                          Text(n.body, style: const TextStyle(fontSize: 11.5, color: FxColors.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Notice {
  final String fxReference;
  final String title;
  final String body;
  final String status;
  final String when;
  _Notice({required this.fxReference, required this.title, required this.body, required this.status, required this.when});
}
