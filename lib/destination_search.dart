// ====================== SEER Destination Screen ======================
// The destination is chosen from the carrier location API, step by step:
//   المحافظة (areas/list?type=states) → الولاية (type=welayas&parent_id=…)
//   → المنطقة (type=areas&parent_id=…)
// Those ids are what Nool / Genacom / MagicDeliver price and deliver by, so
// the offers screen can show live prices straight away.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'delivery_area_picker.dart';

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

class DestinationLocation {
  final double lat;
  final double lng;
  final String label;

  const DestinationLocation(this.lat, this.lng, this.label);

  String toPrefsString() => '$lat|$lng|$label';

  static DestinationLocation? fromPrefsString(String value) {
    try {
      final first = value.indexOf('|');
      final second = value.indexOf('|', first + 1);
      if (first < 0 || second < 0) return null;
      return DestinationLocation(
        double.parse(value.substring(0, first)),
        double.parse(value.substring(first + 1, second)),
        value.substring(second + 1),
      );
    } catch (_) {
      return null;
    }
  }
}

Future<void> saveDestinationToPrefs(DestinationLocation destination) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('destination_location', destination.toPrefsString());
}

/// Returns a [PlaceResult] for the chosen area (Home draws the route with it),
/// or null if the user backs out. The area ids are saved under the "dest_"
/// keys for the offers and summary screens.
class DestinationSearchPagePhoton extends StatefulWidget {
  const DestinationSearchPagePhoton({super.key});

  @override
  State<DestinationSearchPagePhoton> createState() => _DestinationSearchPagePhotonState();
}

class _DestinationSearchPagePhotonState extends State<DestinationSearchPagePhoton> {
  DeliveryArea? _current;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    DeliveryArea.load().then((a) {
      if (!mounted) return;
      setState(() {
        _current = a;
        _ready = true;
      });
    });
  }

  Future<void> _onPicked(DeliveryArea area) async {
    debugPrint('📍 [Destination] picked → '
        'state_id=${area.stateId} (${area.stateName}) | '
        'welaya_id=${area.welayaId} (${area.welayaName}) | '
        'area_id=${area.areaId} (${area.label})');

    final prefs = await SharedPreferences.getInstance();

    // Areas have no coordinates in the API — look the name up on the map.
    final pos = await locateArea(area);
    final lat = pos?.lat ?? 23.5880;   // Muscat, if the area can't be found
    final lng = pos?.lng ?? 58.3829;

    final located = area.withPosition(lat, lng);
    debugPrint('📍 [Destination] located at lat=$lat lng=$lng '
        '(${pos == null ? "fallback Muscat" : "found on map"})');
    await located.save(); // dest_* keys + dest_area_for (ties it to this point)

    await prefs.setDouble('destination_lat', lat);
    await prefs.setDouble('destination_lng', lng);
    await prefs.setString('destination_label', located.label);
    await saveDestinationToPrefs(DestinationLocation(lat, lng, located.label));
    await prefs.remove('selected_quote_id'); // new destination → new prices

    if (!mounted) return;
    if (pos == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('اخترنا المنطقة، لكن لم نجدها على الخريطة بدقة. الأسعار تعتمد على المنطقة المختارة.'),
      ));
    }
    Navigator.of(context).pop(PlaceResult(
      title: located.label,
      address: [located.welayaName, located.stateName].where((s) => s.isNotEmpty).join(' - '),
      lat: lat,
      lng: lng,
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return DeliveryAreaPicker(
      role: AreaRole.destination,
      current: _current,
      onPicked: _onPicked,
    );
  }
}
// ====================== End SEER Destination Screen ======================
