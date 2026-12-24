import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'delivery_area_picker.dart';
import 'delivery_details_page.dart';
import 'filter_page.dart';
import 'models/lookups.dart' as lk;
import 'models/lookups.dart';
import 'selected_offer.dart';

class DeliveryOffersPage extends StatefulWidget {
  const DeliveryOffersPage({Key? key}) : super(key: key);

  @override
  State<DeliveryOffersPage> createState() => _DeliveryOffersPageState();
}

class _DeliveryOffersPageState extends State<DeliveryOffersPage> {
  // Theming
// Qased Theme
  static const Color _primary = Color(0xFF02C484);
  static const Color _darkGreen = Color(0xFF02754F);
  static const Color _background = Color(0xFFF4FAF7);
  static const Color _lightGreen = Color(0xFFE5F6EF);
  static const Color _border = Color(0xFFE2EFE8);
  static const Color _muted = Color(0xFF82968C);
  static const Color _text = Color(0xFF183D30);
  // Map
  GoogleMapController? _map;
  final Completer<GoogleMapController> _mapCompleter = Completer();
  bool _overlaysApplied = false;
  final _initial = const CameraPosition(target: LatLng(23.5880, 58.3829), zoom: 11.6);
  Set<Marker> _markers = {};
  Set<Polyline> _lines = {};
  bool _mapReady = false;
  LatLng? _pendingA, _pendingB;
  bool _mapsSafeMode = true;
  bool _showMap = false; // render map slightly later to avoid first-frame crashes
  // Pending overlays and autofit
  Set<Marker> _pendingMarkers = {};
  Set<Polyline> _pendingLines = {};
  bool _autoFit = true; // frame pickup + destination once the pins are on the map
  // Data
  Future<_VM>? _future;
  int? _selectedOptionId;
  // 👇 أضف تخزين للـ args مرة واحدة
  Map<String, dynamic>? _routeArgs;
  bool _didInit = false;

  // Carrier prices for the chosen delivery area, asked live from each carrier (get_rates)
  DeliveryArea? _area;
  String _destKey = '';            // destination the area was picked for
  Map<int, String> _quoteIds = {}; // option id → quote_id
  bool _askedForArea = false;

  // True while forwarding to the details screen with the offer picked on
  // the home screen (this screen is skipped then).
  bool _skipping = false;

  @override
  void dispose() {
    try {
      _map?.dispose();
    } catch (_) {}
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // لا تنادِي _load هنا لأننا نحتاج ModalRoute.of(context)
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInit) return;
    _didInit = true;
    // ✅ اقرأ الـ arguments هنا (آمن)
    final args = ModalRoute.of(context)?.settings.arguments;

    if (args is Map<String, dynamic>) {
      _routeArgs = args;
    } else {
      _routeArgs = null;
    }

