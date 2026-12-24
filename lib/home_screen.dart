import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:qased_app/pickup_select_page.dart' show PickupSearchPagePhoton;
import 'login.dart';
import 'side_menu.dart';
import 'destination_search.dart'
    show DestinationSearchPagePhoton, PlaceResult, DestinationLocation, saveDestinationToPrefs;
import 'filter_confirme.dart';
import 'notifications_page.dart';
import 'api_client.dart';
import 'delivery_area_picker.dart';
import 'models/lookups.dart';
import 'selected_offer.dart';
import 'ui/fx_ui.dart';

// --- Local models/persistence helpers ---
class PickupLocation {
  final double lat;
  final double lng;
  final String label;
  const PickupLocation(this.lat, this.lng, this.label);

  LatLng toLatLng() => LatLng(lat, lng);

  String toPrefsString() => '$lat|$lng|$label';

  static PickupLocation? fromPrefsString(String s) {
    try {
      final i = s.indexOf('|');
      final j = s.indexOf('|', i + 1);
      if (i == -1 || j == -1) return null;
      final la = double.parse(s.substring(0, i));
      final ln = double.parse(s.substring(i + 1, j));
      final lb = s.substring(j + 1);
      return PickupLocation(la, ln, lb);
    } catch (_) {
      return null;
    }
  }
}

