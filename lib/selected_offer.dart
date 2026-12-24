import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models/lookups.dart' as lk;

/// Saves the picked offer the way the later screens (details → summary →
/// POST /shipments) read it. Used by the home screen and the offers screen
/// so both write exactly the same keys.
Future<void> saveSelectedOffer(
    lk.DeliveryOption o,
    lk.CourierCompany courier, {
      String? quoteId,
    }) async {
  final prefs = await SharedPreferences.getInstance();

  // ===== OPTION DATA =====
  await prefs.setInt('delivery_option_id', o.id);
  await prefs.setString('delivery_option_code', o.code ?? '');
  await prefs.setString('delivery_option_label', o.nameAr ?? o.nameEn ?? '');
  await prefs.setString('delivery_option_name_en', o.nameEn ?? '');
  await prefs.setString('delivery_option_name_ar', o.nameAr ?? '');
  await prefs.setString('delivery_option_subtitle_ar', o.subtitleAr ?? '');
  await prefs.setString('delivery_option_subtitle_en', o.subtitleEn ?? '');
  await prefs.setString('delivery_option_badge_ar', o.badgeAr ?? '');
  await prefs.setString('delivery_option_badge_en', o.badgeEn ?? '');
  await prefs.setInt('delivery_option_eta_min', o.etaMinHours ?? 0);
  await prefs.setInt('delivery_option_eta_max', o.etaMaxHours ?? 0);
  await prefs.setDouble('delivery_option_price', o.priceOmr ?? 0);

  // The quote that fixes this price on the server (POST /shipments).
  if (quoteId != null && quoteId.isNotEmpty) {
    await prefs.setString('selected_quote_id', quoteId);
  } else {
    await prefs.remove('selected_quote_id');
  }

  if (o.badgeColor != null) {
    await prefs.setInt('delivery_option_badge_color', o.badgeColor!.value);
  }

  // ===== COURIER DATA =====
  await prefs.setInt('selected_courier_id', courier.id);
  await prefs.setString(
    'selected_courier_name',
    courier.nameAr.isNotEmpty ? courier.nameAr : courier.nameEn,
  );
  await prefs.setString('selected_courier_logo', courier.logoUrl ?? '');

  // The aggregator's real carrier_id (e.g. "carrier-nool-000001"), not the
  // on-screen int id. Without it the backend falls back to another carrier.
  if ((courier.carrierId ?? '').isNotEmpty) {
    await prefs.setString('selected_carrier_id', courier.carrierId!);
  } else {
    await prefs.remove('selected_carrier_id');
  }
}

/// Forgets the previous booking's offer and carrier. Called when a new
/// booking starts on the home screen, so a carrier id left over from an
/// earlier booking can never be sent with a different carrier's name.
Future<void> clearSelectedOffer() async {
  final prefs = await SharedPreferences.getInstance();
  const keys = [
    'delivery_option_id', 'delivery_option_code', 'delivery_option_label',
    'delivery_option_name_en', 'delivery_option_name_ar',
    'delivery_option_subtitle_ar', 'delivery_option_subtitle_en',
    'delivery_option_badge_ar', 'delivery_option_badge_en',
    'delivery_option_eta_min', 'delivery_option_eta_max',
    'delivery_option_price', 'delivery_option_badge_color',
    'selected_quote_id',
    'selected_courier_id', 'selected_courier_name', 'selected_courier_logo',
    'selected_carrier_id',
  ];
  for (final k in keys) {
    await prefs.remove(k);
  }
}

/// Stable key for a carrier across screens (carrier_id when known).
String offerCarrierKey(lk.CourierCompany c) =>
    (c.carrierId ?? '').isNotEmpty ? c.carrierId! : 'id:${c.id}';

/// The offer picked on the home screen. The offers screen uses it to skip
/// itself when the same carrier still has the same price for the parcel.
class HomeOfferPick {
  final String carrierKey;
  final double price;
  final String destKey; // destination the price was for (lat,lng to 3 dp)

  const HomeOfferPick({required this.carrierKey, required this.price, required this.destKey});
}

const _kHomePick = 'home_offer_pick';

Future<void> rememberHomePick(HomeOfferPick p) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    _kHomePick,
    jsonEncode({'carrier': p.carrierKey, 'price': p.price, 'dest': p.destKey}),
  );
}

Future<HomeOfferPick?> readHomePick() async {
  final prefs = await SharedPreferences.getInstance();
  final s = prefs.getString(_kHomePick);
  if (s == null || s.isEmpty) return null;
  try {
    final m = jsonDecode(s) as Map<String, dynamic>;
    return HomeOfferPick(
      carrierKey: (m['carrier'] ?? '').toString(),
      price: (m['price'] as num?)?.toDouble() ?? 0,
      destKey: (m['dest'] ?? '').toString(),
    );
  } catch (_) {
    return null;
  }
}

Future<void> clearHomePick() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(_kHomePick);
}