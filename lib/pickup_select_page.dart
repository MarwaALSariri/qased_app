// ====================== SEER Pickup Location Screen ======================
// The pickup is chosen from the carrier location API, step by step:
//   المحافظة (areas/list?type=states) → الولاية (type=welayas&parent_id=…)
//   → المنطقة (type=areas&parent_id=…)
// The screen itself is DeliveryAreaPicker; this file decides what happens
// once an area is chosen: find it on the map, save it, return to Home.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'delivery_area_picker.dart';

// ---------------------- Models (kept for older callers) ----------------------

class PlaceResult {
  final String title;
  final String address;
  final double lat;
  final double lng;

  const PlaceResult({
    required this.title,
    required this.address,
    required this.lat,
    required this.lng,
  });
}

class PickupLocation {
  final double lat;
  final double lng;
  final String label;

  const PickupLocation(this.lat, this.lng, this.label);

  String toPrefsString() => '$lat|$lng|$label';

  static PickupLocation? fromPrefsString(String s) {
    try {
      final i = s.indexOf('|');
      final j = s.indexOf('|', i + 1);
      if (i == -1 || j == -1) return null;
      return PickupLocation(
        double.parse(s.substring(0, i)),
        double.parse(s.substring(i + 1, j)),
        s.substring(j + 1),
      );
    } catch (_) {
      return null;
    }
  }
}

Future<void> savePickupToPrefs(PickupLocation p) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('pickup_location', p.toPrefsString());
  await prefs.setDouble('pickup_lat', p.lat);
  await prefs.setDouble('pickup_lng', p.lng);
  await prefs.setString('pickup_label', p.label);
}

// ---------------------- Screen ----------------------

/// Returns `{'lat': double, 'lng': double, 'label': String}` (or null if the
/// user backs out). The chosen area is also saved under the "pickup_" keys.
class PickupSearchPagePhoton extends StatefulWidget {
  const PickupSearchPagePhoton({super.key});

  @override
  State<PickupSearchPagePhoton> createState() => _PickupSearchPagePhotonState();
}

class _PickupSearchPagePhotonState extends State<PickupSearchPagePhoton> {
  DeliveryArea? _current;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    DeliveryArea.load(prefix: 'pickup').then((a) {
      if (!mounted) return;
      setState(() {
        _current = a;
        _ready = true;
      });
    });
  }

  Future<void> _onPicked(DeliveryArea area) async {
    final prefs = await SharedPreferences.getInstance();

    // Areas have no coordinates in the API — look the name up on the map.
    final pos = await locateArea(area);
    final lat = pos?.lat ?? prefs.getDouble('pickup_lat') ?? 23.5880;
    final lng = pos?.lng ?? prefs.getDouble('pickup_lng') ?? 58.3829;

    final located = area.withPosition(lat, lng);
    await located.save(prefix: 'pickup');
    await savePickupToPrefs(PickupLocation(lat, lng, located.label));

    if (!mounted) return;
    if (pos == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('اخترنا المنطقة، لكن لم نجدها على الخريطة بدقة. يمكنك تعديل النقطة من الخريطة.'),
      ));
    }
    Navigator.of(context).pop(<String, dynamic>{'lat': lat, 'lng': lng, 'label': located.label});
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return DeliveryAreaPicker(
      role: AreaRole.pickup,
      current: _current,
      onPicked: _onPicked,
    );
  }
}
// ====================== End SEER Pickup Location Screen ======================