/// Muted map style: hides POI clutter so the route and the two pins read first.
const String _kMapStyle = '''
[
  {"featureType":"poi","stylers":[{"visibility":"off"}]},
  {"featureType":"transit","stylers":[{"visibility":"off"}]},
  {"featureType":"road","elementType":"labels.icon","stylers":[{"visibility":"off"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#cfe3e6"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#f1f3f1"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#ffffff"}]},
  {"featureType":"road.highway","elementType":"geometry","stylers":[{"color":"#e3e8e4"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#6b7480"}]}
]
''';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  GoogleMapController? _map;
  LatLng? _myLatLng;
  LatLng? _destLatLng;
  bool _isLoggedIn = false;
  String? _userName;
  int? _userId;
  String? _userPhone;

  String _locLabel = 'جارِ تحديد موقعك…';
  String? _destLabel;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  static const _kGmapKey = 'AIzaSyB68krdnkgySmIFCb4gM14l2eGSK7n5Gk4';

  /// Space the bottom panel covers, so Google's logo and the camera framing
  /// stay above it.
  static const double _sheetReserve = 420;

  // Created in initState (not lazily), so dispose() never builds a new
  // ticker while the screen is being torn down.
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulse;

  final _initialCamera = const CameraPosition(target: LatLng(23.5880, 58.3829), zoom: 12.2);

  bool _isLoading = true;
  String? _error;
  bool _isRouting = false;

  bool _pickMode = false;
  LatLng? _cameraCenter;

  PickupLocation? _pickup;

  Set<Marker> _markers = {};
  Set<Polyline> _polylines = {};

  String? _routeDistanceText;
  String? _routeDurationText;

  late Future<Lookups> _lkpFuture;
  int? _selectedOptionId;

  // ── Real carrier prices for the chosen destination ──────────────────
  // Same source as the offers screen (POST /shipments/rates → pricing_rules),
  // so once «من» and «إلى» are set the price picked here is the real one.
  DeliveryArea? _area;
  String _destKey = '';                 // destination the rates belong to
  bool _ratesLoading = false;
  String? _ratesError;
  List<DeliveryOption> _rateOptions = [];
  List<CourierCompany> _rateCouriers = [];
  Map<int, String> _quoteIds = {};      // option id → quote_id
  Map<String, String> _unavailable = {};
  DateTime? _pricesUpdatedAt;
  bool _pricesStale = false;
  bool _pricesLive = false;
  double _weightKg = 1;

  /// Destination chosen and its area known → show carrier rates, not the
  /// generic estimates from lookups.
  bool get _usingRates => _destLatLng != null && _area != null;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();
    _pulse = CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeOut);
    _checkLogin();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initLocation());
    _lkpFuture = _fetchLookups();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPickupFromPrefs());
  }

  /// Reads a saved value without throwing if it was stored with another type
  /// (older logins saved user_id as a String; getInt would throw on it).
  static int? _readInt(SharedPreferences prefs, String key) {
    final v = prefs.get(key);
    if (v is int) return v;
    if (v != null) return int.tryParse(v.toString());
    return null;
  }

  static String? _readString(SharedPreferences prefs, String key) {
    final v = prefs.get(key);
    return v?.toString();
  }

  Future<void> _checkLogin() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      final loggedIn = prefs.get('is_logged_in') == true;
      setState(() {
        _isLoggedIn = loggedIn;
        _userName = loggedIn ? _readString(prefs, 'user_name') : null;
        _userId = loggedIn ? _readInt(prefs, 'user_id') : null;
        _userPhone = loggedIn ? _readString(prefs, 'user_phone') : null;
      });

      // Guests (skipped login): nothing to fetch from the server.
      if (!loggedIn) return;

      // Name / phone from the server (fixes sessions that saved no name at
      // login), so the greeting, side menu and sender details are filled.
      final name = await api.refreshProfile();
      if (name == null || !mounted) return;
      final fresh = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _userName = name;
        _userPhone = _readString(fresh, 'user_phone') ?? _userPhone;
      });
    } catch (e, st) {
      debugPrint('Home: could not read login state: $e\n$st');
    }
  }

  /// Re-runs the lookups request. The work starts outside setState; setState
  /// only swaps in the new Future (its callback must not return a Future).
  /// Wraps getLookups so an error thrown before the request starts (e.g. no
  /// token for a guest) lands in the FutureBuilder instead of crashing.
  Future<Lookups> _fetchLookups() async => api.getLookups();

  void _reloadLookups() {
    final next = _fetchLookups();
    setState(() {
      _lkpFuture = next;
    });
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _map?.dispose();
    super.dispose();
  }

  // ════════════════════════════════════════════════════════════════════
  // Carrier rates for the destination
  // ════════════════════════════════════════════════════════════════════

  /// Same key the offers screen uses to tie an area to a destination.
  String _keyFor(LatLng p) => '${p.latitude.toStringAsFixed(3)},${p.longitude.toStringAsFixed(3)}';

  void _clearRates(String key) {
    setState(() {
      _destKey = key;
      _area = null;
      _ratesLoading = false;
      _ratesError = null;
      _rateOptions = [];
      _rateCouriers = [];
      _quoteIds = {};
      _unavailable = {};
      _pricesUpdatedAt = null;
      _pricesStale = false;
      _pricesLive = false;
      _selectedOptionId = null;
    });
  }

  /// After «إلى» is set: make sure the destination has a delivery area
  /// (state → wilaya → area), then fetch every carrier's price for it.
  Future<void> _loadRatesForDestination({bool askForArea = true}) async {
    final dest = _destLatLng;
    if (dest == null || !mounted) return;
    final key = _keyFor(dest);
    _clearRates(key);

    final prefs = await SharedPreferences.getInstance();
    // The offers / summary screens read these; keep them in step with the map.
    await prefs.setDouble('destination_lat', dest.latitude);
    await prefs.setDouble('destination_lng', dest.longitude);
    await prefs.setString('destination_label', _destLabel ?? '');

    var area = await DeliveryArea.load();
    if (area != null && (prefs.getString('dest_area_for') ?? '') != key) area = null;

    if (area == null && askForArea) {
      if (!mounted) return;
      final hint = (_destLabel ?? '').trim();
      final picked = await DeliveryAreaPicker.open(
        context,
        hint: hint.isEmpty ? null : hint,
        current: null,
      );
      if (picked != null) {
        await prefs.setString('dest_area_for', key);
        area = await DeliveryArea.load();
      }
    }
    if (!mounted || _destKey != key) return; // destination changed meanwhile

    final weight = ApiClient.estimatedWeightKg(
      prefs.getInt('filter_size_id'),
      prefs.getInt('filter_count') ?? 1,
    );
    await prefs.setDouble('shipment_weight_kg', weight);
    if (!mounted || _destKey != key) return;

    setState(() {
      _area = area;
      _weightKg = weight;
      _ratesLoading = area != null;
    });
    if (area == null) return;

    try {
      final rates = await api.carrierRates(area: area, weightKg: weight);
      if (!mounted || _destKey != key) return;
      final opts = List<DeliveryOption>.from(rates.options)
        ..sort((a, b) => (a.priceOmr ?? 0).compareTo(b.priceOmr ?? 0));
      setState(() {
        _rateOptions = opts;
        _rateCouriers = List<CourierCompany>.from(rates.couriers);
        _quoteIds = Map<int, String>.from(rates.quoteIds);
        _unavailable = Map<String, String>.from(rates.unavailable);
        _pricesUpdatedAt = rates.pricesUpdatedAt;
        _pricesStale = rates.stale;
        _pricesLive = rates.live;
        _selectedOptionId = opts.isNotEmpty ? opts.first.id : null; // cheapest
        _ratesLoading = false;
      });
    } catch (e) {
      if (!mounted || _destKey != key) return;
      setState(() {
        _ratesError = e.toString().replaceFirst('Exception: ', '');
        _ratesLoading = false;
      });
    }
  }

  Future<void> _changeArea() async {
    final dest = _destLatLng;
    if (dest == null) return;
    final hint = (_destLabel ?? '').trim();
    final picked = await DeliveryAreaPicker.open(
      context,
      hint: hint.isEmpty ? null : hint,
      current: _area,
    );
    if (picked == null || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dest_area_for', _keyFor(dest));
    await _loadRatesForDestination(askForArea: false);
  }

  List<DeliveryOption> _optionsFrom(Lookups? lk) =>
      _usingRates ? _rateOptions : (lk?.options ?? const <DeliveryOption>[]);

  List<CourierCompany> _couriersFrom(Lookups? lk) =>
      _usingRates ? _rateCouriers : (lk?.couriers ?? const <CourierCompany>[]);

  // ════════════════════════════════════════════════════════════════════
  // Map
  // ════════════════════════════════════════════════════════════════════

  // Pickup is shown by the pulsing dot; only the destination gets a pin.
  void _updateMarkers() {
    final newMarkers = <Marker>{};
    if (_destLatLng != null) {
      newMarkers.add(Marker(
        markerId: const MarkerId('destination'),
        position: _destLatLng!,
        infoWindow: InfoWindow(title: 'الوجهة', snippet: _destLabel ?? ''),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
      ));
    }
    if (!mounted) return;
    setState(() {
      _markers = newMarkers;
    });
  }

  Future<void> _drawRoute(LatLng origin, LatLng destination) async {
    // Same spot (e.g. both areas only found at wilaya level): nothing to draw.
    final gap = Geolocator.distanceBetween(
        origin.latitude, origin.longitude, destination.latitude, destination.longitude);
    if (gap < 150) {
      if (!mounted) return;
      setState(() {
        _polylines = {};
        _routeDistanceText = null;
        _routeDurationText = null;
        _isRouting = false;
      });
      await _goTo(destination, zoom: 14);
      _toast('الاستلام والتسليم في نفس النقطة تقريبًا على الخريطة. حرّك نقطة الاستلام من «حدّد على الخريطة» لرسم المسار.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _isRouting = true;
      _routeDistanceText = null;
      _routeDurationText = null;
    });
    try {
      // Routes API (computeRoutes). The legacy Directions API can't be
      // enabled on new Google Cloud projects. Enable "Routes API" for this key.
      final res = await http
          .post(
        Uri.parse('https://routes.googleapis.com/directions/v2:computeRoutes'),
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Key': _kGmapKey,
          'X-Goog-FieldMask': 'routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline',
        },
        body: jsonEncode({
          'origin': {
            'location': {
              'latLng': {'latitude': origin.latitude, 'longitude': origin.longitude}
            }
          },
          'destination': {
            'location': {
              'latLng': {'latitude': destination.latitude, 'longitude': destination.longitude}
            }
          },
          'travelMode': 'DRIVE',
          'languageCode': 'ar',
        }),
      )
          .timeout(const Duration(seconds: 10));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final routes = data['routes'] as List?;

      if (res.statusCode != 200 || routes == null || routes.isEmpty) {
        // 403: the key isn't allowed to call the Routes API (enable it in
        // Google Cloud). No routes: no road between the points — e.g. the
        // simulator's default location is in California.
        debugPrint('Routes API: ${res.statusCode} - ${data['error']?['message'] ?? 'no route'}');
        await _drawStraightLine(origin, destination);
        return;
      }

      final route = routes.first as Map<String, dynamic>;
      final points = _decodePolyline((route['polyline']?['encodedPolyline'] ?? '') as String);
      if (points.length < 2) {
        await _drawStraightLine(origin, destination);
        return;
      }

      String? distanceText;
      String? durationText;
      final meters = (route['distanceMeters'] as num?)?.toDouble();
      if (meters != null) {
        distanceText = meters >= 1000
            ? '${(meters / 1000).toStringAsFixed(meters < 10000 ? 1 : 0)} كم'
            : '${meters.round()} م';
      }
      // duration comes as "1234s"
      final secs = int.tryParse((route['duration'] ?? '').toString().replaceAll('s', ''));
      if (secs != null) {
        final mins = (secs / 60).round();
        durationText = mins >= 60 ? '${mins ~/ 60} س ${mins % 60} د' : '$mins د';
      }

      if (!mounted) return;
      setState(() {
        _polylines = {
          Polyline(
            polylineId: const PolylineId('route'),
            points: points,
            color: FxColors.ink,
            width: 5,
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
            jointType: JointType.round,
          ),
        };
        _routeDistanceText = distanceText;
        _routeDurationText = durationText;
        _isRouting = false;
      });

      await _fitBoth(origin, destination);
    } catch (e) {
      debugPrint('Route drawing failed: $e');
      await _drawStraightLine(origin, destination);
    }
  }

  /// When Google can't give a road route, still show the trip: a dashed
  /// straight line, the straight-line distance, and both points in view.
  Future<void> _drawStraightLine(LatLng origin, LatLng destination) async {
    if (!mounted) return;
    final meters = Geolocator.distanceBetween(
      origin.latitude, origin.longitude, destination.latitude, destination.longitude,
    );
    final km = meters / 1000;
    setState(() {
      _polylines = {
        Polyline(
          polylineId: const PolylineId('route'),
          points: [origin, destination],
          color: FxColors.ink,
          width: 4,
          geodesic: true,
          patterns: [PatternItem.dash(18), PatternItem.gap(10)],
        ),
      };
      _routeDistanceText = km >= 1 ? '≈ ${km.toStringAsFixed(km < 10 ? 1 : 0)} كم' : '≈ ${meters.round()} م';
      _routeDurationText = null;
      _isRouting = false;
    });

    // Points thousands of km apart almost always mean the simulator's
    // default location (California) — say so instead of a cryptic error.
    if (km > 1500) {
      _toast('موقع الاستلام بعيد جدًا (موقع المحاكي الافتراضي؟). حدّد نقطة الاستلام في عُمان.');
    }
    await _fitBoth(origin, destination);
  }

  Future<void> _fitBoth(LatLng a, LatLng b) async {
    if (_map == null) return;
    try {
      final bounds = LatLngBounds(
        southwest: LatLng(a.latitude < b.latitude ? a.latitude : b.latitude,
            a.longitude < b.longitude ? a.longitude : b.longitude),
        northeast: LatLng(a.latitude > b.latitude ? a.latitude : b.latitude,
            a.longitude > b.longitude ? a.longitude : b.longitude),
      );
      await _map!.animateCamera(CameraUpdate.newLatLngBounds(bounds, 70));
    } catch (_) {}
  }

  List<LatLng> _decodePolyline(String encoded) {
    final List<LatLng> points = [];
    int index = 0;
    final int len = encoded.length;
    int lat = 0, lng = 0;
    while (index < len) {
      int b, shift = 0, result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lat += ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      shift = 0;
      result = 0;
      do {
        b = encoded.codeUnitAt(index++) - 63;
        result |= (b & 0x1f) << shift;
        shift += 5;
      } while (b >= 0x20);
      lng += ((result & 1) != 0 ? ~(result >> 1) : (result >> 1));
      points.add(LatLng(lat / 1e5, lng / 1e5));
    }
    return points;
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  // --- Persistence helpers ---
  Future<void> _persistPickup(PickupLocation p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pickup_location', p.toPrefsString());
    if (!mounted) return;
    setState(() {
      _pickup = p;
    });
  }

  Future<void> _loadPickupFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final s = prefs.getString('pickup_location');
    if (s == null) return;
    final p = PickupLocation.fromPrefsString(s);
    if (p == null || !mounted) return;
    setState(() {
      _pickup = p;
      _myLatLng ??= p.toLatLng();
      if (_locLabel == 'جارِ تحديد موقعك…') _locLabel = p.label;
    });
    _updateMarkers();
  }

  // ----- LOCATION -----
  Future<void> _initLocation() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _setLocationError('خدمة الموقع متوقفة. فعّلها من الإعدادات.');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied) {
        _setLocationError('لم تسمح بالوصول للموقع. حدّد نقطة الاستلام يدويًا.');
        return;
      }
      if (perm == LocationPermission.deniedForever) {
        _setLocationError('إذن الموقع مرفوض. فعّله من إعدادات التطبيق.');
        return;
      }

      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best,
          timeLimit: const Duration(seconds: 6),
        );
      } on TimeoutException {
        pos = await Geolocator.getLastKnownPosition();
      }
      if (pos == null) {
        _setLocationError('لم نتمكن من تحديد موقعك الآن.');
        return;
      }

      _myLatLng = LatLng(pos.latitude, pos.longitude);
      await _reverseGeocode(_myLatLng!);
      await _persistPickup(PickupLocation(_myLatLng!.latitude, _myLatLng!.longitude, _locLabel));
      _updateMarkers();
      if (!mounted) return;
      setState(() {
        _isLoading = false;
      });

      await _goTo(_myLatLng!, zoom: 16);
      if (_destLatLng != null && _polylines.isEmpty) {
        await _drawRoute(_myLatLng!, _destLatLng!);
      }
    } catch (e) {
      _setLocationError('لم نتمكن من تحديد موقعك: $e');
    }
  }

  void _setLocationError(String message) {
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _error = message;
    });
  }

  Future<void> _reverseGeocode(LatLng p) async {
    try {
      final list = await placemarkFromCoordinates(p.latitude, p.longitude);
      if (!mounted) return;
      if (list.isNotEmpty) {
        final pm = list.first;
        final parts = [pm.subLocality, pm.locality, pm.street]
            .where((e) => (e ?? '').trim().isNotEmpty)
            .map((e) => e!.trim());
        if (parts.isNotEmpty) {
          setState(() {
            _locLabel = parts.join('، ');
          });
        }
      }
    } catch (_) {}
  }

  void _enterPickOnMapMode() {
    setState(() {
      _pickMode = true;
      _cameraCenter = _myLatLng;
    });
  }

  void _exitPickOnMapMode() {
    if (!mounted) return;
    setState(() {
      _pickMode = false;
    });
  }

  Future<void> _goTo(LatLng latLng, {double zoom = 16}) async {
    if (_map == null) return;
    await _map!.animateCamera(
      CameraUpdate.newCameraPosition(CameraPosition(target: latLng, zoom: zoom)),
    );
  }

  Future<void> _ensurePickupSaved() async {
    if (_myLatLng == null) return;
    await _persistPickup(PickupLocation(_myLatLng!.latitude, _myLatLng!.longitude, _locLabel));
  }

  /// Opens the destination picker. Returns true if a destination was chosen.
  /// A new destination means new prices: its area is asked for and the
  /// carriers' rates are loaded right here on the home screen.
  Future<bool> _openPlaceSearch() async {
    await _ensurePickupSaved();
    if (!mounted) return false;
    final picked = await Navigator.of(context).push<PlaceResult>(
      MaterialPageRoute(
        builder: (_) => const DestinationSearchPagePhoton(),
        settings: RouteSettings(arguments: {
          'pickup': _pickup == null
              ? null
              : {'lat': _pickup!.lat, 'lng': _pickup!.lng, 'label': _pickup!.label},
        }),
      ),
    );
    if (picked == null || !mounted) return false;

    _destLatLng = LatLng(picked.lat, picked.lng);
    _destLabel = picked.title.isNotEmpty ? picked.title : picked.address;
    _updateMarkers();

    if (_myLatLng != null) {
      await _drawRoute(_myLatLng!, _destLatLng!);
    } else {
      await _goTo(_destLatLng!, zoom: 15);
      _toast('سنرسم المسار فور تحديد موقعك');
    }

    await _loadRatesForDestination();
    return true;
  }

  /// Hands pickup + destination (and the offer picked here) to the booking
  /// flow: parcel details → sender/receiver → summary. When the offer came
  /// from the real carrier rates, the offers screen skips itself (as long as
  /// the price is still the same for the parcel entered).
  Future<void> _continue(Lookups? lookups) async {
    if (_destLatLng == null) {
      await _openPlaceSearch();
      return;
    }
    if (_myLatLng == null) {
      _toast('حدّد نقطة الاستلام أولًا');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('pickup_lat', _myLatLng!.latitude);
    await prefs.setDouble('pickup_lng', _myLatLng!.longitude);
    await prefs.setString('pickup_label', _locLabel);
    await prefs.setDouble('destination_lat', _destLatLng!.latitude);
    await prefs.setDouble('destination_lng', _destLatLng!.longitude);
    await prefs.setString('destination_label', _destLabel ?? '');
    final dest = DestinationLocation(_destLatLng!.latitude, _destLatLng!.longitude, _destLabel ?? '');
    await saveDestinationToPrefs(dest);

    // New booking: drop the previous one's carrier/offer first. (A stale
    // selected_carrier_id once sent Nool while the screen showed MagicDeliver.)
    await clearHomePick();
    await clearSelectedOffer();
    if (_selectedOptionId != null) {
      final opts = _optionsFrom(lookups).where((x) => x.id == _selectedOptionId).toList();
      if (opts.isNotEmpty) {
        final o = opts.first;
        final c = _couriersFrom(lookups).where((x) => x.id == o.courierCompanyId).toList();
        if (c.isNotEmpty) {
          if (_usingRates) {
            // Real carrier price → saved like the offers screen saves it.
            await saveSelectedOffer(o, c.first, quoteId: _quoteIds[o.id]);
            await rememberHomePick(HomeOfferPick(
              carrierKey: offerCarrierKey(c.first),
              price: o.priceOmr ?? 0,
              destKey: _destKey,
            ));
          } else {
            // Generic estimate: only remember the carrier.
            await prefs.setInt('selected_courier_id', c.first.id);
            await prefs.setString(
                'selected_courier_name', c.first.nameAr.isNotEmpty ? c.first.nameAr : c.first.nameEn);
            await prefs.setString('selected_courier_logo', c.first.logoUrl ?? '');
            if ((c.first.carrierId ?? '').isNotEmpty) {
              await prefs.setString('selected_carrier_id', c.first.carrierId!);
            }
          }
        }
      }
    }

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const FilterConfirme(),
        settings: RouteSettings(arguments: {
          'pickup': {'lat': _myLatLng!.latitude, 'lng': _myLatLng!.longitude, 'label': _locLabel},
          'destination': dest,
        }),
      ),
    );
  }

  void _showEditLocationSheet() {
    showModalBottomSheet(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text('نقطة الاستلام', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              ListTile(
                leading: const Icon(Icons.my_location_rounded, color: FxColors.primary),
                title: const Text('موقعي الحالي'),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await _initLocation();
                },
              ),
              ListTile(
                leading: const Icon(Icons.search_rounded, color: FxColors.primary),
                title: const Text('اختر المحافظة والولاية والمنطقة'),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  final r = await Navigator.of(context).push<Map<String, dynamic>>(
                    MaterialPageRoute(builder: (_) => const PickupSearchPagePhoton()),
                  );
                  if (r == null || !mounted) return;
                  setState(() {
                    _myLatLng = LatLng((r['lat'] as num).toDouble(), (r['lng'] as num).toDouble());
                    _locLabel = (r['label'] ?? '').toString();
                  });
                  await _persistPickup(PickupLocation(_myLatLng!.latitude, _myLatLng!.longitude, _locLabel));
                  _updateMarkers();
                  if (!mounted) return;

                  // Straight on to «إلى»: pick the destination area next.
                  final pickedDest = await _openPlaceSearch();
                  if (pickedDest || !mounted) return; // route + rates already done

                  // Backed out of the destination screen: keep the old one.
                  if (_destLatLng != null) {
                    await _drawRoute(_myLatLng!, _destLatLng!);
                  } else {
                    await _goTo(_myLatLng!, zoom: 14);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.pin_drop_outlined, color: FxColors.primary),
                title: const Text('حدّد على الخريطة'),
                subtitle: const Text('حرّك الخريطة ثم اضغط "تثبيت الموقع"'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _enterPickOnMapMode();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _etaTextAr(DeliveryOption o) {
    final min = o.etaMinHours, max = o.etaMaxHours;
    if ((min ?? 0) >= 24 || (max ?? 0) >= 24) {
      final dMin = min == null ? null : (min / 24).ceil();
      final dMax = max == null ? null : (max / 24).ceil();
      if (dMin != null && dMax != null) return 'خلال $dMin–$dMax أيام';
      if (dMax != null) return 'حتى $dMax أيام';
      if (dMin != null) return 'من $dMin أيام';
      return '';
    }
    if (min != null && max != null) return 'خلال $min–$max ساعات';
    if (max != null) return 'حتى $max ساعات';
    if (min != null) return 'من $min ساعات';
    return '';
  }

  String _dateAr(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _kg(double w) => w % 1 == 0 ? w.toStringAsFixed(0) : w.toStringAsFixed(1);

  String get _firstName {
    final n = (_userName ?? '').trim();
    // 'مستخدم' is the placeholder login saves when the account has no name.
    if (n.isEmpty || n == 'مستخدم') return '';
    return n.split(RegExp(r'\s+')).first;
  }

  // ════════════════════════════════════════════════════════════════════
  // UI
  // ════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        key: _scaffoldKey,
        backgroundColor: FxColors.surface,
        drawerEnableOpenDragGesture: true,
        drawerEdgeDragWidth: 140,
        drawer: SideMenu(
          isLoggedIn: _isLoggedIn,
          userName: _userName,
          userPhone: _userPhone,
          onLogout: () async {
            final prefs = await SharedPreferences.getInstance();

            await prefs.clear();
            await api.logout();

            if (!mounted) return;

            setState(() {
              _isLoggedIn = false;
              _userName = null;
              _userPhone = null;
            });
          },
          onLogin: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Login())),
          onItemTap: (key) => Navigator.of(context).pop(),
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // ── Map ───────────────────────────────────────────────────
            Positioned.fill(
              child: GoogleMap(
                initialCameraPosition: _initialCamera,
                style: _kMapStyle,
                padding: EdgeInsets.only(top: topInset + 60, bottom: _pickMode ? 160 : _sheetReserve),
                myLocationEnabled: false,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                compassEnabled: false,
                mapToolbarEnabled: false,
                markers: _markers,
                polylines: _polylines,
                onMapCreated: (c) async {
                  _map = c;
                  if (_myLatLng != null) await _goTo(_myLatLng!, zoom: 16);
                },
                onLongPress: (LatLng p) async {
                  _myLatLng = p;
                  await _goTo(p, zoom: 16);
                  await _reverseGeocode(p);
                  await _persistPickup(PickupLocation(p.latitude, p.longitude, _locLabel));
                  _updateMarkers();
                  if (_destLatLng != null) await _drawRoute(_myLatLng!, _destLatLng!);
                  _toast('تم تحديد نقطة الاستلام');
                },
                onCameraMove: (pos) {
                  if (_pickMode) _cameraCenter = pos.target;
                },
              ),
            ),

            // ── Pickup dot ────────────────────────────────────────────
            if (_myLatLng != null && !_pickMode)
              _AnimatedPulseMarker(animation: _pulse, mapController: _map, latLng: _myLatLng!),

            // ── Pick-on-map pin ───────────────────────────────────────
            if (_pickMode)
              const IgnorePointer(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 160),
                  child: Center(child: _CenterPin()),
                ),
              ),

            // ── Top bar ───────────────────────────────────────────────
            Positioned(
              top: topInset + 8,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  _MapButton(
                    icon: Icons.menu_rounded,
                    tooltip: 'القائمة',
                    onTap: () => _scaffoldKey.currentState?.openDrawer(),
                  ),
                  Expanded(child: Center(child: _statusPill())),
                  _MapButton(
                    icon: Icons.notifications_none_rounded,
                    tooltip: 'الإشعارات',
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const NotificationsPage())),
                  ),
                ],
              ),
            ),

            // ── Bottom panel ──────────────────────────────────────────
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _pickMode ? _pickModePanel() : _bookingPanel(),
            ),
          ],
        ),
      ),
    );
  }

  /// One small pill at the top that says what the map is doing right now.
  Widget _statusPill() {
    Widget? child;
    if (_isLoading) {
      child = const Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 8),
        Text('نحدد موقعك…', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ]);
    } else if (_isRouting) {
      child = const Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
        SizedBox(width: 8),
        Text('نرسم المسار…', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ]);
    } else if (_routeDistanceText != null) {
      child = Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.route_rounded, size: 16, color: FxColors.primary),
        const SizedBox(width: 6),
        Text(
          [_routeDistanceText, _routeDurationText].whereType<String>().join(' · '),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: FxColors.ink),
        ),
      ]);
    }
    if (child == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color(0x1A10182B), blurRadius: 14, offset: Offset(0, 4))],
      ),
      child: child,
    );
  }

  Widget _panelShell({required Widget child}) => Container(
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      boxShadow: [BoxShadow(color: Color(0x2610182B), blurRadius: 24, offset: Offset(0, -6))],
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: child,
      ),
    ),
  );

  Widget _bookingPanel() {
    // The recenter button sits in its own row above the panel (not overflowing
    // it), so it stays tappable.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _MapButton(
              icon: Icons.my_location_rounded,
              tooltip: 'موقعي',
              onTap: _initLocation,
            ),
          ),
        ),
        _panelShell(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: FxColors.line, borderRadius: BorderRadius.circular(4)),
                ),
              ),
              const SizedBox(height: 14),
              if (_firstName.isNotEmpty)
                Text('أهلًا $_firstName', style: const TextStyle(fontSize: 13, color: FxColors.muted)),
              const Text(
                'إلى أين نرسل شحنتك؟',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: FxColors.ink, height: 1.3),
              ),
              const SizedBox(height: 14),
              _routeCard(),
              if (_error != null) ...[
                const SizedBox(height: 10),
                _errorBanner(),
              ],
              const SizedBox(height: 18),
              FutureBuilder<Lookups>(
                future: _lkpFuture,
                builder: (ctx, snap) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _offersSection(snap),
                    const SizedBox(height: 16),
                    FxGradientButton(
                      label: _ctaLabel(snap.data),
                      icon: _destLatLng == null ? Icons.search_rounded : Icons.arrow_back_rounded,
                      onPressed: () => _continue(snap.data),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _ctaLabel(Lookups? lk) {
    if (_destLatLng == null) return 'اختر وجهة التوصيل';
    if (_selectedOptionId != null) {
      final o = _optionsFrom(lk).where((x) => x.id == _selectedOptionId).toList();
      if (o.isNotEmpty) {
        final c = _couriersFrom(lk).where((x) => x.id == o.first.courierCompanyId).toList();
        if (c.isNotEmpty) return 'متابعة مع ${c.first.nameAr.isNotEmpty ? c.first.nameAr : c.first.nameEn}';
      }
    }
    return 'متابعة';
  }

  /// Pickup → destination, as one card with a dashed connector between them.
  Widget _routeCard() {
    final hasDest = _destLabel != null && _destLabel!.isNotEmpty;
    return Material(
      color: FxColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: Column(
        children: [
          _routeRow(
            marker: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: FxColors.primary,
                border: Border.all(color: Colors.white, width: 2),
                boxShadow: [BoxShadow(color: FxColors.primary.withOpacity(.35), blurRadius: 6)],
              ),
            ),
            caption: 'الاستلام من',
            text: _locLabel,
            textColor: FxColors.ink,
            trailing: const Icon(Icons.edit_outlined, size: 18, color: FxColors.muted),
            onTap: _showEditLocationSheet,
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 21),
            child: Row(children: [
              CustomPaint(size: const Size(2, 18), painter: _DashPainter()),
              const SizedBox(width: 14),
              Expanded(child: Container(height: 1, color: FxColors.line)),
              const SizedBox(width: 14),
            ]),
          ),
          _routeRow(
            marker: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: FxColors.accent,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
            caption: 'التوصيل إلى',
            text: hasDest ? _destLabel! : 'اختر وجهة التوصيل',
            textColor: hasDest ? FxColors.ink : FxColors.muted,
            trailing: const Icon(Icons.chevron_left_rounded, color: FxColors.muted),
            onTap: _openPlaceSearch,
          ),
        ],
      ),
    );
  }

  Widget _routeRow({
    required Widget marker,
    required String caption,
    required String text,
    required Color textColor,
    required Widget trailing,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            SizedBox(width: 12, child: Center(child: marker)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(caption, style: const TextStyle(fontSize: 11.5, color: FxColors.muted)),
                  const SizedBox(height: 2),
                  Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: textColor),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing,
          ],
        ),
      ),
    );
  }

  Widget _errorBanner() => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
    decoration: BoxDecoration(
      color: FxColors.danger.withOpacity(.07),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const Icon(Icons.location_off_outlined, size: 18, color: FxColors.danger),
        const SizedBox(width: 8),
        Expanded(
          child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: FxColors.danger, height: 1.4)),
        ),
        TextButton(onPressed: _initLocation, child: const Text('أعد المحاولة')),
      ],
    ),
  );

  /// Prices: carrier rates for the destination area once «إلى» is set,
  /// generic estimates (lookups) before that.
  Widget _offersSection(AsyncSnapshot<Lookups> snap) {
    Widget body;
    if (_destLatLng != null) {
      body = _ratesBody();
    } else if (snap.connectionState == ConnectionState.waiting) {
      body = _offerPlaceholders();
    } else if (snap.hasError || !snap.hasData) {
      // Guests and logged-in users get the same thing: a retry. Prices are
      // public, so a guest is never told to log in just to see them.
      if (snap.hasError) {
        debugPrint('Lookups failed (${_isLoggedIn ? 'user' : 'guest'}): ${snap.error}');
      }
      body = _offersMessage(
        'لم نتمكن من جلب الأسعار',
        action: TextButton(
          onPressed: _reloadLookups,
          child: const Text('حاول مجددًا'),
        ),
      );
    } else if (snap.data!.options.isEmpty) {
      body = _offersMessage('لا توجد أسعار متاحة الآن');
    } else {
      body = _offerList(snap.data!.options, snap.data!.couriers);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _offersHeader(),
        const SizedBox(height: 10),
        body,
        if (_usingRates && _rateOptions.isNotEmpty) _ratesInfo(),
      ],
    );
  }

  Widget _offersHeader() {
    final Widget trailing;
    if (_destLatLng == null) {
      trailing = const Text('لطرد حتى 1 كغ', style: TextStyle(fontSize: 12, color: FxColors.muted));
    } else {
      // The delivery area the prices are for — tap to change it.
      trailing = InkWell(
        onTap: _changeArea,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.place_outlined, size: 15, color: FxColors.primary),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  _area?.label ?? 'حدّد منطقة التسليم',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: FxColors.primary),
                ),
              ),
              const SizedBox(width: 3),
              const Icon(Icons.edit_outlined, size: 14, color: FxColors.primary),
            ],
          ),
        ),
      );
    }
    return Row(
      children: [
        const Text('الأسعار', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: FxColors.ink)),
        const SizedBox(width: 12),
        Expanded(child: Align(alignment: AlignmentDirectional.centerEnd, child: trailing)),
      ],
    );
  }

  Widget _ratesBody() {
    if (_area == null) {
      return _offersMessage(
        'حدّد منطقة التسليم لعرض أسعار الشركات',
        action: TextButton(onPressed: _changeArea, child: const Text('اختيار')),
      );
    }
    if (_ratesLoading) return _offerPlaceholders();
    if (_ratesError != null) {
      return _offersMessage(
        'تعذر جلب أسعار الشركات',
        action: TextButton(
          onPressed: () => _loadRatesForDestination(askForArea: false),
          child: const Text('حاول مجددًا'),
        ),
      );
    }
    if (_rateOptions.isEmpty) {
      final noRules = _unavailable.isNotEmpty &&
          _unavailable.values.every((v) => v.toLowerCase().contains('no price rule'));
      return _offersMessage(
        noRules ? 'لم تُحدَّث أسعار الشركات لهذه الولاية بعد' : 'لا توجد شركة توصيل تخدم هذه المنطقة حاليًا',
        action: TextButton(
          onPressed: () => _loadRatesForDestination(askForArea: false),
          child: const Text('تحديث'),
        ),
      );
    }
    return _offerList(_rateOptions, _rateCouriers);
  }

  /// Weight, price date and "confirmed at booking" under the carrier rates.
  Widget _ratesInfo() {
    final parts = <String>['لطرد ${_kg(_weightKg)} كغ'];
    if (_pricesLive) {
      parts.add('أسعار مباشرة');
    } else if (_pricesUpdatedAt != null) {
      parts.add('تحديث ${_dateAr(_pricesUpdatedAt!)}');
    }
    parts.add('يُؤكَّد السعر عند الحجز');
    final warn = _pricesStale && !_pricesLive;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Icon(
            warn ? Icons.schedule_rounded : Icons.event_available_rounded,
            size: 14,
            color: warn ? const Color(0xFFB26A00) : const Color(0xFF2E9E6B),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              parts.join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: FxColors.muted),
            ),
          ),
          if (_unavailable.isNotEmpty)
            Text('غير متاح: ${_unavailable.length}', style: const TextStyle(fontSize: 11, color: FxColors.muted)),
        ],
      ),
    );
  }

  // Three placeholders that share the width (fixed widths overflowed
  // narrow phones).
  Widget _offerPlaceholders() => SizedBox(
    height: 104,
    child: Row(
      children: List.generate(
        3,
            (i) => Expanded(
          child: Container(
            margin: EdgeInsetsDirectional.only(end: i < 2 ? 10 : 0),
            decoration: BoxDecoration(color: FxColors.surface, borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ),
    ),
  );

  Widget _offerList(List<DeliveryOption> options, List<CourierCompany> couriers) => SizedBox(
    height: 104,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      itemCount: options.length,
      separatorBuilder: (_, __) => const SizedBox(width: 10),
      itemBuilder: (_, i) {
        final o = options[i];
        final courier = couriers.firstWhere(
              (c) => c.id == o.courierCompanyId,
          orElse: () => CourierCompany(id: 0, code: '', nameAr: '', nameEn: '', logoUrl: null),
        );
        final name = courier.nameAr.isNotEmpty
            ? courier.nameAr
            : (courier.nameEn.isNotEmpty ? courier.nameEn : (o.nameAr ?? ''));
        final subtitle = (o.subtitleAr ?? '').trim().isNotEmpty ? o.subtitleAr!.trim() : _etaTextAr(o);
        return _OfferCard(
          name: name,
          logoUrl: courier.logoUrl,
          price: (o.priceOmr ?? 0).toStringAsFixed(3),
          subtitle: subtitle,
          selected: _selectedOptionId == o.id,
          onTap: () {
            setState(() {
              _selectedOptionId = _selectedOptionId == o.id ? null : o.id;
            });
          },
        );
      },
    ),
  );

  Widget _offersMessage(String text, {Widget? action}) => Container(
    height: 64,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(color: FxColors.surface, borderRadius: BorderRadius.circular(16)),
    child: Row(
      children: [
        const Icon(Icons.local_offer_outlined, size: 18, color: FxColors.muted),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5, color: FxColors.muted))),
        if (action != null) action,
      ],
    ),
  );

  Widget _pickModePanel() => _panelShell(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('حدّد نقطة الاستلام',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: FxColors.ink)),
        const SizedBox(height: 4),
        const Text('حرّك الخريطة حتى يصبح الدبوس فوق المكان المطلوب.',
            style: TextStyle(fontSize: 13, color: FxColors.muted)),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FxGradientButton(
                label: 'تثبيت الموقع',
                icon: Icons.check_rounded,
                onPressed: () async {
                  final center = _cameraCenter;
                  if (center == null) return;
                  _myLatLng = center;
                  await _reverseGeocode(center);
                  await _persistPickup(PickupLocation(center.latitude, center.longitude, _locLabel));
                  _updateMarkers();
                  if (_destLatLng != null) await _drawRoute(_myLatLng!, _destLatLng!);
                  _exitPickOnMapMode();
                },
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              height: 52,
              child: OutlinedButton(onPressed: _exitPickOnMapMode, child: const Text('إلغاء')),
            ),
          ],
        ),
      ],
    ),
  );
}