    // ابدأ التحميل الآن
    _reload(initial: true);
    // Defer rendering the GoogleMap widget to avoid early lifecycle crashes
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 300));
      if (mounted) {
        setState(() => _showMap = true);
      }
    });
    // setState(() {});
  }

  // ✅ عدّل التوقيع ليستقبل الـ args من الخارج
  Future<_VM> _load(Map<String, dynamic>? routeArgs) async {
    // print("🚀 ENTER _load — args: $routeArgs");

    try {
      final prefs = await SharedPreferences.getInstance();
      // print("✅ SharedPreferences ready");

      // Helper converters
      double? _asDouble(dynamic v) {
        if (v == null) return null;
        if (v is num) return v.toDouble();
        if (v is String) return double.tryParse(v);
        return null;
      }

      int? _asInt(dynamic v) {
        if (v == null) return null;
        if (v is int) return v;
        if (v is num) return v.toInt();
        if (v is String) return int.tryParse(v);
        return null;
      }

      // ---- Extract pickup & destination
      Map<String, dynamic>? pickup;
      if (routeArgs?['pickup'] is Map) {
        pickup = Map<String, dynamic>.from(routeArgs!['pickup']);
      }
      final Map<String, dynamic>? dest   = (routeArgs?['destination'] as Map?)?.cast<String, dynamic>();
      // print("📦 pickup=$pickup");
      // print("📦 destination=$dest");

      // ---- Save to prefs
      if (pickup != null) {
        final lat = _asDouble(pickup['lat']);
        final lng = _asDouble(pickup['lng']);
        // print("💾 saving pickup: $lat, $lng");
        if (lat != null) await prefs.setDouble('pickup_lat', lat);
        if (lng != null) await prefs.setDouble('pickup_lng', lng);
      }
      if (dest != null) {
        final lat = _asDouble(dest['lat']);
        final lng = _asDouble(dest['lng']);
        // print("💾 saving destination: $lat, $lng");
        if (lat != null) await prefs.setDouble('destination_lat', lat);
        if (lng != null) await prefs.setDouble('destination_lng', lng);
      }

      // ---- Read combined values
      final pickupLat = _asDouble(pickup?['lat']) ?? prefs.getDouble('pickup_lat');
      final pickupLng = _asDouble(pickup?['lng']) ?? prefs.getDouble('pickup_lng');
      final destLat   = _asDouble(dest?['lat']) ?? prefs.getDouble('destination_lat');
      final destLng   = _asDouble(dest?['lng']) ?? prefs.getDouble('destination_lng');
      // print("📍 pickupLat=$pickupLat pickupLng=$pickupLng destLat=$destLat destLng=$destLng");

      // 🔹 Read filter selections (from FilterPage)
      final int? filterDeliveryTypeId = prefs.getInt('filter_delivery_type_id');
      final int? filterCourierId      = prefs.getInt('filter_courier_id');


      // Route args still have priority if passed directly
      final dtId = _asInt(routeArgs?['delivery_type_id']) ?? filterDeliveryTypeId;
      final ccId = _asInt(routeArgs?['filter_courier_id']) ?? filterCourierId;


      // ---- Delivery area (state / wilaya / area) → live carrier prices (get_rates)
      // The area belongs to one destination: a new map pin means a new area.
      _destKey = (destLat != null && destLng != null)
          ? '${destLat.toStringAsFixed(3)},${destLng.toStringAsFixed(3)}'
          : '';
      var area = await DeliveryArea.load();
      if (area != null && (prefs.getString('dest_area_for') ?? '') != _destKey) {
        area = null;
      }
      _area = area;

      List<lk.DeliveryOption> opts = [];
      List<lk.CourierCompany> couriers = [];
      Map<String, String> unavailable = {};
      String? ratesError;

      if (area != null) {
        final weight = ApiClient.estimatedWeightKg(
          prefs.getInt('filter_size_id'),
          prefs.getInt('filter_count') ?? 1,
        );
        await prefs.setDouble('shipment_weight_kg', weight);
        try {
          final rates = await api.carrierRates(area: area, weightKg: weight);
          opts = List<lk.DeliveryOption>.from(rates.options);
          couriers = rates.couriers;
          unavailable = rates.unavailable;
          _quoteIds = rates.quoteIds;
        } catch (e) {
          ratesError = e.toString().replaceFirst('Exception: ', '');
          _quoteIds = {};
        }
      }

      // ---- Cheapest first, preselected
      opts.sort((a, b) => (a.priceOmr ?? 0).compareTo(b.priceOmr ?? 0));
      final selectedId = opts.isNotEmpty ? opts.first.id : null;
      // print("💰 Selected option id=$selectedId");

      // ---- Build map overlays
      Set<Marker> markers = {};
      Set<Polyline> lines = {};
      if (pickupLat != null && pickupLng != null && destLat != null && destLng != null) {
        // print("🗺️ Building markers & polylines");
        final p1 = LatLng(pickupLat, pickupLng);
        final p2 = LatLng(destLat, destLng);
        markers = {
          Marker(
            markerId: const MarkerId('start'),
            position: p1,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
            infoWindow: InfoWindow(
              title: '📍 Pickup Location',
              snippet: '${pickup?['label'] ?? ''}\nLat: ${p1.latitude.toStringAsFixed(5)}, Lng: ${p1.longitude.toStringAsFixed(5)}',
            ),
          ),
          Marker(
            markerId: const MarkerId('end'),
            position: p2,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
            infoWindow: InfoWindow(
              title: '📦 Delivery Location',
              snippet: '${dest?['label'] ?? ''}\nLat: ${p2.latitude.toStringAsFixed(5)}, Lng: ${p2.longitude.toStringAsFixed(5)}',
            ),
          ),
        };
        // Detect extreme span (conservative thresholds)
        final double _dLon = (p1.longitude - p2.longitude).abs();
        final double _dLat = (p1.latitude  - p2.latitude ).abs();
        final bool _hugeSpan = _dLon > 120 || _dLat > 70;
        // print("🧮 route span check Δlon=$_dLon Δlat=$_dLat hugeSpan=$_hugeSpan");
        if (!_hugeSpan) {
          lines = {
            Polyline(
              polylineId: const PolylineId('route'),
              points: [p1, p2],
              width: 7,
              geodesic: true,
              color: Color(0xFF0B7285),
              startCap: Cap.roundCap,
              endCap: Cap.roundCap,
              jointType: JointType.round,
            ),
          };
        } else {
          lines = {}; // defer drawing until after user action
          // print("⚠️ Skipping initial polyline due to huge span");
        }
        // Store endpoints for optional later fit (manual or after map is stable)
        _pendingA = p1;
        _pendingB = p2;
      } else {
        // print("⚠️ Skipped map drawing — some coords are null");
      }

      if (mounted) {
        // Defer overlays until after the map widget has been created & settled
        _pendingMarkers = markers;
        _pendingLines = lines;
        if (mounted) {
          setState(() {
            _selectedOptionId = selectedId;
            // If the map already finished its setup, apply the pins now;
            // otherwise onMapCreated applies them when it's ready.
            _markers = _overlaysApplied ? markers : {};
            _lines = _overlaysApplied ? lines : {};
          });
        }
        print("✅ State updated (overlays deferred)");
      }

      print("🏁 _load completed successfully");
      print("🟢 _load finished successfully");
      return _VM(
        pickupLabel: (pickup?['label'] ?? prefs.getString('pickup_label') ?? 'البداية').toString(),
        destinationLabel: (dest?['label'] ?? prefs.getString('destination_label') ?? 'الوجهة').toString(),
        pickup: (pickupLat != null && pickupLng != null) ? LatLng(pickupLat, pickupLng) : null,
        destination: (destLat != null && destLng != null) ? LatLng(destLat, destLng) : null,
        options: opts,
        couriers: couriers,
        deliveryTypeId: dtId,
        courierCompanyId: ccId,
        area: area,
        unavailable: unavailable,
        error: ratesError,
      );
    } catch (e, st) {
      print("💥 ERROR in _load: $e");
      print(st);
      print("❌ _load crashed");
      return _VM(
        pickupLabel: 'البداية',
        destinationLabel: 'الوجهة',
        pickup: null,
        destination: null,
        options: const [],
        couriers: const [],
        deliveryTypeId: null,
        courierCompanyId: null,
        error: e.toString(),
      );
    }
  }

  /// (Re)load offers; the first time without an area, open the area picker.
  /// The first time with an area, use the offer already picked on the home
  /// screen (and skip this screen when its price still holds).
  void _reload({bool initial = false}) {
    final f = _load(_routeArgs);
    if (initial) {
      _future = f; // first build hasn't happened yet
    } else {
      setState(() => _future = f);
    }
    f.then((vm) {
      if (!mounted) return;
      if (vm.area == null) {
        if (_askedForArea) return;
        _askedForArea = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _pickArea(vm));
        return;
      }
      if (initial) _applyHomePick(vm);
    });
  }

  /// The home screen already showed these carrier rates and the person
  /// picked one. Prices here use the parcel size entered since then, so:
  /// same carrier + same price → save it and go straight to the details
  /// screen; otherwise stay here with that carrier preselected and say why.
  Future<void> _applyHomePick(_VM vm) async {
    final pick = await readHomePick();
    if (pick == null || !mounted || pick.destKey != _destKey) return;

    lk.DeliveryOption? opt;
    lk.CourierCompany? courier;
    for (final o in vm.options) {
      final c = vm.couriers.where((x) => x.id == o.courierCompanyId).toList();
      if (c.isNotEmpty && offerCarrierKey(c.first) == pick.carrierKey) {
        opt = o;
        courier = c.first;
        break;
      }
    }

    if (opt == null || courier == null) {
      _snack('الشركة التي اخترتها لا تتوفر لهذا الطرد — اختر عرضًا آخر.');
      return;
    }
    final o = opt;
    final c = courier;
    setState(() => _selectedOptionId = o.id);

    final newPrice = o.priceOmr ?? 0;
    if ((newPrice - pick.price).abs() >= 0.0005) {
      final name = c.nameAr.isNotEmpty ? c.nameAr : c.nameEn;
      _snack('تغيّر سعر $name حسب حجم الطرد: ${_priceStr(newPrice)} ر.ع');
      return;
    }

    setState(() => _skipping = true);
    await _saveOption(o, c);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pickup_label', vm.pickupLabel);
    await prefs.setString('destination_label', vm.destinationLabel);
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const DeliveryDetailsPage()),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pickArea(_VM vm) async {
    final picked = await DeliveryAreaPicker.open(
      context,
      hint: vm.destinationLabel == 'الوجهة' ? null : vm.destinationLabel,
      current: _area,
    );
    if (picked == null || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dest_area_for', _destKey);
    if (!mounted) return;
    _selectedOptionId = null;
    _reload();
  }

  Widget _areaCard(_VM vm) {
    final a = vm.area;
    return InkWell(
      onTap: () => _pickArea(vm),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: a == null ? const Color(0xFFFFF4EC) : const Color(0xFFE3F1F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: a == null ? const Color(0xFFFF6A00) : const Color(0xFFBFDDE0)),
        ),
        child: Row(
          children: [
            Icon(a == null ? Icons.add_location_alt_rounded : Icons.place_rounded,
                color: a == null ? const Color(0xFFFF6A00) : _primary, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a == null ? 'حدّد منطقة التسليم' : 'منطقة التسليم',
                    style: const TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    a == null ? 'المحافظة والولاية والمنطقة — لعرض أسعار الشركات' : a.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF10182B)),
                  ),
                ],
              ),
            ),
            Text(a == null ? 'اختيار' : 'تغيير',
                style: const TextStyle(color: _primary, fontWeight: FontWeight.w800, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _noOffers(_VM vm) {
    String msg;
    if (vm.area == null) {
      msg = 'حدّد منطقة التسليم لعرض أسعار شركات التوصيل';
    } else if (vm.error != null) {
      msg = 'تعذر جلب الأسعار: ${vm.error}';
    } else {
      msg = 'لا توجد شركة توصيل تخدم هذه المنطقة حالياً';
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
          if (vm.area != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _reload,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('تحديث الأسعار'),
            ),
          ],
        ],
      ),
    );
  }




  /// Server reasons (English) → short Arabic explanation.
  String _reasonAr(String raw) {
    final r = raw.toLowerCase();
    if (r.contains('no price rule') || r.contains('no rate')) {
      return 'لم ترسل الشركة سعراً لهذه المنطقة.';
    }
    if (r.contains('not reachable')) {
      return 'الشركة غير متاحة حالياً — لا يمكن الاتصال بها الآن.';
    }
    if (r.contains('not set up') || r.contains('no carrier account') || r.contains('integration code')) {
      return 'حساب المنصة لدى هذه الشركة غير مربوط بعد.';
    }
    if (r.contains('does not deliver')) return 'الشركة لا تخدم المنطقة المختارة.';
    if (r.contains('login failed')) return 'فشل تسجيل الدخول لدى الشركة — تحقق من رقم الهاتف وكلمة المرور.';
    if (r.contains('invalid token') || r.contains('token')) return 'رمز الدخول لدى الشركة غير صالح.';
    if (r.contains('certificate') || r.contains('curl 60')) {
      return 'تعذر الاتصال الآمن بخادم الشركة (شهادة SSL على الخادم قديمة).';
    }
    if (r.contains('connection error') || r.contains('timed out') || r.contains('ssl') ||
        r.contains('curl') || r.contains('resolve') || r.contains('connect') ||
        r.contains('no response') || r.trim() == 'http 0') {
      return 'تعذر الاتصال بخادم الشركة الآن، حاول مرة أخرى بعد قليل.';
    }
    if (r.contains('choose the delivery area')) return 'اختر منطقة التسليم أولاً.';
    return raw.isEmpty ? 'لم ترسل الشركة سعراً لهذه المنطقة.' : raw;
  }

  /// Prices are asked from the carriers each time; tap to ask again.
  Widget _pricesInfo(_VM vm) {
    return Row(
      children: [
        const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFF2E9E6B)),
        const SizedBox(width: 6),
        const Expanded(
          child: Text(
            'أسعار مباشرة من شركات التوصيل',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.w600),
          ),
        ),
        InkWell(
          onTap: _reload,
          borderRadius: BorderRadius.circular(8),
          child: const Padding(
            padding: EdgeInsets.all(4),
            child: Icon(Icons.refresh_rounded, size: 18, color: _primary),
          ),
        ),
      ],
    );
  }

  void _showUnavailable(Map<String, String> unavailable) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            children: [
              const Text('شركات بدون سعر لهذه المنطقة',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              for (final e in unavailable.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.local_shipping_outlined, size: 20, color: _primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(e.key, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                            const SizedBox(height: 2),
                            Text(_reasonAr(e.value),
                                style: const TextStyle(fontSize: 12.5, color: Colors.black87, height: 1.5)),
                            if (e.value.isNotEmpty && _reasonAr(e.value) != e.value)
                              Text(e.value,
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(fontSize: 10.5, color: Colors.black38)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _safeFitBoundsIfReady() async {
    if (_map == null || !_mapReady) {
      return;
    }
    if (_pendingA == null || _pendingB == null) {
      return;
    }

    final a = _pendingA!, b = _pendingB!;
    _pendingA = _pendingB = null;

    // First step: instant move to a safe midpoint (NO animation)
    final mid = LatLng((a.latitude + b.latitude) / 2.0, (a.longitude + b.longitude) / 2.0);
    try {
      await _map!.moveCamera(CameraUpdate.newLatLngZoom(mid, 2.8)); // world-ish zoom
    } catch (e) {
      // Optionally keep error print
      print("⚠️ moveCamera midpoint failed: $e");
    }

    // After one frame, try our defensive fit (animated)
    await Future.delayed(const Duration(milliseconds: 32));
    await _fitBounds(a, b);
  }


  Future<void> _fitBounds(LatLng a, LatLng b) async {
    // Keep error prints only
    if (_map == null) { print("⛔ _fitBounds: _map is null"); return; }

    bool _valid(LatLng p) => p.latitude.isFinite && p.longitude.isFinite;
    if (!_valid(a) || !_valid(b)) { print("🚫 _fitBounds: invalid coords"); return; }

    final dLon = (a.longitude - b.longitude).abs();
    final dLat = (a.latitude  - b.latitude ).abs();
    final crossesIDL = dLon > 180 - 0.0001;
    final hugeSpan   = dLon > 170 || dLat > 80;

    try {
      if (!crossesIDL && !hugeSpan) {
        final sw = LatLng(
          (a.latitude  < b.latitude ) ? a.latitude  : b.latitude,
          (a.longitude < b.longitude) ? a.longitude : b.longitude,
        );
        final ne = LatLng(
          (a.latitude  > b.latitude ) ? a.latitude  : b.latitude,
          (a.longitude > b.longitude) ? a.longitude : b.longitude,
        );
        await _map!.animateCamera(
          CameraUpdate.newLatLngBounds(LatLngBounds(southwest: sw, northeast: ne), 90),
        );
      } else {
        final mid = LatLng((a.latitude + b.latitude) / 2.0, (a.longitude + b.longitude) / 2.0);
        final zoom = hugeSpan ? 2.5 : 3.0;
        await _map!.animateCamera(CameraUpdate.newLatLngZoom(mid, zoom));
      }
    } catch (e, st) {
      print("💥 _fitBounds exception: $e");
      print(st);
      try {
        final mid = LatLng((a.latitude + b.latitude) / 2.0, (a.longitude + b.longitude) / 2.0);
        await _map!.animateCamera(CameraUpdate.newLatLng(mid));
      } catch (e2) {
        print("🚫 _fitBounds final fallback failed: $e2");
      }
    }
  }

  /// Same keys the home screen writes (see selected_offer.dart), with the
  /// quote that fixes this price on the server.
  Future<void> _saveOption(
      lk.DeliveryOption o,
      lk.CourierCompany courier,
      ) async {
    try {
      await saveSelectedOffer(o, courier, quoteId: _quoteIds[o.id]);
      print("✅ Selected offer saved successfully");
    } catch (e) {
      print("❌ _saveOption error: $e");
    }
  }

  String _etaTextAr(lk.DeliveryOption o) {
    final min = o.etaMinHours, max = o.etaMaxHours;
    String n(int v) => v.toString();
    if ((min ?? 0) >= 24 || (max ?? 0) >= 24) {
      final dMin = min == null ? null : (min / 24).ceil();
      final dMax = max == null ? null : (max / 24).ceil();
      if (dMin != null && dMax != null) return 'يصل خلال ${n(dMin)}–${n(dMax)} أيام';
      if (dMax != null) return 'حتى ${n(dMax)} أيام';
      if (dMin != null) return 'من ${n(dMin)} أيام';
      return '';
    }
    if (min != null && max != null) return 'يصل خلال ${n(min)}–${n(max)} ساعات';
    if (max != null) return 'حتى ${n(max)} ساعات';
    if (min != null) return 'من ${n(min)} ساعات';
    return '';
  }

  String _priceStr(double? p) {
    try{
      final v = p ?? 0;
      return v % 1 == 0 ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
    }catch(e){
      print("_priceStr");
      print(e);
      return "0.0";
    }

  }

  @override
  Widget build(BuildContext context)
  {
    print("🟢 build() called DeliveryOffersPage");
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          centerTitle: true,
          title: const Text('العروض', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w700)),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87),
            onPressed: () => Navigator.of(context).pop(),
          ),
          actions: const [
            Padding(
              padding: EdgeInsetsDirectional.only(end: 8),
              child: Icon(Icons.notifications_none, color: Colors.black54),
            ),
          ],
        ),
        body: FutureBuilder<_VM>(
          future: _future,
          builder: (context, snap) {
            print("🧱 FutureBuilder rebuild | state: ${snap.connectionState}");
            if (snap.connectionState == ConnectionState.waiting || _skipping) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              print("❌ FutureBuilder error: ${snap.error}");
              return Text('Error: ${snap.error}');
            }
            if (!snap.hasData) {
              return const Text('No data');
            }
            final vm = snap.data!;
            return Stack(
              children: [
                // Map
                Positioned.fill(
                  child: Stack(
                    children: [

                      Opacity(
                        opacity: _showMap ? 1 : 0,
                        child: Builder(
                          builder: (context) {
                            try {
                              print("🗺️ Building GoogleMap | Platform: ${Platform.operatingSystem}");
                              return GoogleMap(
                                liteModeEnabled: Platform.isAndroid ? true : false,
                                initialCameraPosition: _initial,
                                myLocationEnabled: false,
                                myLocationButtonEnabled: false,
                                zoomControlsEnabled: false,
                                markers: _markers,
                                polylines: _lines,
                                mapType: MapType.normal,
                                onMapCreated: (c) async {
                                  print("🟢 onMapCreated START");
                                  if (!mounted) return;

                                  if (!_mapCompleter.isCompleted) {
                                    _mapCompleter.complete(c);
                                  }

                                  _map = c;
                                  _mapReady = true;
                                  print("🟢 mapReady = true");

                                  // Open the pin bubbles once the pins are actually on the
                                  // map. iOS throws if a marker isn't there yet, so only
                                  // touch ids that exist and never let it crash the screen.
                                  Future.delayed(const Duration(milliseconds: 1200), () async {
                                    if (!mounted || _map == null) return;
                                    final ids = _markers.map((m) => m.markerId).toSet();
                                    for (final id in const [MarkerId('start'), MarkerId('end')]) {
                                      if (!ids.contains(id)) continue;
                                      try {
                                        await _map!.showMarkerInfoWindow(id);
                                      } catch (_) {}
                                    }
                                  });

                                  if (_overlaysApplied) return;
                                  _overlaysApplied = true;

                                  await Future.delayed(const Duration(milliseconds: 800));
                                  if (!mounted) return;

                                  try {
                                    if (mounted) {
                                      print("🟡 applying overlays safely");
                                      setState(() {
                                        _markers = _pendingMarkers;
                                        _lines = _pendingLines;
                                      });
                                    } else {
                                      print("⚠️ widget not mounted, skip setState");
                                    }
                                  } catch (e) {
                                    print("💥 setState crash in map: $e");
                                  }

                                  if (_autoFit) {
                                    _safeFitBoundsIfReady();
                                  }
                                },
                              );


                            } catch (e, st) {
                              print("💥 GoogleMap crash: $e");
                              print(st);
                              return const Center(child: Text("Map failed to load"));
                            }
                          },
                        ),
                      ),
                      if (!_showMap)
                        const ColoredBox(color: Colors.white),

                    ],
                  ),
                ),
                // Add this after the row showing pickup/destination details
                if (_showMap && _markers.length >= 2) ...[
                  Positioned(
                    right: 16,
                    top: 30,
                    // adjust based on bottom sheet height
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final mList = _markers.toList();
                        if (mList.length >= 2) {
                          final a = mList.first.position;
                          final b = mList.last.position;
                          _safeFitBoundsIfReady();
                          _fitBounds(a, b);
                          // Re‑draw line if the span was skipped initially
                          final double _dLon = (a.longitude - b.longitude).abs();
                          final double _dLat = (a.latitude  - b.latitude ).abs();
                          final bool _hugeSpan = _dLon > 120 || _dLat > 70;
                          if (_hugeSpan) {
                            setState(() {
                              _lines = {
                                Polyline(
                                  polylineId: const PolylineId('route'),
                                  points: [a, b],
                                  width: 7,
                                  geodesic: true,
                                  color: Color(0xFF0B7285),
                                  startCap: Cap.roundCap,
                                  endCap: Cap.roundCap,
                                  jointType: JointType.round,
                                ),
                              };
                            });
                          }
                        }
                      },
                      icon: const Icon(Icons.center_focus_strong, size: 16),
                      label: const Text('Fit route', style: TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        elevation: 2,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                // Bottom sheet style panel
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                      boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 14, offset: Offset(0, -4))],
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Header line
                          Row(
                            children: [
                              InkWell(
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const FilterPage(),
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F3F1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Center(
                                    child: Icon(
                                      Icons.more_horiz,
                                      size: 18,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 20),
                              Expanded(
                                child: Text(
                                  'من',
                                  maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(  fontSize: 10,color: Colors.grey ,fontWeight: FontWeight.w700),
                                  textAlign: TextAlign.right,

                                ),
                              ),
                              // const SizedBox(width: 2),
                              // const Icon(Icons.swap_horiz, color:_primary, size: 18),
                              const SizedBox(width: 20),
                              Expanded(
                                child: Text(
                                  'الى',
                                  maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(   fontSize: 10, color: Colors.grey , fontWeight: FontWeight.w700 ),
                                  textAlign: TextAlign.right,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              Image.asset(
                                width: 35,   // adjust size here
                                height: 35,
                                'assets/images/from_icon.png',
                                fit: BoxFit.contain,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      vm.pickupLabel,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _primary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                      ),
                                      textAlign: TextAlign.right,
                                    ),

                                    if (vm.pickup != null)
                                      Text(
                                        'lat: ${vm.pickup!.latitude.toStringAsFixed(5)}, '
                                            'lon ${vm.pickup!.longitude.toStringAsFixed(5)}',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey,
                                        ),
                                        textAlign: TextAlign.right,
                                      ),
                                  ],
                                ),
                              ),

                              const SizedBox(width: 10),

                              Image.asset(
                                'assets/images/to_icon.png',
                                width: 35,
                                height: 35,
                                fit: BoxFit.contain,
                              ),

                              const SizedBox(width: 8),

                              /// DESTINATION
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      vm.destinationLabel,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _primary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 11,
                                      ),
                                      textAlign: TextAlign.right,
                                    ),

                                    if (vm.destination != null)
                                      Text(
                                        'lat: ${vm.destination!.latitude.toStringAsFixed(5)}, '
                                            'lon:${vm.destination!.longitude.toStringAsFixed(5)}',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey,
                                        ),
                                        textAlign: TextAlign.right,
                                      ),
                                  ],
                                ),
                              ),


                            ],
                          ),
                          const SizedBox(height: 10),
                          _areaCard(vm),
                          if (vm.area != null && vm.options.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _pricesInfo(vm),
                          ],
                          const SizedBox(height: 12),

                          // Offers scroller
                          SizedBox(
                            height: 170,
                            child: vm.options.isEmpty
                                ? _noOffers(vm)
                                : ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: vm.options.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 12),
                              itemBuilder: (_, i) {
                                final o = vm.options[i];
                                final selected = _selectedOptionId == o.id;

                                final subtitle = (o.subtitleAr?.trim().isNotEmpty ?? false)
                                    ? o.subtitleAr!.trim()
                                    : _etaTextAr(o);

                                final badge = (o.badgeAr != null && o.badgeAr!.trim().isNotEmpty)
                                    ? o.badgeAr!.trim()
                                    : _etaTextAr(o);

                                final badgeClr = o.badgeColor ?? const Color(0xFF3FA8B5);
                                final priceStr = _priceStr(o.priceOmr);

                                final courier = vm.couriers.firstWhere(
                                      (c) => c.id == o.courierCompanyId,
                                  orElse: () => lk.CourierCompany(
                                    id: 0,
                                    code: '',
                                    nameAr: '',
                                    nameEn: '',
                                    logoUrl: null,
                                  ),
                                );


                                final logoUrl = courier.logoUrl;
                                final hasNetworkLogo = logoUrl != null && logoUrl.trim().isNotEmpty;
                                return SizedBox(
                                  width: 150,
                                  child: _OfferCard(
                                    brandImageUrl: hasNetworkLogo ? logoUrl : null,
                                    brandAsset: hasNetworkLogo ? null : 'assets/images/placeholder_logo.png',
                                    badge: badge,
                                    badgeColor: badgeClr,
                                    subtitle: subtitle,
                                    price: priceStr,
                                    brandText: (courier.nameAr.isNotEmpty ? courier.nameAr : courier.nameEn),
                                    isSelected: selected,
                                    onTap: () {
                                      setState(() {
                                        _selectedOptionId = o.id;
                                      });
                                    },
                                  ),
                                );
                              },
                            ),
                          ),
                          if (vm.unavailable.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: () => _showUnavailable(vm.unavailable),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    const Icon(Icons.info_outline_rounded, size: 15, color: Colors.black45),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'غير متاح: ${vm.unavailable.keys.join('، ')} — اضغط لمعرفة السبب',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11, color: Colors.black54),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),

                          // Continue
                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primary,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                elevation: 0,
                              ),
                              onPressed: (_selectedOptionId == null || vm.area == null)
                                  ? null
                                  : () async {
                                final vm2 = snap.data!;
                                final opt = vm2.options.firstWhere((e) => e.id == _selectedOptionId);

                                final courier = vm2.couriers.firstWhere(
                                      (c) => c.id == opt.courierCompanyId,
                                  orElse: () => lk.CourierCompany(
                                    id: 0,
                                    code: '',
                                    nameAr: '',
                                    nameEn: '',
                                    logoUrl: null,
                                  ),
                                );

                                await _saveOption(opt, courier);
                                print ("Save pickup & destination labels");
                                // Save pickup & destination labels
                                final prefs = await SharedPreferences.getInstance();
                                await prefs.setString('pickup_label', vm2.pickupLabel);
                                await prefs.setString('destination_label', vm2.destinationLabel);
                                print (vm2.pickupLabel);
                                print (vm2.destinationLabel);

                                if (!mounted) return;

                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const DeliveryDetailsPage(),
                                  ),
                                );
                              },
                              child: const Text('متابعة', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),

      ),
    );
  }
}

