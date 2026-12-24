import 'package:shared_preferences/shared_preferences.dart';

/// A place as the carriers know it, from the carrier location API:
///   GET areas/list?type=states                 → state  (محافظة)
///   GET areas/list?type=welayas&parent_id=14   → wilaya (ولاية)
///   GET areas/list?type=areas&parent_id=4000   → area   (منطقة)
///
/// Used for both the pickup and the destination. The server translates these
/// ids to each carrier's own ids, so the user picks the place once.
class DeliveryArea {
  final int stateId;
  final int welayaId;
  final int areaId;
  final String stateName;
  final String welayaName;
  final String areaName;

  /// English names (may be empty) — used to find the place on the map.
  final String stateNameEn;
  final String welayaNameEn;
  final String areaNameEn;

  /// Approximate map position of the area (from geocoding), if known.
  final double? lat;
  final double? lng;

  const DeliveryArea({
    required this.stateId,
    required this.welayaId,
    required this.areaId,
    required this.stateName,
    required this.welayaName,
    required this.areaName,
    this.stateNameEn = '',
    this.welayaNameEn = '',
    this.areaNameEn = '',
    this.lat,
    this.lng,
  });

  DeliveryArea withPosition(double lat, double lng) => DeliveryArea(
        stateId: stateId,
        welayaId: welayaId,
        areaId: areaId,
        stateName: stateName,
        welayaName: welayaName,
        areaName: areaName,
        stateNameEn: stateNameEn,
        welayaNameEn: welayaNameEn,
        areaNameEn: areaNameEn,
        lat: lat,
        lng: lng,
      );

  /// «النهضة، العامرات - مسقط»
  String get label {
    final parts = <String>[
      if (areaName.isNotEmpty) areaName,
      if (welayaName.isNotEmpty && welayaName != areaName) welayaName,
    ];
    final head = parts.join('، ');
    return stateName.isEmpty || stateName == welayaName ? head : '$head - $stateName';
  }

  /// Key that ties an area to one map position (3 decimals ≈ 100 m).
  static String positionKey(double lat, double lng) =>
      '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';

  // Stored under "<prefix>_state_id" … — prefix is "dest" or "pickup".
  Future<void> save({String prefix = 'dest'}) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt('${prefix}_state_id', stateId);
    await p.setInt('${prefix}_welaya_id', welayaId);
    await p.setInt('${prefix}_area_id', areaId);
    await p.setString('${prefix}_state_name', stateName);
    await p.setString('${prefix}_welaya_name', welayaName);
    await p.setString('${prefix}_area_name', areaName);
    await p.setString('${prefix}_state_name_en', stateNameEn);
    await p.setString('${prefix}_welaya_name_en', welayaNameEn);
    await p.setString('${prefix}_area_name_en', areaNameEn);
    if (lat != null && lng != null) {
      await p.setDouble('${prefix}_area_lat', lat!);
      await p.setDouble('${prefix}_area_lng', lng!);
      // The offers screen only reuses the area for this same map position.
      await p.setString('${prefix}_area_for', positionKey(lat!, lng!));
    }
  }

  static Future<DeliveryArea?> load({String prefix = 'dest'}) async {
    final p = await SharedPreferences.getInstance();
    final s = p.getInt('${prefix}_state_id');
    final w = p.getInt('${prefix}_welaya_id');
    final a = p.getInt('${prefix}_area_id');
    if (s == null || w == null || a == null || s <= 0 || w <= 0 || a <= 0) return null;
    return DeliveryArea(
      stateId: s,
      welayaId: w,
      areaId: a,
      stateName: p.getString('${prefix}_state_name') ?? '',
      welayaName: p.getString('${prefix}_welaya_name') ?? '',
      areaName: p.getString('${prefix}_area_name') ?? '',
      stateNameEn: p.getString('${prefix}_state_name_en') ?? '',
      welayaNameEn: p.getString('${prefix}_welaya_name_en') ?? '',
      areaNameEn: p.getString('${prefix}_area_name_en') ?? '',
      lat: p.getDouble('${prefix}_area_lat'),
      lng: p.getDouble('${prefix}_area_lng'),
    );
  }

  static Future<void> clear({String prefix = 'dest'}) async {
    final p = await SharedPreferences.getInstance();
    for (final k in [
      'state_id', 'welaya_id', 'area_id', 'state_name', 'welaya_name', 'area_name',
      'state_name_en', 'welaya_name_en', 'area_name_en', 'area_lat', 'area_lng', 'area_for',
    ]) {
      await p.remove('${prefix}_$k');
    }
  }
}
