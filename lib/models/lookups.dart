import 'dart:ui';

class PackageSize {
  final int id; final String code, nameAr, nameEn;
  final double? minKg, maxKg;
  PackageSize({required this.id, required this.code, required this.nameAr, required this.nameEn, this.minKg, this.maxKg});
  factory PackageSize.fromJson(Map<String,dynamic> j) => PackageSize(
    id: j['id'], code: j['code'], nameAr: j['name_ar'], nameEn: j['name_en'],
    minKg: j['min_kg'] == null ? null : double.tryParse(j['min_kg'].toString()),
    maxKg: j['max_kg'] == null ? null : double.tryParse(j['max_kg'].toString()),
  );
}

class ContentTypeM {
  final int id; final String code, nameAr, nameEn;
  final bool isFragile, requiresPermit;
  ContentTypeM({required this.id, required this.code, required this.nameAr, required this.nameEn, required this.isFragile, required this.requiresPermit});
  factory ContentTypeM.fromJson(Map<String,dynamic> j) => ContentTypeM(
    id: j['id'], code: j['code'], nameAr: j['name_ar'], nameEn: j['name_en'],
    isFragile: j['is_fragile']==1 || j['is_fragile']==true,
    requiresPermit: j['requires_permit']==1 || j['requires_permit']==true,
  );
}

class DeliveryTypeM {
  final int id; final String code, nameAr, nameEn, fromKind, toKind;
  DeliveryTypeM({required this.id, required this.code, required this.nameAr, required this.nameEn, required this.fromKind, required this.toKind});
  factory DeliveryTypeM.fromJson(Map<String,dynamic> j) => DeliveryTypeM(
    id: j['id'], code: j['code'], nameAr: j['name_ar'], nameEn: j['name_en'],
    fromKind: j['from_kind'], toKind: j['to_kind'],
  );
}

class CourierCompany {
  final int id; final String code, nameAr, nameEn; final String? logoUrl;

  /// The aggregator's carrier id (a UUID string such as `carrier-nool-000001`).
  /// Send this as `carrier_id` when creating a shipment. [id] stays an int for
  /// the older screens that key their pickers off it.
  final String? carrierId;

  CourierCompany({required this.id, required this.code, required this.nameAr,
      required this.nameEn, this.logoUrl, this.carrierId});

  factory CourierCompany.fromJson(Map<String,dynamic> j) {
    final rawId = j['id'];
    // Aggregator ids are strings; legacy ids were ints. Accept both.
    final intId = rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '') ?? 0;
    final name  = (j['name_en'] ?? j['name'] ?? j['slug'] ?? '').toString();
    return CourierCompany(
      id: intId,
      code: (j['code'] ?? j['slug'] ?? '').toString(),
      nameAr: (j['name_ar'] ?? name).toString(),
      nameEn: name,
      logoUrl: j['logo_url']?.toString(),
      carrierId: (j['carrier_id'] ?? (rawId is String ? rawId : null))?.toString(),
    );
  }
}


Color? _parseHexColor(String? hex) {
  if (hex == null) return null;
  var v = hex.trim();
  if (v.isEmpty) return null;
  // Accept "#RRGGBB", "#AARRGGBB", "RRGGBB", "0xAARRGGBB"
  if (v.startsWith('#')) v = v.substring(1);
  if (v.startsWith('0x') || v.startsWith('0X')) {
    return Color(int.parse(v));
  }
  // If only RGB is provided, assume FF alpha
  if (v.length == 6) v = 'FF$v';
  return Color(int.parse('0x$v'));
}

class DeliveryOption {
  final int id;
  final int courierCompanyId;
  final int deliveryTypeId;
  final String code;
  final String nameAr;
  final String nameEn;

  final String? subtitleAr;
  final String? subtitleEn;

  final String? badgeAr;         // label text (ar)
  final String? badgeEn;
  // label text (en)
  final Color? badgeColor;       // parsed from hex column

  final int? etaMinHours;
  final int? etaMaxHours;
  final double? priceOmr;

  // joined from courier_companies
  final String? companyNameAr;
  final String? companyNameEn;
  final String? companyLogoUrl;

  DeliveryOption({
    required this.id,
    required this.courierCompanyId,
    required this.deliveryTypeId,
    required this.code,
    required this.nameAr,
    required this.nameEn,
    this.subtitleAr,
    this.subtitleEn,
    this.badgeAr,
    this.badgeEn,
    this.badgeColor,
    this.etaMinHours,
    this.etaMaxHours,
    this.priceOmr,
    this.companyNameAr,
    this.companyNameEn,
    this.companyLogoUrl,
  });

  factory DeliveryOption.fromJson(Map<String, dynamic> j) {
    // NOTE: keys here match your PHP / SQL columns (snake_case)
    final String? badgeHex = j['badge_color']?.toString();

    double? _toDouble(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    int? _toInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      return int.tryParse(v.toString());
    }

    return DeliveryOption(
      id: _toInt(j['id']) ?? 0,
      courierCompanyId: _toInt(j['courier_company_id']) ?? 0,
      deliveryTypeId: _toInt(j['delivery_type_id']) ?? 0,
      code: (j['code'] ?? '').toString(),
      nameAr: (j['name_ar'] ?? '').toString(),
      nameEn: (j['name_en'] ?? '').toString(),

      subtitleAr: j['subtitle_ar']?.toString(),
      subtitleEn: j['subtitle_en']?.toString(),

      // Expecting API fields: badge_label_ar, badge_label_en, badge_color
      badgeAr: j['badge_label_ar']?.toString() ?? j['badge_ar']?.toString(),
      badgeEn: j['badge_label_en']?.toString() ?? j['badge_en']?.toString(),
      badgeColor: _parseHexColor(badgeHex),

      etaMinHours: _toInt(j['eta_min_hours']),
      etaMaxHours: _toInt(j['eta_max_hours']),
      priceOmr: _toDouble(j['price_omr']),

      companyNameAr: j['company_name_ar']?.toString(),
      companyNameEn: j['company_name_en']?.toString(),
      companyLogoUrl: j['company_logo_url']?.toString(),
    );
  }
}

class Lookups {
  final List<PackageSize> sizes;
  final List<ContentTypeM> contents;
  final List<DeliveryTypeM> deliveryTypes;
  final List<CourierCompany> couriers;
  final List<DeliveryOption> options;
  Lookups({required this.sizes, required this.contents, required this.deliveryTypes, required this.couriers, required this.options});
}