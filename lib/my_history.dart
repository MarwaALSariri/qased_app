import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aggregator_api.dart';
import 'api_client.dart';
import 'login.dart';
import 'shipment_tracking_page.dart';
import 'ui/fx_ui.dart';

/// SCR-019 — Trip History.
///
/// `my_orders.dart` is the "active + everything" list (Home's shortcut).
/// This page is the Yango-style history view: shipments that have actually
/// reached an end state — delivered, cancelled, returned or failed — pulled
/// with the same real `GET /shipments` call, just filtered client-side so
/// the active-order screen and the history screen don't show the exact same
/// list under two different names.
class MyHistory extends StatefulWidget {
  const MyHistory({Key? key}) : super(key: key);

  @override
  State<MyHistory> createState() => _MyHistoryState();
}

class _MyHistoryState extends State<MyHistory> {
  static const _terminal = {'delivered', 'cancelled', 'returned', 'failed'};

  bool _loading = true;
  bool _isLoggedIn = false;
  List<dynamic> _orders = [];
  String? _error;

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
      final done = shipments.where((raw) {
        final s = raw as Map;
        final status = (s['fx_status'] ?? s['status'] ?? '').toString().toLowerCase();
        return _terminal.contains(status);
      }).toList();
      if (!mounted) return;
      setState(() {
        _orders = done;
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
              icon: Icons.history_rounded,
              title: 'السجل',
              subtitle: _orders.isEmpty ? 'الشحنات التي انتهت رحلتها' : '${_orders.length} شحنة',
              trailing: IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                onPressed: () {
                  setState(() => _loading = true);
                  _load();
                },
              ),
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
        title: 'سجّل دخولك لترى سجلك',
        message: 'برقم هاتفك فقط — نرسل لك رمز تحقق.',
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
        title: 'لم نتمكن من جلب السجل',
        message: _error!,
        action: FxGradientButton(label: 'حاول مجددًا', icon: Icons.refresh_rounded, onPressed: () {
          setState(() => _loading = true);
          _load();
        }),
      );
    }
    if (_orders.isEmpty) {
      return const FxEmptyState(
        icon: Icons.inbox_outlined,
        title: 'السجل فارغ',
        message: 'الشحنات المسلّمة أو الملغاة تنتقل إلى هنا.',
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      color: FxColors.primary,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        itemCount: _orders.length,
        itemBuilder: (context, index) {
          final o = _orders[index] as Map<String, dynamic>;
          final ref = (o['fx_reference'] ?? o['reference'] ?? o['id'] ?? '-').toString();
          final status = (o['fx_status'] ?? o['status'] ?? '').toString();
          final receiver = (o['receiver_name'] ?? '').toString();
          final carrier = (o['carrier_name'] ?? o['carrier'] ?? '').toString();
          final s = FxStatus.of(status);

          return FxFadeIn(
            index: index,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FxTapCard(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ShipmentTrackingPage(fxReference: ref)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(color: s.color.withOpacity(.11), borderRadius: BorderRadius.circular(11)),
                      child: Icon(s.icon, size: 19, color: s.color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(ref, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: FxColors.ink)),
                          Text(
                            [carrier, receiver].where((s) => s.isNotEmpty).join(' — '),
                            style: const TextStyle(fontSize: 11.5, color: FxColors.muted),
                          ),
                        ],
                      ),
                    ),
                    FxStatusChip(status: status),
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
