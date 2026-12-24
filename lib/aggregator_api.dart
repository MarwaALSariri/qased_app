import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// ════════════════════════════════════════════════════════════════════════
/// FictionX Aggregator API client.
///
/// This replaces the old `wasel/api.php` backend. Every call now goes to the
/// aggregator, so shipments, users and carrier accounts all live in the single
/// fictionx database instead of a separate one.
///
/// Contract (differs from the old backend):
///   • Envelope : {"success": true, "message": "...", "data": {...}}
///                {"success": false, "errors": {"field": "msg"}}   on 422
///   • Auth     : Authorization: Bearer <JWT>, from POST /auth/login
///   • Refresh  : POST /auth/refresh with the refresh token (never re-login)
/// ════════════════════════════════════════════════════════════════════════
class AggregatorException implements Exception {
  final String message;
  final int? statusCode;

  /// Field-level validation errors returned by the aggregator on HTTP 422.
  final Map<String, dynamic> errors;

  AggregatorException(this.message, {this.statusCode, this.errors = const {}});

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isValidation => statusCode == 422;

  /// First field error — handy for a snackbar.
  String get firstError =>
      errors.isNotEmpty ? errors.values.first.toString() : message;

  @override
  String toString() => message;
}

class AggregatorApi {
  AggregatorApi._();

  static final AggregatorApi instance = AggregatorApi._();

  /// Point this at your aggregator. 127.0.0.1 works from the iOS simulator,
  /// desktop/web builds, or a server actually running on the same device.
  /// NOTE: the Android *emulator* can't reach the host machine on 127.0.0.1 —
  /// it needs the special alias 10.0.2.2 instead; a real Android device needs
  /// the host's real LAN IP. Override at build time without editing this file:
  ///   flutter run --dart-define=FX_API_BASE=https://…/api
  ///    defaultValue: 'http://127.0.0.1/fictionx/api'
  ///'https://hub.fictionx.top/api',
  static const String baseUrl = String.fromEnvironment(
    'FX_API_BASE',
    defaultValue: 'https://hub.fictionx.top/api',
    // defaultValue: 'http://127.0.0.1/fictionx/api',
  );

  static const _kToken = 'fx_token';
  static const _kRefresh = 'fx_refresh_token';
  static const _kCarrierId = 'fx_carrier_id';

  Duration timeout = const Duration(seconds: 25);

  String? _token;
  String? _refreshToken;
  bool _ready = false;

  String? get token => _token;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty;

  Future<void> init() async {
    if (_ready) return;
    final p = await SharedPreferences.getInstance();
    _token = p.getString(_kToken);
    _refreshToken = p.getString(_kRefresh);
    _ready = true;
  }

