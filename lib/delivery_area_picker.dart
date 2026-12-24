import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:http/http.dart' as http;

import 'aggregator_api.dart';
import 'api_client.dart';
import 'keys.dart';
import 'ui/fx_ui.dart';

/// What the place is for — changes the wording and where it's stored.
enum AreaRole { pickup, destination }

/// Pick a place the way the carriers know it — step by step from the
/// carrier location API, or by searching the name:
///
///   1. المحافظة  GET areas/list?type=states
///   2. الولاية   GET areas/list?type=welayas&parent_id={state id}
///   3. المنطقة   GET areas/list?type=areas&parent_id={wilaya id}
///
/// (The app calls /api/locations/areas, which serves Nool's areas/list and
/// caches it.)
///
/// With [onPicked] the caller decides what happens next (pickup and
/// destination screens). Without it the screen saves the area as the
/// destination and pops it (offers screen: "change area").
class DeliveryAreaPicker extends StatefulWidget {
  final AreaRole role;

  /// Text to search for straight away (e.g. a place name).
  final String? hint;
  final DeliveryArea? current;

  /// Called with the chosen area. While it runs the screen shows a spinner.
  final Future<void> Function(DeliveryArea area)? onPicked;

  const DeliveryAreaPicker({
    Key? key,
    this.role = AreaRole.destination,
    this.hint,
    this.current,
    this.onPicked,
  }) : super(key: key);

  static Future<DeliveryArea?> open(BuildContext context, {String? hint, DeliveryArea? current}) {
    return Navigator.of(context).push<DeliveryArea>(
      MaterialPageRoute(builder: (_) => DeliveryAreaPicker(hint: hint, current: current)),
    );
  }

  @override
  State<DeliveryAreaPicker> createState() => _DeliveryAreaPickerState();
}

/// Map position for an area. Areas have no coordinates in the carrier API,
/// so the name is looked up:
///   1. Google Geocoding (knows Omani neighbourhoods like «المعبيلة الثامنة»)
///   2. the phone's geocoder (Apple / Android) as a fallback
/// Each tries the area first, then the wilaya, then the state. Results
/// outside Oman are ignored. Null if nothing is found.
Future<({double lat, double lng})?> locateArea(DeliveryArea a) async {
  String join(List<String> parts) => parts.where((s) => s.trim().isNotEmpty).join(', ');
  final queries = <String>[
    join([a.areaName, a.welayaName, a.stateName]),
    join([a.areaNameEn, a.welayaNameEn, a.stateNameEn]),
    join([a.welayaName, a.stateName]),
    join([a.welayaNameEn, a.stateNameEn]),
  ].where((q) => q.isNotEmpty).toSet().toList();

  bool inOman(double lat, double lng) => lat > 16.5 && lat < 26.6 && lng > 51.8 && lng < 60.0;

  // 1) Google Geocoding — same key as the Directions call.
  for (final q in queries) {
    try {
      final uri = Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
        'address': q,
        'components': 'country:OM',
        'language': 'ar',
        'key': GOOGLE_MAPS_WEB_KEY,
      });
      final res = await http.get(uri).timeout(const Duration(seconds: 8));
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      if (data['status'] != 'OK') {
        debugPrint('Geocoding "$q": ${data['status']} ${data['error_message'] ?? ''}');
        if (data['status'] == 'REQUEST_DENIED') break; // key not enabled → skip to fallback
        continue;
      }
      for (final r in (data['results'] as List)) {
        final types = ((r['types'] as List?) ?? const []).cast<String>();
        // "Oman" or a whole governorate isn't a useful point.
        if (types.contains('country') || types.contains('administrative_area_level_1')) continue;
        final loc = r['geometry']?['location'];
        final lat = (loc?['lat'] as num?)?.toDouble();
        final lng = (loc?['lng'] as num?)?.toDouble();
        if (lat != null && lng != null && inOman(lat, lng)) return (lat: lat, lng: lng);
      }
    } catch (e) {
      debugPrint('Geocoding "$q" failed: $e');
    }
  }

  // 2) The phone's geocoder.
  for (final q in queries) {
    try {
      final found = await locationFromAddress('$q, Oman').timeout(const Duration(seconds: 8));
      for (final l in found) {
        if (inOman(l.latitude, l.longitude)) return (lat: l.latitude, lng: l.longitude);
      }
    } catch (_) {
      // not found → next, broader query
    }
  }
  return null;
}

class _Place {
  final int id;
  final String nameAr;
  final String nameEn;
  const _Place(this.id, this.nameAr, this.nameEn);

  String get name => nameAr.trim().isNotEmpty ? nameAr.trim() : nameEn.trim();

  static _Place from(Map<String, dynamic> m) => _Place(
    int.tryParse('${m['id']}') ?? 0,
    (m['name_ar'] ?? m['name'] ?? '').toString(),
    (m['name_en'] ?? '').toString(),
  );
}

class _DeliveryAreaPickerState extends State<DeliveryAreaPicker> {
  final _search = TextEditingController();
  Timer? _debounce;

