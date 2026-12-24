import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'aggregator_api.dart';
import 'models/delivery_area.dart';
import 'models/lookups.dart';

export 'models/delivery_area.dart';

/// ════════════════════════════════════════════════════════════════════════
/// ApiClient — compatibility adapter over the FictionX aggregator.
///
/// The app used to talk to `wasel/api.php`, a separate backend with its own
/// database and its own `{ok:true}` envelope. Everything now goes through
/// [AggregatorApi], so shipments, users and carrier accounts all live in the
/// single fictionx database.
///
/// The method names and return shapes below are unchanged, xso every existing
/// page keeps working without edits — only the destination changed.
/// ════════════════════════════════════════════════════════════════════════
class ApiClient {
  /// Kept for pages that display the endpoint. Change the real value with
  /// `--dart-define=FX_API_BASE=https://your-host/fictionx/api`.
  static String get base => AggregatorApi.baseUrl;

  final AggregatorApi _api = aggregator;

  String? get token => _api.token;
  bool get isAuthenticated => _api.isAuthenticated;

  Duration get timeout => _api.timeout;
  set timeout(Duration d) => _api.timeout = d;

  Future<void> init() => _api.init();

  // ── Auth ───────────────────────────────────────────────────────────────

  /// The aggregator requires a password and a role, unlike the old backend.
  /// Defaults create a client login; pass [roleId] to create another type.
  ///
  /// Creates the account, then sends the WhatsApp OTP, and returns the
  /// request-otp response (`{debug_code?, ...}`) so the login screen can
  /// go straight to the code dialog.
  Future<Map<String, dynamic>> register({
    required String phone,
    required String name,
    String? email,
    String roleId = 'role-client-00000001',
  }) async {
    final normalised = _normalisePhone(phone);
    final parts = name.trim().split(RegExp(r'\s+'));
    await _api.register(
      firstName: parts.first,
      lastName: parts.length > 1 ? parts.sublist(1).join(' ') : '',
      phone: normalised,
      email: (email == null || email.trim().isEmpty) ? null : email.trim(),
      password: _passwordFromPhone(normalised),
      roleId: roleId,
    );

    // Account exists now — send the login code.
    return _api.requestOtp(phone: normalised);
  }

  /// OTP-first sign-in, now served by the aggregator's `/auth/request-otp`
  /// (codes are stored in the shared `user_otp` table).
  Future<Map<String, dynamic>> requestOtp({required String phone}) =>
      _api.requestOtp(phone: _normalisePhone(phone));

  /// Verifies the code and stores the JWT.
  ///
  /// Returns the old shape (`{mode, token, user}`) so existing callers that
  /// check `j['mode'] == 'login'` continue to work.
  Future<Map<String, dynamic>> verifyOtp({
    required String phone,
    required String otp,
  }) async {
    final data = await _api.verifyOtp(phone: _normalisePhone(phone), otp: otp);
    return {
      'ok': true,
      'mode': data['mode'] ?? 'login',
      'token': data['token'],
      'refresh_token': data['refresh_token'],
      'user': data['user'],
    };
  }

  /// Password sign-in, available now that the aggregator backs the app.
  Future<Map<String, dynamic>> login({
    String? phone,
    String? email,
    required String password,
  }) =>
      _api.login(
        phone: phone == null ? null : _normalisePhone(phone),
        email: email,
        password: password,
      );

  Future<Map<String, dynamic>> me() => _api.me();

  /// The name to show for a user from the aggregator: `name`, else
  /// first + last name, else the company name. '' when none is set.
  static String displayName(Map? u) {
    if (u == null) return '';
    final name = (u['name'] ?? '').toString().trim();
    if (name.isNotEmpty) return name;
    final full = '${u['first_name'] ?? ''} ${u['last_name'] ?? ''}'.trim();
    if (full.isNotEmpty) return full;
    return (u['company_name'] ?? '').toString().trim();
  }