// ---------- Widgets ----------

/// White circular button floating over the map.
class _MapButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  const _MapButton({required this.icon, required this.onTap, required this.tooltip});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 0,
      shadowColor: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x1F10182B), blurRadius: 14, offset: Offset(0, 4))],
          ),
          child: Icon(icon, color: FxColors.ink, size: 22),
        ),
      ),
    ),
  );
}

class _OfferCard extends StatelessWidget {
  final String name;
  final String? logoUrl;
  final String price;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _OfferCard({
    required this.name,
    required this.logoUrl,
    required this.price,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isNotEmpty ? name.trim().characters.first : '؟';
    final avatar = Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: selected ? Colors.white : const Color(0xFFE3F1F2),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: (logoUrl ?? '').trim().isNotEmpty
          ? Image.network(
        logoUrl!,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Center(
          child: Text(initial,
              style: const TextStyle(fontWeight: FontWeight.w700, color: FxColors.primary)),
        ),
      )
          : Center(
        child: Text(initial, style: const TextStyle(fontWeight: FontWeight.w700, color: FxColors.primary)),
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      label: '$name، $price ريال عماني',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 132,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFE3F1F2) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? FxColors.primary : FxColors.line, width: selected ? 1.6 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  avatar,
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: FxColors.ink)),
                  ),
                ],
              ),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(price,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w700, color: FxColors.ink, height: 1)),
                  const SizedBox(width: 4),
                  const Text('ر.ع', style: TextStyle(fontSize: 11, color: FxColors.muted)),
                ],
              ),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: FxColors.muted)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Pin used while choosing a pickup point by moving the map.