  // Drill-down: states → welayas → areas
  _Place? _state;
  _Place? _welaya;
  List<_Place> _items = [];
  bool _loading = true;
  String? _error;

  // Name search
  bool _searching = false;
  List<Map<String, dynamic>> _results = [];

  bool _finishing = false;

  bool get _isPickup => widget.role == AreaRole.pickup;
  int get _step => _state == null ? 0 : (_welaya == null ? 1 : 2);

  @override
  void initState() {
    super.initState();
    _loadLevel();
    final hint = (widget.hint ?? '').trim();
    if (hint.length >= 2) {
      _search.text = hint;
      _runSearch(hint);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadLevel() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = switch (_step) {
        0 => await api.locationAreas('states'),
        1 => await api.locationAreas('welayas', parentId: _state!.id),
        _ => await api.locationAreas('areas', parentId: _welaya!.id),
      };
      if (!mounted) return;
      setState(() {
        _items = rows.map(_Place.from).where((p) => p.id > 0).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        _loading = false;
      });
    } on AggregatorException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.firstError;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _runSearch(q));
  }

  Future<void> _runSearch(String q) async {
    q = q.trim();
    if (q.length < 2) {
      setState(() {
        _searching = false;
        _results = [];
      });
      return;
    }
    setState(() => _searching = true);
    try {
      final rows = await api.searchAreas(q);
      if (!mounted || _search.text.trim() != q) return;
      setState(() {
        _results = rows;
        _searching = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _results = [];
        _searching = false;
      });
    }
  }

  void _clearSearch() {
    _search.clear();
    setState(() {
      _results = [];
      _searching = false;
    });
  }

  void _tap(_Place p) {
    if (_step == 0) {
      setState(() => _state = p);
      _loadLevel();
    } else if (_step == 1) {
      setState(() => _welaya = p);
      _loadLevel();
    } else {
      _finish(DeliveryArea(
        stateId: _state!.id,
        welayaId: _welaya!.id,
        areaId: p.id,
        stateName: _state!.name,
        welayaName: _welaya!.name,
        areaName: p.name,
        stateNameEn: _state!.nameEn,
        welayaNameEn: _welaya!.nameEn,
        areaNameEn: p.nameEn,
      ));
    }
  }

  void _tapResult(Map<String, dynamic> r) {
    String s(String k) => (r[k] ?? '').toString().trim();
    String pick(String ar, String en) => s(ar).isNotEmpty ? s(ar) : s(en);

    _finish(DeliveryArea(
      stateId: int.tryParse('${r['state_id']}') ?? 0,
      welayaId: int.tryParse('${r['welaya_id']}') ?? 0,
      areaId: int.tryParse('${r['area_id']}') ?? 0,
      stateName: pick('state_ar', 'state_en'),
      welayaName: pick('welaya_ar', 'welaya_en'),
      areaName: pick('area_ar', 'area_en'),
      stateNameEn: s('state_en'),
      welayaNameEn: s('welaya_en'),
      areaNameEn: s('area_en'),
    ));
  }

  Future<void> _finish(DeliveryArea area) async {
    if (_finishing) return;
    if (area.stateId <= 0 || area.welayaId <= 0 || area.areaId <= 0) return;
    FocusScope.of(context).unfocus();

    if (widget.onPicked != null) {
      setState(() => _finishing = true);
      try {
        await widget.onPicked!(area);
      } finally {
        if (mounted) setState(() => _finishing = false);
      }
      return;
    }

    await area.save();
    if (!mounted) return;
    Navigator.of(context).pop(area);
  }

  void _stepBack() {
    setState(() {
      if (_welaya != null) {
        _welaya = null;
      } else {
        _state = null;
      }
    });
    _loadLevel();
  }

  // ───────────────────────────────── UI ─────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final showSearch = _search.text.trim().length >= 2;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: FxColors.surface,
        appBar: AppBar(
          backgroundColor: FxColors.surface,
          foregroundColor: FxColors.ink,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          title: Text(
            _isPickup ? 'موقع الاستلام' : 'موقع التسليم',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
        ),
        body: Stack(
          children: [
            Column(
              children: [
                _heading(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: _searchField(),
                ),
                if (widget.current != null && !showSearch && _step == 0) _currentTile(widget.current!),
                if (!showSearch) _stepper(),
                Expanded(child: showSearch ? _searchList() : _levelList()),
              ],
            ),
            if (_finishing)
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.white.withOpacity(.7),
                  child: const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: FxColors.primary),
                        SizedBox(height: 12),
                        Text('نحدد الموقع على الخريطة…', style: TextStyle(color: FxColors.muted)),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _heading() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: FxColors.grad, borderRadius: BorderRadius.circular(22)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isPickup ? 'من أين نستلم شحنتك؟' : 'أين سنوصل الشحنة؟',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'اختر المحافظة ثم الولاية ثم المنطقة — هكذا تسعّر شركات التوصيل.',
                  style: TextStyle(color: Colors.white.withOpacity(.85), fontSize: 12, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.14),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              _isPickup ? Icons.inventory_2_rounded : Icons.near_me_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _searchField() => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: FxColors.line),
    ),
    child: TextField(
      controller: _search,
      onChanged: (v) {
        setState(() {});
        _onSearchChanged(v);
      },
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'أو ابحث باسم المنطقة أو الولاية',
        hintStyle: const TextStyle(color: FxColors.muted, fontSize: 13),
        prefixIcon: const Icon(Icons.search_rounded, color: FxColors.primary),
        suffixIcon: _search.text.isEmpty
            ? null
            : IconButton(icon: const Icon(Icons.close_rounded), onPressed: _clearSearch),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 15),
      ),
    ),
  );

  Widget _currentTile(DeliveryArea a) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
    child: FxTapCard(
      onTap: () => _finish(a),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, color: FxColors.success, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text('المحدد حالياً: ${a.label}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ],
      ),
    ),
  );

  /// ① المحافظة — ② الولاية — ③ المنطقة, with the choices made so far.
  Widget _stepper() {
    Widget dot(int i, String label, String? picked) {
      final done = _step > i;
      final active = _step == i;
      return Expanded(
        child: InkWell(
          onTap: done
              ? () {
            setState(() {
              if (i == 0) {
                _state = null;
                _welaya = null;
              } else if (i == 1) {
                _welaya = null;
              }
            });
            _loadLevel();
          }
              : null,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: done ? FxColors.success : (active ? FxColors.primary : Colors.white),
                    border: Border.all(color: done || active ? Colors.transparent : FxColors.line),
                  ),
                  child: done
                      ? const Icon(Icons.check_rounded, size: 15, color: Colors.white)
                      : Text('${i + 1}',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: active ? Colors.white : FxColors.muted)),
                ),
                const SizedBox(height: 4),
                Text(
                  picked ?? label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active || done ? FontWeight.w800 : FontWeight.w500,
                    color: done ? FxColors.ink : (active ? FxColors.primary : FxColors.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Row(
        children: [
          dot(0, 'المحافظة', _state?.name),
          dot(1, 'الولاية', _welaya?.name),
          dot(2, 'المنطقة', null),
        ],
      ),
    );
  }

  Widget _levelList() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(16), child: FxSkeletonList(count: 6));
    }
    if (_error != null) {
      return FxEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'تعذر تحميل المناطق',
        message: _error!,
        action: FxGradientButton(label: 'حاول مجددًا', icon: Icons.refresh_rounded, onPressed: _loadLevel),
      );
    }
    if (_items.isEmpty) {
      return FxEmptyState(
        icon: Icons.location_off_outlined,
        title: 'لا توجد مناطق هنا',
        message: 'ارجع واختر ولاية أخرى، أو ابحث بالاسم.',
        action: _step > 0
            ? FxGradientButton(label: 'رجوع', icon: Icons.arrow_forward_rounded, onPressed: _stepBack)
            : null,
      );
    }

    final hint = switch (_step) { 0 => 'اختر المحافظة', 1 => 'اختر الولاية', _ => 'اختر المنطقة' };
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _items.length + 1,
      separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 4 : 8),
      itemBuilder: (_, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(hint,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: FxColors.ink)),
                ),
                if (_step > 0)
                  TextButton.icon(
                    onPressed: _stepBack,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                    label: const Text('رجوع'),
                  ),
              ],
            ),
          );
        }
        final p = _items[i - 1];
        final sub = p.nameEn.trim().isNotEmpty && p.nameEn.trim() != p.name ? p.nameEn.trim() : null;
        return FxTapCard(
          onTap: () => _tap(p),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(
            children: [
              Icon(_step == 2 ? Icons.place_rounded : Icons.map_outlined, size: 20, color: FxColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    if (sub != null) Text(sub, style: const TextStyle(fontSize: 11.5, color: FxColors.muted)),
                  ],
                ),
              ),
              Icon(_step == 2 ? Icons.check_rounded : Icons.chevron_left_rounded,
                  color: FxColors.muted.withOpacity(.7)),
            ],
          ),
        );
      },
    );
  }

  Widget _searchList() {
    if (_searching && _results.isEmpty) {
      return const Padding(padding: EdgeInsets.all(16), child: FxSkeletonList(count: 4));
    }
    if (_results.isEmpty) {
      return FxEmptyState(
        icon: Icons.search_off_rounded,
        title: 'لا نتائج',
        message: 'جرّب اسماً آخر، أو اختر المحافظة ثم الولاية ثم المنطقة.',
        action: FxGradientButton(label: 'اختيار خطوة بخطوة', icon: Icons.list_rounded, onPressed: _clearSearch),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final r = _results[i];
        String t(String ar, String en) {
          final a = (r[ar] ?? '').toString().trim();
          return a.isNotEmpty ? a : (r[en] ?? '').toString().trim();
        }

        return FxTapCard(
          onTap: () => _tapResult(r),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.place_rounded, size: 20, color: FxColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('area_ar', 'area_en'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    Text('${t('welaya_ar', 'welaya_en')} - ${t('state_ar', 'state_en')}',
                        style: const TextStyle(fontSize: 12, color: FxColors.muted)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}