  /// Re-reads the signed-in user (GET /auth/me) and saves the name, phone and
  /// email the screens use (user_name / user_phone / user_email). Fixes
  /// sessions that saved no name at login. Returns the name, or null.
  Future<String?> refreshProfile() async {
    if (!isAuthenticated) return null;
    try {
      final m = await me();
      final u = m['user'] is Map ? m['user'] as Map : m;
      final prefs = await SharedPreferences.getInstance();
      final name = displayName(u);
      if (name.isNotEmpty) await prefs.setString('user_name', name);
      final phone = (u['phone'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
      if (phone.isNotEmpty) await prefs.setString('user_phone', phone);
      final email = (u['email'] ?? '').toString().trim();
      if (email.isNotEmpty) await prefs.setString('user_email', email);
      return name.isEmpty ? null : name;
    } catch (_) {
      return null;
    }
  }

  /// Saves the user's own profile edits (PUT /auth/me).
  Future<Map<String, dynamic>> updateMe(Map<String, dynamic> fields) =>
      _api.updateMe(fields);

  Future<void> logout() => _api.logout();

  /// The aggregator has no "does this phone exist" probe — that would leak who
  /// is registered. Requesting an OTP is the supported flow and answers
  /// identically for known and unknown numbers.
  Future<void> checkPhone(String phone) async {
    await requestOtp(phone: phone);
  }

  // ── Shipments ──────────────────────────────────────────────────────────

  /// Creates the shipment in the aggregator (fictionx database).
  ///
  /// The old flat payload (`receiver_name`, `to_area_id`, …) is still accepted
  /// by the aggregator, and `carrier_id` is resolved automatically from the
  /// signed-in agent's linked carrier account when absent.
  Future<Map<String, dynamic>> saveShipmentToDB(Map<String, dynamic> data) async {
    final created = await _api.createShipment(data);
    // Keep the legacy `ok` flag for callers that still look for it.
    return {'ok': true, ...created};
  }

  Future<List<dynamic>> getShipments() => _api.shipments();

  Future<Map<String, dynamic>> getShipment(String fxReference) =>
      _api.shipment(fxReference);

  Future<Map<String, dynamic>> cancelShipment(String fxReference, {String? reason}) =>
      _api.cancelShipment(fxReference, reason: reason);

  Future<Map<String, dynamic>> trackShipment(String fxReference) =>
      _api.syncShipment(fxReference);

  String labelUrl(String fxReference) => _api.labelUrl(fxReference);

  Future<String?> invoiceUrl(String fxReference) => _api.invoiceUrl(fxReference);

  Future<Map<String, dynamic>> invoice(String fxReference) => _api.invoice(fxReference);

  Future<Map<String, dynamic>> checkParties({
    required String carrierId,
    required String senderName,
    required String senderPhone,
    required String receiverName,
    required String receiverPhone,
  }) =>
      _api.checkParties(
        carrierId: carrierId,
        senderName: senderName,
        senderPhone: senderPhone,
        receiverName: receiverName,
        receiverPhone: receiverPhone,
      );

  Future<Map<String, dynamic>> resendShipment(String fxReference) =>
      _api.resendShipment(fxReference);

  // ── Delivery locations & live carrier rates ───────────────────────────────

  Future<List<Map<String, dynamic>>> locationAreas(String type, {int? parentId}) =>
      _api.locationAreas(type, parentId: parentId);

  Future<List<Map<String, dynamic>>> searchAreas(String q) => _api.searchAreas(q);

  /// Which carriers can be reached right now — see [AggregatorApi.availableCarriers].
  Future<List<Map<String, dynamic>>> availableCarriers({bool fresh = false}) =>
      _api.availableCarriers(fresh: fresh);

  /// Offers for [area], cheapest first, as the offers screen uses them.
  ///
  /// Prices come from the aggregator's `pricing_rules` table (the same rules
  /// the home screen uses). The rules for Nool / Genacom / MagicDeliver are
  /// refreshed from each carrier's API once a week, one per wilaya, so opening
  /// the screen no longer calls the carriers. The price is checked with the
  /// carrier once more when the shipment is created (see [isPriceChangedError]).
  ///
  /// Every carrier becomes a [CourierCompany] (int `id` for the pickers, real
  /// `carrierId` for the API) and each priced offer a [DeliveryOption] whose
  /// `id` matches its courier. Offers a carrier can't make (area not served,
  /// no price yet…) come back in [CarrierRates.unavailable].
  Future<CarrierRates> carrierRates({
    required DeliveryArea area,
    double weightKg = 1,
    double codAmount = 0,
  }) async {
    // POST /shipments/rates needs a token. Guests (skipped login) get the
    // public per-carrier estimate instead, so they still see prices.
    if (!isAuthenticated) return _guestRates(area, weightKg);

    try {
      final rows = await _api.carrierRates(
        stateId: area.stateId,
        welayaId: area.welayaId,
        areaId: area.areaId,
        weightKg: weightKg,
        codAmount: codAmount,
      );
      return _toCarrierRates(rows);
    } on AggregatorException catch (e) {
      // Session expired and could not be refreshed → show guest prices.
      if (e.isUnauthorized) return _guestRates(area, weightKg);
      rethrow;
    }
  }

  /// Carrier list for screens that must work without a login.
  /// Signed in → the full registry (GET /carriers). Guest, or a rejected
  /// token → the public list (GET /carriers/available).
  Future<List<Map<String, dynamic>>> _carrierList() async {
    if (isAuthenticated) {
      try {
        return await _api.carriers();
      } on AggregatorException catch (e) {
        if (!e.isUnauthorized) rethrow;
      }
    }
    return _api.availableCarriers();
  }

  /// Prices for a guest: one public price estimate per carrier (no token,
  /// no quote_id). The real price is fixed when the user logs in and books.
  Future<CarrierRates> _guestRates(DeliveryArea area, double weightKg) async {
    final carriers = await _api.availableCarriers();
    final rows = await Future.wait(carriers.map((c) async {
      final carrierId = (c['carrier_id'] ?? c['id'])?.toString() ?? '';
      final row = <String, dynamic>{
        'slug': c['slug'],
        'name': c['name'] ?? c['name_en'],
        'name_ar': c['name_ar'],
        'logo_url': c['logo_url'],
        'carrier_id': carrierId,
        'source': 'estimate',
        'available': false,
      };
      if (carrierId.isEmpty) return row..['error'] = 'no carrier id';
      try {
        final e = await _api.priceEstimate({
          'carrier_id': carrierId,
          'weight_kg': weightKg,
          'shipment_type': 1,
          'to_state_id': area.stateId,
          'to_welaya_id': area.welayaId,
          'to_area_id': area.areaId,
        });
        final total = e['total_cost'] ?? e['shipping_cost'];
        if (total != null) {
          row['available'] = true;
          row['total_cost'] = total;
        } else {
          row['error'] = 'no price rule';
        }
      } catch (err) {
        row['error'] = err.toString();
      }
      return row;
    }));
    return _toCarrierRates(rows);
  }

  CarrierRates _toCarrierRates(List<Map<String, dynamic>> rows) {
    final couriers = <CourierCompany>[];
    final options = <DeliveryOption>[];
    final quoteIds = <int, String>{};
    final unavailable = <String, String>{};
    DateTime? updatedAt;
    var stale = false;
    var anyLive = false;

    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final id = i + 1;
      final name = (r['name'] ?? r['slug'] ?? '').toString();
      final nameAr = (r['name_ar'] ?? name).toString();
      couriers.add(CourierCompany(
        id: id,
        code: (r['slug'] ?? '').toString(),
        nameAr: nameAr,
        nameEn: name,
        logoUrl: r['logo_url']?.toString(),
        carrierId: r['carrier_id']?.toString(),
      ));

      final price = r['total_cost'];
      final ok = r['available'] == true && price != null;
      if (!ok) {
        unavailable[nameAr.isNotEmpty ? nameAr : name] = (r['error'] ?? '').toString();
        continue;
      }
      final source = (r['source'] ?? 'live').toString();
      if (source == 'live') anyLive = true;
      final at = DateTime.tryParse((r['priced_at'] ?? '').toString());
      if (source == 'rules') {
        if (at != null && (updatedAt == null || at.isAfter(updatedAt))) {
          updatedAt = at;
        }
        if (r['stale'] == true) stale = true;
      }
      options.add(DeliveryOption.fromJson({
        'id': id,
        'courier_company_id': id,
        'delivery_type_id': 1,
        'code': r['slug'],
        'name_ar': nameAr,
        'name_en': name,
        'subtitle_ar': switch (source) {
          'rules' => at != null ? 'سعر الشركة لهذا الأسبوع' : 'سعر الشركة',
          'live' => 'سعر مباشر من الشركة',
          _ => 'سعر تقديري',
        },
        'badge_label_ar': 'من الباب للباب',
        'price_omr': price,
        'company_name_ar': nameAr,
        'company_name_en': name,
        'company_logo_url': r['logo_url'],
      }));
      if (r['quote_id'] != null) quoteIds[id] = r['quote_id'].toString();
    }

    options.sort((a, b) => (a.priceOmr ?? 0).compareTo(b.priceOmr ?? 0));
    return CarrierRates(
      couriers: couriers,
      options: options,
      quoteIds: quoteIds,
      unavailable: unavailable,
      pricesUpdatedAt: updatedAt,
      stale: stale,
      live: anyLive,
    );
  }

  /// True when creating a shipment failed because the carrier's price changed
  /// since the weekly update (HTTP 409 from POST /shipments). The message is
  /// already in Arabic with the old and new price; the stored price is updated,
  /// so reloading the offers screen shows the new one.
  static bool isPriceChangedError(Object e) => e.toString().contains('تغيّر سعر');

  /// Rough parcel weight for pricing, from the size picked on the filter
  /// screen (S/M/L) times the number of parcels. Carriers only add a charge
  /// above 20 kg, so this only matters for big shipments.
  static double estimatedWeightKg(int? sizeId, int count) {
    final perParcel = switch (sizeId) { 2 => 5.0, 3 => 15.0, _ => 1.0 };
    final n = count < 1 ? 1 : count;
    return perParcel * n;
  }

  Future<Map<String, dynamic>> stats() => _api.stats();

  /// Rates a delivered shipment (1-5 stars) — the mobile "Rate & Receipt" screen.
  Future<Map<String, dynamic>?> rateShipment(String fxReference,
      {required int rating, String? comment}) =>
      _api.rateShipment(fxReference, rating: rating, comment: comment);

  Future<Map<String, dynamic>?> getRating(String fxReference) => _api.getRating(fxReference);

  /// Promo codes the signed-in user can currently use.
  Future<List<Map<String, dynamic>>> promoCodes() => _api.promoCodes();

  /// Payments were handled by the old backend and have no aggregator endpoint.
  /// Shipment charging is driven by `payment_type` / `amount_to_be_collected`
  /// on the shipment itself, so this fails loudly rather than silently writing
  /// to a database the rest of the platform no longer reads.
  Future<Map<String, dynamic>> createPayment(Map<String, dynamic> data) async {
    throw AggregatorException(
      'Payments are not part of the aggregator API. Set payment_type and '
          'amount_to_be_collected on the shipment instead.',
    );
  }

  String _normalisePhone(String phone) {
    final p = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    return p.startsWith('+') ? p : '+$p';
  }

  /// The old backend created accounts without a password (OTP only). The
  /// aggregator requires one, so we derive a placeholder — the user still signs
  /// in by OTP and can set a real password later from the portal.
  String _passwordFromPhone(String phone) =>
      'Fx!${phone.replaceAll(RegExp(r'[^0-9]'), '')}';
}

// ── Lookups ──────────────────────────────────────────────────────────────

extension LookupsApi on ApiClient {
  /// Couriers now come from the aggregator's carrier registry, so the picker
  /// shows exactly the carriers the platform can actually ship with.
  ///
  /// Package sizes, content types and delivery types were tables in the old
  /// backend with no aggregator equivalent, so they fall back to the built-in
  /// defaults below rather than pointing at a second database.
  Future<Lookups> getLookups() async {
    // GET /carriers needs a token; guests use the public list instead.
    final carriers = await _carrierList();

    // Carrier ids are strings ("carrier-nool-000001") but the pickers key off
    // an int, so each carrier gets a stable index-based int id here. The real
    // id stays in `carrierId` and is what gets sent when creating a shipment.
    final couriers = <CourierCompany>[];
    for (var i = 0; i < carriers.length; i++) {
      final c = carriers[i];
      final name = (c['name_en'] ?? c['name'] ?? c['slug'] ?? '').toString();
      couriers.add(CourierCompany(
        id: i + 1,
        code: (c['slug'] ?? c['code'] ?? '').toString(),
        nameAr: (c['name_ar'] ?? name).toString(),
        nameEn: name,
        logoUrl: c['logo_url']?.toString(),
        carrierId: (c['carrier_id'] ?? c['id'])?.toString(),
      ));
    }

    // One offer per carrier, priced from that carrier's own pricing_rules via
    // the public /shipments/price-estimate endpoint (1 kg, door to door).
    // Carriers without a matching rule are simply left out.
    final offers = await Future.wait(couriers.map((c) async {
      if ((c.carrierId ?? '').isEmpty) return null;
      try {
        final e = await aggregator.priceEstimate({
          'carrier_id': c.carrierId,
          'weight_kg': 1,
          'shipment_type': 1,
        });
        final total = e['total_cost'] ?? e['shipping_cost'];
        if (total == null) return null;
        return DeliveryOption.fromJson({
          'id': c.id,
          'courier_company_id': c.id,
          'delivery_type_id': 1,
          'code': c.code,
          'name_ar': c.nameAr,
          'name_en': c.nameEn,
          'subtitle_ar': 'طرد حتى 1 كغ',
          'badge_label_ar': 'من الباب للباب',
          'price_omr': total,
          'company_name_ar': c.nameAr,
          'company_name_en': c.nameEn,
          'company_logo_url': c.logoUrl,
        });
      } catch (_) {
        return null;
      }
    }));

    return Lookups(
      sizes: _defaultSizes,
      contents: _defaultContents,
      deliveryTypes: _defaultDeliveryTypes,
      couriers: couriers,
      options: offers.whereType<DeliveryOption>().toList(),
    );
  }
}

// Package sizes / content types / delivery types were tables in the old backend
// with no aggregator equivalent. Rather than keep a second database alive just
// for these, the app ships sensible defaults. Move them server-side later if
// they need to be editable.

final List<PackageSize> _defaultSizes = [
  PackageSize.fromJson({'id': 1, 'code': 'S',  'name_ar': 'صندوق صغير',  'name_en': 'Small Box',   'min_kg': 0,     'max_kg': 2}),
  PackageSize.fromJson({'id': 2, 'code': 'M',  'name_ar': 'صندوق متوسط', 'name_en': 'Medium Box',  'min_kg': 2.01,  'max_kg': 5}),
  PackageSize.fromJson({'id': 3, 'code': 'L',  'name_ar': 'صندوق كبير',  'name_en': 'Large Box',   'min_kg': 5.01,  'max_kg': 10}),
  PackageSize.fromJson({'id': 4, 'code': 'XL', 'name_ar': 'كبير جدًا',   'name_en': 'Extra Large', 'min_kg': 10.01, 'max_kg': 25}),
];

final List<ContentTypeM> _defaultContents = [
  ContentTypeM.fromJson({'id': 5, 'code': 'clothes', 'name_ar': 'ملابس',       'name_en': 'clothes',            'is_fragile': 0, 'requires_permit': 0}),
  ContentTypeM.fromJson({'id': 2, 'code': 'ELEC',    'name_ar': 'إلكترونيات',  'name_en': 'Electronics',        'is_fragile': 1, 'requires_permit': 0}),
  ContentTypeM.fromJson({'id': 3, 'code': 'FOOD',    'name_ar': 'مواد غذائية', 'name_en': 'Food / Perishables', 'is_fragile': 0, 'requires_permit': 1}),
  ContentTypeM.fromJson({'id': 1, 'code': 'DOC',     'name_ar': 'وثائق /كتب',  'name_en': 'Documents',          'is_fragile': 0, 'requires_permit': 0}),
  ContentTypeM.fromJson({'id': 6, 'code': 'OTHER',   'name_ar': 'أخرى',        'name_en': 'Others',             'is_fragile': 0, 'requires_permit': 0}),
];

final List<DeliveryTypeM> _defaultDeliveryTypes = [
  DeliveryTypeM.fromJson({'id': 1, 'code': 'HH', 'name_ar': 'من منزل إلى منزل', 'name_en': 'Home to Home',   'from_kind': 'home',   'to_kind': 'home'}),
  DeliveryTypeM.fromJson({'id': 2, 'code': 'HO', 'name_ar': 'من منزل إلى مكتب', 'name_en': 'Home to Office', 'from_kind': 'home',   'to_kind': 'office'}),
  DeliveryTypeM.fromJson({'id': 3, 'code': 'OH', 'name_ar': 'من مكتب إلى منزل', 'name_en': 'Office to Home', 'from_kind': 'office', 'to_kind': 'home'}),
];

/// Result of [ApiClient.carrierRates].
class CarrierRates {
  final List<CourierCompany> couriers;
  final List<DeliveryOption> options;

  /// option id → quote_id to send with the shipment.
  final Map<int, String> quoteIds;

  /// carrier name → why it has no price for this destination.
  final Map<String, String> unavailable;

  /// When the carriers' prices (pricing_rules) were last synced from their APIs.
  final DateTime? pricesUpdatedAt;

  /// A price missed its weekly update (older than 10 days).
  final bool stale;

  /// At least one price was asked from the carrier just now (live mode).
  final bool live;

  const CarrierRates({
    required this.couriers,
    required this.options,
    required this.quoteIds,
    required this.unavailable,
    this.pricesUpdatedAt,
    this.stale = false,
    this.live = false,
  });
}

final api = ApiClient();