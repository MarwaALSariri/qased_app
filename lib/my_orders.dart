import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aggregator_api.dart';
import 'api_client.dart';
import 'login.dart';
import 'shipment_tracking_page.dart';
import 'ui/fx_ui.dart';

/// Shipments list — data comes from the FictionX aggregator, so what you see
/// here is exactly what the admin console and the web portal see.
class MyOrders extends StatefulWidget {
  const MyOrders({Key? key}) : super(key: key);

  @override
  State<MyOrders> createState() => _MyOrdersState();
}

class _MyOrdersState extends State<MyOrders> {
  bool _loading = true;
  bool _isLoggedIn = false;
  List<dynamic> _orders = [];

  // Status filter (same groups as the carriers' "shipments by status").
  String _filter = 'all';
  static const _filters = <String, String>{
    'all': 'الكل',
    'inprogress': 'قيد التنفيذ',
    'delivered': 'تم التسليم',
    'cancelled': 'ملغاة',
    'returned': 'مرتجعة',
  };

  String _group(Map<String, dynamic> o) {
    if ((o['cancelled_at'] ?? '').toString().isNotEmpty) return 'cancelled';
    final st = (o['fx_status'] ?? o['status'] ?? '').toString().toLowerCase();
    if (st == 'delivered') return 'delivered';
    if (st == 'cancelled') return 'cancelled';
    if (st == 'returned') return 'returned';
    return 'inprogress';
  }
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await aggregator.init();
    final prefs = await SharedPreferences.getInstance();
    // Trust the stored JWT, falling back to the legacy flag.
    final logged = aggregator.isAuthenticated || (prefs.getBool('is_logged_in') ?? false);

    if (!mounted) return;
    setState(() => _isLoggedIn = logged);

    if (logged) {
      await _loadOrders();
    } else {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadOrders() async {
    try {
      final shipments = await api.getShipments();
      if (!mounted) return;
      setState(() {
        _orders = shipments;
        _error = null;
        _loading = false;
      });
    } on AggregatorException catch (e) {
      if (!mounted) return;
      setState(() {
        // Show the field-level message when the aggregator sends one.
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

  Future<void> _refresh() async => _loadOrders();

  String _money(dynamic v) {
    final d = v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');
    return d == null || d == 0 ? '' : '${d.toStringAsFixed(3)} ر.ع';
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
              icon: Icons.inventory_2_rounded,
              title: 'شحناتي',
              subtitle: _orders.isEmpty ? 'تابع كل شحنة لحظة بلحظة' : '${_orders.length} شحنة',
              trailing: IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Colors.white),
                onPressed: _refresh,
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
      return const Padding(
        padding: EdgeInsets.all(16),
        child: FxSkeletonList(count: 5),
      );
    }

    if (!_isLoggedIn) {
      return FxEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'سجّل دخولك لترى شحناتك',
        message: 'برقم هاتفك فقط — نرسل لك رمز تحقق.',
        action: FxGradientButton(
          label: 'تسجيل الدخول',
          icon: Icons.login_rounded,
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const Login()),
          ),
        ),
      );
    }

    if (_error != null) {
      return FxEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'لم نتمكن من جلب شحناتك',
        message: _error!,
        action: FxGradientButton(
          label: 'حاول مجددًا',
          icon: Icons.refresh_rounded,
          onPressed: () {
            setState(() => _loading = true);
            _loadOrders();
          },
        ),
      );
    }

    if (_orders.isEmpty) {
      return const FxEmptyState(
        icon: Icons.local_shipping_outlined,
        title: 'لا شحنات بعد',
        message: 'أرسل أول شحنة من الرئيسية وستجدها هنا مع تتبّع مباشر.',
      );
    }

    final visible = _orders
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((o) => _filter == 'all' || _group(o) == _filter)
        .toList();

    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            children: [
              for (final f in _filters.entries)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(f.key == 'all'
                        ? f.value
                        : '${f.value} (${_orders.whereType<Map>().where((o) => _group(Map<String, dynamic>.from(o)) == f.key).length})'),
                    selected: _filter == f.key,
                    onSelected: (_) => setState(() => _filter = f.key),
                    selectedColor: FxColors.tint,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: _filter == f.key ? FontWeight.w800 : FontWeight.w500,
                      color: _filter == f.key ? FxColors.primaryDark : FxColors.ink,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? FxEmptyState(
                  icon: Icons.filter_list_off_rounded,
                  title: 'لا شحنات هنا',
                  message: 'لا توجد شحنات بحالة «${_filters[_filter]}».',
                )
              : RefreshIndicator(
      onRefresh: _refresh,
      color: FxColors.primary,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final o = visible[index];
          // Aggregator field names, with graceful fallbacks.
          final ref = (o['fx_reference'] ?? o['reference'] ?? o['id'] ?? '-').toString();
          final status = (o['status'] ?? o['fx_status'] ?? '').toString();
          final receiver = (o['receiver_name'] ?? '').toString();
          final to = (o['receiver_address'] ?? o['drop_address'] ?? '-').toString();
          final from = (o['sender_address'] ?? o['pickup_address'] ?? '-').toString();
          final cod = _money(o['amount_to_be_collected']);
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: s.color.withOpacity(.11),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(s.icon, size: 18, color: s.color),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(ref,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                      color: FxColors.ink)),
                              if (carrier.isNotEmpty)
                                Text(carrier,
                                    style: const TextStyle(
                                        fontSize: 11.5, color: FxColors.muted)),
                            ],
                          ),
                        ),
                        FxStatusChip(status: status),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _leg(Icons.trip_origin_rounded, FxColors.primary, from),
                    // little connector so the two legs read as a route
                    Padding(
                      padding: const EdgeInsets.only(right: 7, top: 2, bottom: 2),
                      child: Container(width: 2, height: 12, color: FxColors.line),
                    ),
                    _leg(Icons.location_on_rounded, FxColors.accent,
                        receiver.isEmpty ? to : '$receiver — $to'),
                    if (cod.isNotEmpty) ...[
                      const SizedBox(height: 11),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: FxColors.warning.withOpacity(.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.payments_rounded,
                                size: 13, color: FxColors.warning),
                            const SizedBox(width: 5),
                            Text('عند الاستلام: $cod',
                                style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: FxColors.warning)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
        ),
      ],
    );
  }

  Widget _leg(IconData icon, Color color, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 12.5, height: 1.4, color: FxColors.muted)),
          ),
        ],
      );

}