// Offer Card widget
class _OfferCard extends StatelessWidget {
  final String? brandImageUrl;
  final String? brandAsset;
  final String subtitle;
  final String price;
  final String? badge;
  final Color? badgeColor;
  final VoidCallback onTap;
  final String? brandText;
  final bool isSelected;

  const _OfferCard({
    required this.subtitle,
    required this.price,
    required this.onTap,
    required this.isSelected,
    this.brandAsset,
    this.brandImageUrl,
    this.badge,
    this.badgeColor,
    this.brandText,
    Key? key,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    const kPrimary = Color(0xF90B7285);

    Widget logoWidget() {
      if (brandImageUrl != null && brandImageUrl!.isNotEmpty) {
        return SizedBox(
          height: 46,
          width: 46,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(
              brandImageUrl!,
              fit: BoxFit.contain,
              cacheWidth: 100,
              cacheHeight: 100,
              errorBuilder: (_, __, ___) => Image.asset(
                brandAsset ?? 'assets/images/logo.png',
                fit: BoxFit.contain,
              ),
            ),
          ),
        );
      } else if (brandAsset != null && brandAsset!.isNotEmpty) {
        return SizedBox(
          height: 26,
          width: 26,
          child: Image.asset(
            brandAsset!,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) =>
            const Icon(Icons.local_shipping, size: 22, color: Color(0xFF0B7285)),
          ),
        );
      }
      return const Icon(Icons.local_shipping, size: 22, color: Color(0xFF0B7285));
    }

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF085E6E)
                : const Color(0xFFDCE1DD),
            width: isSelected ? 2.2 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                logoWidget(),
                if (isSelected)
                  Container(
                    height: 22,
                    width: 22,
                    decoration: const BoxDecoration(
                      color: Color(0xFF085E6E),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // Courier company name
            Text(
              (brandText ?? '').trim().isNotEmpty
                  ? brandText!.trim()
                  : 'شركة التوصيل',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF085E6E),
              ),
            ),

            const SizedBox(height: 4),

            Flexible(
              fit: FlexFit.loose,
              child: Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.black87,
                ),
              ),
            ),

            const SizedBox(height: 2),

            Row(
              children: [
                Text(
                  price,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 24,
                    color: kPrimary,
                  ),
                ),
                Text(
                  ' ريال',
                  style: TextStyle(
                      fontSize: 12,
                      color: kPrimary
                  ),
                ),
              ],
            ),

            if (badge != null && badge!.isNotEmpty) ...[
              const SizedBox(height:2),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color:(badgeColor ?? const Color(0xFF3FA8B5)).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: badgeColor ?? const Color(0xFF3FA8B5),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// View model
class _VM {
  final String pickupLabel;
  final String destinationLabel;
  final LatLng? pickup;
  final LatLng? destination;
  final List<lk.DeliveryOption> options;
  final List<lk.CourierCompany> couriers;
  final int? deliveryTypeId;
  final int? courierCompanyId;
  final DeliveryArea? area;
  final Map<String, String> unavailable;
  final String? error;

  _VM({
    required this.pickupLabel,
    required this.destinationLabel,
    required this.pickup,
    required this.destination,
    required this.options,
    required this.couriers,
    required this.deliveryTypeId,
    required this.courierCompanyId,
    this.area,
    this.unavailable = const {},
    this.error,
  });
}