class _CenterPin extends StatelessWidget {
  const _CenterPin();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: FxColors.primary,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x3310182B), blurRadius: 10, offset: Offset(0, 4))],
        ),
      ),
      Container(width: 3, height: 16, color: FxColors.primary),
      Container(
        width: 10,
        height: 4,
        decoration: BoxDecoration(
          color: FxColors.ink.withOpacity(.25),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    ],
  );
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFB7BFB9)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (double y = 0; y < size.height; y += 6) {
      canvas.drawLine(Offset(size.width / 2, y), Offset(size.width / 2, y + 2.5), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Pickup dot: a teal dot with a soft expanding halo, kept in sync with the
/// map camera by projecting the coordinate to screen space.
class _AnimatedPulseMarker extends StatefulWidget {
  final Animation<double> animation;
  final GoogleMapController? mapController;
  final LatLng latLng;

  const _AnimatedPulseMarker({
    required this.animation,
    required this.mapController,
    required this.latLng,
    Key? key,
  }) : super(key: key);

  @override
  State<_AnimatedPulseMarker> createState() => _AnimatedPulseMarkerState();
}

class _AnimatedPulseMarkerState extends State<_AnimatedPulseMarker> {
  ScreenCoordinate? _screenPoint;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.animation.addListener(_scheduleUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateNow());
  }

  @override
  void didUpdateWidget(covariant _AnimatedPulseMarker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animation != widget.animation) {
      oldWidget.animation.removeListener(_scheduleUpdate);
      widget.animation.addListener(_scheduleUpdate);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateNow());
  }

  @override
  void dispose() {
    widget.animation.removeListener(_scheduleUpdate);
    super.dispose();
  }

  void _scheduleUpdate() {
    if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.idle) {
      _updateNow();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _updateNow());
    }
  }

  Future<void> _updateNow() async {
    if (_busy || !mounted || widget.mapController == null) return;
    _busy = true;
    try {
      final p = await widget.mapController!.getScreenCoordinate(widget.latLng);
      if (!mounted) return;
      setState(() {
        _screenPoint = p;
      });
    } catch (_) {
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sp = _screenPoint;
    if (sp == null) return const SizedBox.shrink();

    // Android reports physical pixels, iOS reports points.
    final ratio = defaultTargetPlatform == TargetPlatform.android
        ? MediaQuery.of(context).devicePixelRatio
        : 1.0;
    final dx = sp.x / ratio;
    final dy = sp.y / ratio;
    final size = MediaQuery.of(context).size;
    if (!dx.isFinite || !dy.isFinite || dx < -60 || dy < -60 || dx > size.width + 60 || dy > size.height + 60) {
      return const SizedBox.shrink();
    }

    const box = 96.0;
    return Positioned(
      left: dx - box / 2,
      top: dy - box / 2,
      child: IgnorePointer(
        child: SizedBox(
          width: box,
          height: box,
          child: AnimatedBuilder(
            animation: widget.animation,
            builder: (_, __) {
              final t = widget.animation.value;
              return Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 18 + 70 * t,
                    height: 18 + 70 * t,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: FxColors.primary.withOpacity(0.22 * (1 - t)),
                    ),
                  ),
                  Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: FxColors.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [BoxShadow(color: Color(0x4010182B), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}