  Future<void> _persist() async {
    final p = await SharedPreferences.getInstance();
    if (_token != null) {
      await p.setString(_kToken, _token!);
    } else {
      await p.remove(_kToken);
    }
    if (_refreshToken != null) {
      await p.setString(_kRefresh, _refreshToken!);
    } else {
      await p.remove(_kRefresh);
    }
  }

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final clean = path.startsWith('/') ? path : '/$path';
    final qs = query?.entries
        .where((e) => e.value != null)
        .map((e) =>
    '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}')
        .join('&');
    return Uri.parse('$baseUrl$clean${(qs != null && qs.isNotEmpty) ? '?$qs' : ''}');
  }

  Map<String, String> _headers({bool auth = true}) {
    final h = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (auth && isAuthenticated) h['Authorization'] = 'Bearer $_token';
    return h;
  }

  /// Unwraps the aggregator envelope and turns failures into a typed exception.
  dynamic _decode(http.Response res) {
    final raw = res.body.trim();
    if (raw.isEmpty) {
      throw AggregatorException('Empty response from the aggregator',
          statusCode: res.statusCode);
    }
    // A PHP fatal or a 404 page rather than the API.
    if (raw.startsWith('<')) {
      throw AggregatorException(
        'Expected JSON but got HTML — check that $baseUrl is reachable.',
        statusCode: res.statusCode,
      );
    }

    late final Map<String, dynamic> j;
    try {
      j = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      throw AggregatorException('Malformed JSON from the aggregator',
          statusCode: res.statusCode);
    }

    if (j['success'] == true) return j['data'];

    throw AggregatorException(
      (j['message'] ?? 'Request failed').toString(),
      statusCode: res.statusCode,
      // PHP sends `"errors": []` when there are none — not a Map.
      errors: j['errors'] is Map
          ? Map<String, dynamic>.from(j['errors'] as Map)
          : const <String, dynamic>{},
    );
  }

  /// Sends a request, transparently refreshing the JWT once on 401.
  Future<dynamic> _send(
      String method,
      String path, {
        Map<String, dynamic>? body,
        Map<String, dynamic>? query,
        bool auth = true,
        bool retrying = false,
      }) async {
    await init();
    final uri = _uri(path, query);
    final headers = _headers(auth: auth);
    final payload = body == null ? null : jsonEncode(body);

    late http.Response res;
    try {
      switch (method) {
        case 'GET':
          res = await http.get(uri, headers: headers).timeout(timeout);
          break;
        case 'POST':
          res = await http.post(uri, headers: headers, body: payload).timeout(timeout);
          break;
        case 'PUT':
          res = await http.put(uri, headers: headers, body: payload).timeout(timeout);
          break;
        case 'DELETE':
          res = await http.delete(uri, headers: headers, body: payload).timeout(timeout);
          break;
        default:
          throw AggregatorException('Unsupported method $method');
      }
    } on TimeoutException {
      throw AggregatorException('The aggregator did not respond in time.');
    } on AggregatorException {
      rethrow;
    } catch (e) {
      throw AggregatorException('Network error: $e');
    }

    // Expired token → refresh once, then replay the original request.
    if (res.statusCode == 401 && auth && !retrying && _refreshToken != null) {
      if (await _tryRefresh()) {
        return _send(method, path, body: body, query: query, auth: auth, retrying: true);
      }
    }
    return _decode(res);
  }

  Future<bool> _tryRefresh() async {
    try {
      final res = await http
          .post(
        _uri('/auth/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh_token': _refreshToken}),
      )
          .timeout(timeout);
      final data = _decode(res);
      if (data is Map && data['token'] != null) {
        _token = data['token'] as String;
        if (data['refresh_token'] != null) {
          _refreshToken = data['refresh_token'] as String;
        }
        await _persist();
        return true;
      }
    } catch (_) {
      // fall through — the caller surfaces the original 401
    }
    return false;
  }

  /// PHP encodes an empty array as `[]`, so a reply with no fields arrives
  /// as a List. Treat anything that isn't a Map as "no fields".
  Map<String, dynamic> _asMap(dynamic data) =>
      data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

  /// The reverse case: a list endpoint with nothing to return may send `{}`
  /// or null. Anything that isn't a List becomes an empty list.
  List<Map<String, dynamic>> _asList(dynamic data) => data is List
      ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : <Map<String, dynamic>>[];

  // ── Auth ───────────────────────────────────────────────────────────────

  /// Sign in with phone **or** email plus password. Stores the JWT.
  Future<Map<String, dynamic>> login({
    String? phone,
    String? email,
    required String password,
  }) async {
    assert(phone != null || email != null, 'Provide a phone or an email');
    final data = await _send('POST', '/auth/login', auth: false, body: {
      if (phone != null) 'phone': phone,
      if (email != null) 'email': email,
      'password': password,
    });
    final map = _asMap(data);
    _token = map['token'] as String?;
    _refreshToken = map['refresh_token'] as String?;
    await _persist();
    return _asMap(map['user']);
  }

  Future<Map<String, dynamic>> register({
    required String phone,
    required String password,
    required String roleId,
    String? email,
    String? firstName,
    String? lastName,
    String? companyName,
  }) async {
    final data = await _send('POST', '/auth/register', auth: false, body: {
      'phone': phone,
      'password': password,
      'role_id': roleId,
      if (email != null) 'email': email,
      if (firstName != null) 'first_name': firstName,
      if (lastName != null) 'last_name': lastName,
      if (companyName != null) 'company_name': companyName,
    });
    if (data is Map && data['token'] != null) {
      _token = data['token'] as String;
      _refreshToken = data['refresh_token'] as String?;
      await _persist();
    }
    return _asMap(data is Map ? (data['user'] ?? data) : null);
  }

  /// Ask the aggregator to send a one-time login code (WhatsApp).
  /// Returns `debug_code` only while the server runs with OTP_DEBUG=true.
  Future<Map<String, dynamic>> requestOtp({required String phone}) async =>
      _asMap(await _send('POST', '/auth/request-otp', auth: false, body: {'phone': phone}));

  /// Exchange a one-time code for the same JWT pair that [login] returns.
  Future<Map<String, dynamic>> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    final data = await _send('POST', '/auth/verify-otp', auth: false, body: {
      'phone': phone,
      'otp': otp,
    });
    final map = _asMap(data);
    _token = map['token'] as String?;
    _refreshToken = map['refresh_token'] as String?;
    await _persist();
    return map;
  }

  Future<Map<String, dynamic>> me() async => _asMap(await _send('GET', '/auth/me'));

  /// Edits the signed-in user's own profile (phone is not editable).
  Future<Map<String, dynamic>> updateMe(Map<String, dynamic> fields) async =>
      _asMap(await _send('PUT', '/auth/me', body: fields));

  Future<void> logout() async {
    try {
      await _send('POST', '/auth/logout');
    } catch (_) {
      // signing out locally matters more than the round trip
    }
    _token = null;
    _refreshToken = null;
    await _persist();
  }

  // ── Carriers ───────────────────────────────────────────────────────────

  /// The carrier accounts this agent is linked to. The first one is cached so
  /// shipment creation can fill `carrier_id` without an extra round trip.
  Future<List<Map<String, dynamic>>> myCarriers() async {
    final data = await _send('GET', '/shipments/my-carriers');
    final list = _asList(data);
    if (list.isNotEmpty) {
      final id = (list.first['carrier_id'] ?? list.first['id'])?.toString();
      if (id != null) {
        final p = await SharedPreferences.getInstance();
        await p.setString(_kCarrierId, id);
      }
    }
    return list;
  }

  Future<String?> cachedCarrierId() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kCarrierId);
  }

  /// Resolve the carrier to ship with: cached first, else the agent's account.
  Future<String?> resolveCarrierId() async {
    final cached = await cachedCarrierId();
    if (cached != null && cached.isNotEmpty) return cached;
    final list = await myCarriers();
    if (list.isEmpty) return null;
    return (list.first['carrier_id'] ?? list.first['id'])?.toString();
  }

  Future<List<Map<String, dynamic>>> carriers() async => _asList(await _send('GET', '/carriers'));

  /// Which carriers answer right now (the server checks each one; cached ~2 min):
  /// `[{slug, carrier_id, name, name_ar, logo_url, available, reason, ms}, …]`.
  /// Pass [fresh] to force a new check.
  Future<List<Map<String, dynamic>>> availableCarriers({bool fresh = false}) async =>
      _asList(await _send('GET', '/carriers/available',
          auth: false, query: fresh ? {'fresh': 1} : null));

  Future<List<Map<String, dynamic>>> noolAreas() async =>
      _asList(await _send('GET', '/carriers/nool/areas'));

  Future<List<Map<String, dynamic>>> noolBranches() async =>
      _asList(await _send('GET', '/carriers/nool/branches'));

  Future<dynamic> locations() async =>
      await _send('GET', '/shipments/locations', auth: false);

  /// One delivery-location tree for every carrier (Nool's ids by default).
  /// [type] is `states`, `welayas` or `areas`; [parentId] is the state id for
  /// welayas and the wilaya id for areas.
  Future<List<Map<String, dynamic>>> locationAreas(String type, {int? parentId}) async =>
      _asList(await _send('GET', '/locations/areas',
          auth: false, query: {'type': type, if (parentId != null) 'parent_id': parentId}));

  /// Search areas / wilayas by name (Arabic or English).
  Future<List<Map<String, dynamic>>> searchAreas(String q) async =>
      _asList(await _send('GET', '/locations/search', auth: false, query: {'q': q}));

  /// Live prices from every carrier (Nool, Genacom, MagicDeliver, …) for one
  /// destination. Each available offer carries a `quote_id` to send with
  /// [createShipment] so the shipment is charged the price that was shown.
  Future<List<Map<String, dynamic>>> carrierRates({
    required int stateId,
    required int welayaId,
    required int areaId,
    double weightKg = 1,
    int shipmentType = 1,
    double codAmount = 0,
  }) async =>
      _asList(await _send('POST', '/shipments/rates', body: {
        'to_state_id': stateId,
        'to_welaya_id': welayaId,
        'to_area_id': areaId,
        'weight_kg': weightKg,
        'shipment_type': shipmentType,
        'cod_amount': codAmount,
      }));

  // ── Shipments ──────────────────────────────────────────────────────────

  /// Create a shipment. `carrier_id` is filled from the agent's linked account
  /// when the caller doesn't supply one; the agent's carrier credentials are
  /// resolved server-side from the JWT and are never sent from the device.
  Future<Map<String, dynamic>> createShipment(Map<String, dynamic> payload) async {
    final body = Map<String, dynamic>.from(payload);

    // The old backend authenticated with a token in the body; the aggregator
    // uses the Authorization header, so drop it if a caller still passes one.
    body.remove('token');

    if (body['carrier_id'] == null || body['carrier_id'].toString().isEmpty) {
      final cid = await resolveCarrierId();
      if (cid == null) {
        throw AggregatorException(
          'لا يوجد حساب شركة شحن مفعّل لهذا المستخدم. '
              'فعّله من لوحة إدارة Seer قبل إنشاء الشحنات.',
        );
      }
      body['carrier_id'] = cid;
    }
    return _asMap(await _send('POST', '/shipments', body: body));
  }

  Future<List<Map<String, dynamic>>> shipments({
    int page = 1,
    int perPage = 20,
    String? status,
    String? search,
  }) async {
    final data = await _send('GET', '/shipments', query: {
      'page': page,
      'per_page': perPage,
      if (status != null) 'status': status,
      if (search != null) 'search': search,
    });
    // The list endpoint may return a bare list or a paginated envelope.
    if (data is List) return _asList(data);
    if (data is Map && data['items'] is List) return _asList(data['items']);
    if (data is Map && data['shipments'] is List) return _asList(data['shipments']);
    return [];
  }

  Future<Map<String, dynamic>> shipment(String fxReference) async =>
      _asMap(await _send('GET', '/shipments/$fxReference'));

  Future<Map<String, dynamic>> syncShipment(String fxReference) async =>
      _asMap(await _send('POST', '/shipments/$fxReference/sync'));

  Future<Map<String, dynamic>> cancelShipment(String fxReference, {String? reason}) async =>
      _asMap(await _send(
        'POST',
        '/shipments/$fxReference/cancel',
        body: {if (reason != null) 'reason': reason},
      ));

  /// Before creating: make sure the sender and receiver exist as clients on
  /// the carrier (check-exists, create if missing). Status per person:
  /// cached | found | created | failed.
  Future<Map<String, dynamic>> checkParties({
    required String carrierId,
    required String senderName,
    required String senderPhone,
    required String receiverName,
    required String receiverPhone,
  }) async =>
      _asMap(await _send('POST', '/shipments/parties', body: {
        'carrier_id': carrierId,
        'sender': {'name': senderName, 'phone': senderPhone},
        'receiver': {'name': receiverName, 'phone': receiverPhone},
      }));

  /// Send a shipment that was saved while its carrier was failing.
  Future<Map<String, dynamic>> resendShipment(String fxReference) async =>
      _asMap(await _send('POST', '/shipments/$fxReference/resend'));

  /// The carrier's printable invoice / waybill for a shipment
  /// (services/invoice/{code} on Nool, Genacom, MagicDeliver), or null if the
  /// carrier hasn't issued one yet.
  Future<String?> invoiceUrl(String fxReference) async {
    final d = _asMap(await _send('GET', '/shipments/$fxReference/label'));
    final url = (d['label_url'] ?? '').toString().trim();
    return url.isEmpty ? null : url;
  }

  /// The carrier's invoice for the in-app viewer:
  /// `{format: html|pdf, html?, pdf_base64?, url, file_name}`.
  Future<Map<String, dynamic>> invoice(String fxReference) async =>
      _asMap(await _send('GET', '/shipments/$fxReference/invoice'));

  /// URL of the printable airway bill.
  String labelUrl(String fxReference) => '$baseUrl/shipments/$fxReference/label';

  Future<Map<String, dynamic>> stats() async =>
      _asMap(await _send('GET', '/shipments/stats'));

  Future<Map<String, dynamic>> priceEstimate(Map<String, dynamic> q) async =>
      _asMap(await _send('GET', '/shipments/price-estimate', query: q, auth: false));

  /// Bulk create — useful for flushing shipments queued while offline.
  Future<Map<String, dynamic>> importShipments(List<Map<String, dynamic>> rows) async =>
      _asMap(await _send('POST', '/shipments/import', body: {'shipments': rows}));

  // ── Ratings & promotions ───────────────────────────────────────────────

  /// Rates a delivered shipment (1-5 stars) with an optional comment.
  /// Posting again for the same shipment updates the previous rating.
  Future<Map<String, dynamic>?> rateShipment(
      String fxReference, {
        required int rating,
        String? comment,
      }) async {
    final data = await _send('POST', '/shipments/$fxReference/rate', body: {
      'rating': rating,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
    });
    return data is Map ? _asMap(data) : null;
  }

  /// The rating already left for this shipment, or null if none yet.
  Future<Map<String, dynamic>?> getRating(String fxReference) async {
    final data = await _send('GET', '/shipments/$fxReference/rating');
    return data is Map ? _asMap(data) : null;
  }

  /// Promo codes the signed-in user can currently use: platform-wide ones
  /// plus any from a carrier they have an active account with.
  Future<List<Map<String, dynamic>>> promoCodes() async =>
      _asList(await _send('GET', '/promo-codes'));

  Future<bool> ping() async {
    try {
      await _send('GET', '/ping', auth: false);
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// Single shared instance.
final aggregator = AggregatorApi.instance;