import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qased_app/api_client.dart';
import 'package:qased_app/models/lookups.dart';

import 'auth_guard.dart';
import 'delivery_area_picker.dart';
import 'delivery_details_page.dart';
import 'delivery_offers_page.dart';
import 'selected_offer.dart';

class FilterConfirme extends StatefulWidget {
  const FilterConfirme({super.key});

  @override
  State<FilterConfirme> createState() => _FilterConfirmeState();
}

class _FilterConfirmeState extends State<FilterConfirme>
    with SingleTickerProviderStateMixin {
// Lookups
  Future<Lookups>? _future;
  List<PackageSize> _sizes = [];
  List<ContentTypeM> _contents = [];
  List<DeliveryTypeM> _delivery = [];
  List<CourierCompany> _couriers = [];
  List<DeliveryOption> _options = [];

// Selections
  int? _selectedSizeId;
  int _count = 1;
  final Set<int> _selectedContentIds = {};
  int? _selectedDeliveryTypeId;
  int? _selectedCourierId;
  bool _allCouriersSelected = false;
  bool _allDeliveryTypesSelected = false;

// ── Carrier picked on the home screen ───────────────────────────────
// Re-priced here for the size × count entered, so the person continues
// straight to sender/receiver details with the real price.
  HomeOfferPick? _homePick;
  DeliveryArea? _area;
  String _pickedName = '';
  String _pickedLogo = '';
  DeliveryOption? _pickedOption;
  CourierCompany? _pickedCourier;
  String? _pickedQuoteId;
  bool _quoteLoading = false;
  String? _quoteError;
  double _weightKg = 1;
  Timer? _quoteDebounce;
  int _quoteSeq = 0;
  bool _confirming = false; // login check + rate call after pressing continue

  bool get _hasHomePick => _homePick != null && _area != null;

// UI
  late final AnimationController _fadeCtrl;
  late final Animation<double> _fadeAnimation;

  final TextEditingController _otherDetailsCtrl = TextEditingController();

  Color get _primary => const Color(0xFF02C484);
  Color get _navy => const Color(0xFF02754F);
  Color get _teal => const Color(0xFF02C484);
  Color get _background => const Color(0xFFF5FBF8);
  Color get _cardBg => Colors.white;
  Color get _selectedBg => const Color(0xFFE5F8F0);
  Color get _border => const Color(0xFFDCEDE5);
  Color get _textPrimary => const Color(0xFF17352B);
  Color get _textSecondary => const Color(0xFF71877D);

// Safely converts numeric values from Maps or API data.
  double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  /// Normalizes a location into {'lat', 'lng', 'label'}.
  Map<String, dynamic>? _normalizeLocation(dynamic location) {
    if (location == null) return null;

    dynamic latitude;
    dynamic longitude;
    dynamic label;

    if (location is Map) {
      latitude = location['lat'] ?? location['latitude'];
      longitude = location['lng'] ?? location['lon'] ?? location['longitude'];
      label = location['label'] ??
          location['address'] ??
          location['name'] ??
          location['description'] ??
          '';
    } else {
      try {
        latitude = location.lat;
      } catch (_) {
        try {
          latitude = location.latitude;
        } catch (_) {
          latitude = null;
        }
      }
      try {
        longitude = location.lng;
      } catch (_) {
        try {
          longitude = location.longitude;
        } catch (_) {
          try {
            longitude = location.lon;
          } catch (_) {
            longitude = null;
          }
        }
      }
      try {
        label = location.label;
      } catch (_) {
        try {
          label = location.address;
        } catch (_) {
          label = '';
        }
      }
    }

    final lat = _toDouble(latitude);
    final lng = _toDouble(longitude);

    if (lat == null && lng == null &&
        (label == null || label.toString().trim().isEmpty)) {
      debugPrint('Unable to normalize location: $location');
      return null;
    }

    return {'lat': lat, 'lng': lng, 'label': label?.toString() ?? ''};
  }

  Future<void> _loadSavedDefaults() async {
    final prefs = await SharedPreferences.getInstance();

    _selectedSizeId = prefs.getInt('filter_size_id');
    if (_selectedSizeId == 0) _selectedSizeId = null;
    _selectedDeliveryTypeId = prefs.getInt('filter_delivery_type_id');
    if (_selectedDeliveryTypeId == 0) _selectedDeliveryTypeId = null;
    _selectedCourierId = prefs.getInt('filter_courier_id');
    if (_selectedCourierId == 0) _selectedCourierId = null;

    _count = prefs.getInt('filter_count') ?? 1;
    if (_count < 1) _count = 1;

    _allCouriersSelected = prefs.getBool('filter_all_couriers') ?? false;
    _allDeliveryTypesSelected =
        prefs.getBool('filter_all_delivery_types') ?? false;

    final contentList = prefs.getStringList('filter_content_ids');
    if (contentList != null) {
      _selectedContentIds
        ..clear()
        ..addAll(contentList.map((v) => int.tryParse(v)).whereType<int>());
    }

    _otherDetailsCtrl.text = prefs.getString('filter_other_details') ?? '';
  }

  /// The carrier picked on the home screen — only if it belongs to the
  /// current destination and its delivery area is known.
  Future<void> _loadHomePick() async {
    final pick = await readHomePick();
    if (pick == null) return;
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('destination_lat');
    final lng = prefs.getDouble('destination_lng');
    if (lat == null || lng == null) return;
    final key = '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';
    if (key != pick.destKey) return;
    if ((prefs.getString('dest_area_for') ?? '') != key) return;
    final area = await DeliveryArea.load();
    if (area == null) return;

    _homePick = pick;
    _area = area;
    _pickedName = prefs.getString('selected_courier_name') ?? '';
    _pickedLogo = prefs.getString('selected_courier_logo') ?? '';
  }

  Future<void> _saveDefaults() async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setInt('filter_size_id', _selectedSizeId ?? 0);

    final selectedSizeObj = _sizes.firstWhere(
          (s) => s.id == _selectedSizeId,
      orElse: () => _sizes.isNotEmpty
          ? _sizes.first
          : PackageSize(id: 0, nameAr: '', nameEn: '', code: '', minKg: null, maxKg: null),
    );
    await prefs.setString('filter_size_name', selectedSizeObj.nameAr);
    await prefs.setInt('filter_count', _count);
    await prefs.setInt('filter_delivery_type_id', _selectedDeliveryTypeId ?? 0);

    final selectedDelivery = _delivery.firstWhere(
          (d) => d.id == _selectedDeliveryTypeId,
      orElse: () => _delivery.isNotEmpty
          ? _delivery.first
          : DeliveryTypeM(id: 0, nameAr: '', nameEn: '', code: '', fromKind: '', toKind: ''),
    );
    await prefs.setString('filter_delivery_type_name', selectedDelivery.nameAr);

    await prefs.setInt('filter_courier_id', _selectedCourierId ?? 0);
    await prefs.setBool('filter_all_couriers', _allCouriersSelected);
    await prefs.setBool('filter_all_delivery_types', _allDeliveryTypesSelected);

    await prefs.setStringList(
      'filter_content_ids',
      _selectedContentIds.map((id) => id.toString()).toList(),
    );
    await prefs.setStringList(
      'filter_content_names',
      _contents.where((c) => _selectedContentIds.contains(c.id)).map((c) => c.nameAr).toList(),
    );
    await prefs.setString('filter_other_details', _otherDetailsCtrl.text.trim());
  }

  Future<void> _updateAndSave(VoidCallback fn) async {
    setState(fn);
    await _saveDefaults();
  }

  /// Size or count changed → the weight changed → price the carrier again.
  Future<void> _updateWeightAndSave(VoidCallback fn) async {
    await _updateAndSave(fn);
    _scheduleRequote();
  }

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _fadeAnimation = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _init();
  }

  Future<void> _init() async {
    await _loadSavedDefaults();
    await _loadHomePick();
    if (!mounted) return;
    setState(() {
      _future = _load();
    });
  }

  Future<Lookups> _load() async {
    final lookups = await api.getLookups();

    _sizes = lookups.sizes;
    _contents = lookups.contents;
    _delivery = lookups.deliveryTypes;
    _couriers = lookups.couriers;
    _options = lookups.options;

    if (_selectedSizeId != null && !_sizes.any((s) => s.id == _selectedSizeId)) {
      _selectedSizeId = null;
    }
    _selectedSizeId ??= _sizes.isNotEmpty ? _sizes.first.id : null;

    if (_selectedContentIds.isEmpty && _contents.isNotEmpty) {
      final other = _contents.firstWhere(
            (c) => c.code.toUpperCase() == 'OTHER' || c.nameAr.trim() == 'أخرى',
        orElse: () => _contents.first,
      );
      _selectedContentIds.add(other.id);
    }

    if (_selectedDeliveryTypeId != null &&
        !_delivery.any((d) => d.id == _selectedDeliveryTypeId)) {
      _selectedDeliveryTypeId = null;
    }
    _selectedDeliveryTypeId ??= _delivery.isNotEmpty ? _delivery.first.id : null;
    _selectedCourierId ??= _suggestCourierIdForDelivery(_selectedDeliveryTypeId);

    _fadeCtrl.forward();

// Price the home-screen carrier for the saved size × count.
    if (_hasHomePick) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _requoteNow());
    }
    return lookups;
  }

// ════════════════════════════════════════════════════════════════════
// Live price of the carrier picked on home
// ════════════════════════════════════════════════════════════════════

  void _scheduleRequote() {
    if (!_hasHomePick) return;
    _quoteDebounce?.cancel();
    setState(() => _quoteLoading = true);
    _quoteDebounce = Timer(const Duration(milliseconds: 400), _requoteNow);
  }

  Future<void> _requoteNow() async {
    final pick = _homePick;
    final area = _area;
    if (pick == null || area == null || !mounted) return;

    final seq = ++_quoteSeq;
    final weight = ApiClient.estimatedWeightKg(_selectedSizeId, _count);
    setState(() {
      _quoteLoading = true;
      _quoteError = null;
      _weightKg = weight;
    });

    try {
      final rates = await api.carrierRates(area: area, weightKg: weight);
      if (!mounted || seq != _quoteSeq) return;

      DeliveryOption? opt;
      CourierCompany? courier;
      for (final o in rates.options) {
        final c = rates.couriers.where((x) => x.id == o.courierCompanyId).toList();
        if (c.isNotEmpty && offerCarrierKey(c.first) == pick.carrierKey) {
          opt = o;
          courier = c.first;
          break;
        }
      }

      final quoteIds = Map<int, String>.from(rates.quoteIds);
      setState(() {
        _pickedOption = opt;
        _pickedCourier = courier;
        _pickedQuoteId = opt == null ? null : quoteIds[opt.id];
        _quoteLoading = false;
        _quoteError = opt == null ? 'الشركة المختارة لا تتوفر لهذا الحجم أو الوزن' : null;
        if (courier != null) {
          _pickedName = courier.nameAr.isNotEmpty ? courier.nameAr : courier.nameEn;
          _pickedLogo = courier.logoUrl ?? _pickedLogo;
        }
      });
    } catch (e) {
      if (!mounted || seq != _quoteSeq) return;
      setState(() {
        _pickedOption = null;
        _pickedCourier = null;
        _pickedQuoteId = null;
        _quoteLoading = false;
        _quoteError = 'تعذر تحديث السعر الآن';
      });
    }
  }

  int? _suggestCourierIdForDelivery(int? deliveryTypeId) {
    if (deliveryTypeId == null) {
      return _couriers.isEmpty ? null : _couriers.first.id;
    }
    final allowed = _options
        .where((o) => o.deliveryTypeId == deliveryTypeId)
        .map((o) => o.courierCompanyId)
        .toSet();
    if (allowed.isEmpty) return _couriers.isEmpty ? null : _couriers.first.id;
    for (final c in _couriers) {
      if (allowed.contains(c.id)) return c.id;
    }
    return _couriers.isEmpty ? null : _couriers.first.id;
  }

  @override
  void dispose() {
    _quoteDebounce?.cancel();
    _fadeCtrl.dispose();
    _otherDetailsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _background,
        appBar: _buildAppBar(),
        body: SafeArea(
          child: FutureBuilder<Lookups>(
            future: _future,
            builder: (context, snap) {
              if (_future == null || snap.connectionState == ConnectionState.waiting) {
                return _buildLoadingState();
              }
              if (snap.hasError) return _buildErrorState(snap.error.toString());
              if (!snap.hasData) return _buildErrorState('لا توجد بيانات متاحة.');

              return FadeTransition(
                opacity: _fadeAnimation,
                child: Column(
                  children: [
                    Expanded(
// No edits while the confirmed filter is being priced.
                      child: AbsorbPointer(
                        absorbing: _confirming,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                          children: [
                            _buildHeroHeader(),
                            if (_hasHomePick) ...[
                              const SizedBox(height: 20),
                              _buildPickedOfferCard(),
                            ],
                            const SizedBox(height: 28),
                            _buildSectionTitle('حجم الشحنة'),
                            const SizedBox(height: 14),
                            _buildSizesRow(),
                            const SizedBox(height: 28),
                            _buildSectionTitle('عدد الشحنات'),
                            const SizedBox(height: 14),
                            _buildCountStepper(),
                            const SizedBox(height: 28),
                            _buildSectionTitle('محتوى الشحنة'),
                            const SizedBox(height: 14),
                            _buildContentChips(),
                            if (_showOtherTextField()) ...[
                              const SizedBox(height: 14),
                              _buildOtherTextField(),
                            ],
                            const SizedBox(height: 28),
                            _buildSectionTitle('نوع التوصيل'),
                            const SizedBox(height: 14),
                            _buildDeliveryOptions(),
// The carrier is already chosen on the home screen.
                            if (!_hasHomePick) ...[
                              const SizedBox(height: 28),
                              _buildSectionTitle('شركة التوصيل'),
                              const SizedBox(height: 14),
                              _buildCouriersList(),
                            ],
                            const SizedBox(height: 24),
                          ],
                        ),
                      ),
                    ),
                    _buildBottomBar(),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: _background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: true,
      leading: Padding(
        padding: const EdgeInsetsDirectional.only(start: 8),
        child: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_rounded),
          color: _textPrimary,
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: _border),
            ),
          ),
        ),
      ),
      title: Text(
        'تفاصيل الشحنة',
        style: TextStyle(color: _textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
      ),
      actions: [
        TextButton.icon(
          onPressed: _confirming ? null : _resetFilters,
          icon: Icon(Icons.restart_alt_rounded, size: 18, color: _teal),
          label: Text(
            'إعادة تعيين',
            style: TextStyle(color: _primary, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: _primary, strokeWidth: 3),
          const SizedBox(height: 16),
          Text('جاري التحميل...', style: TextStyle(color: _textSecondary, fontSize: 14)),
        ],
      ),
    );
  }

  String get _selectedSizeName {
    final s = _sizes.where((x) => x.id == _selectedSizeId).toList();
    return s.isEmpty ? '—' : s.first.nameAr;
  }

  Widget _buildHeroHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF02C484), Color(0xFF02754F)],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(color: _primary.withOpacity(0.16), blurRadius: 22, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            top: -20,
            start: -12,
            child: Icon(Icons.local_shipping_outlined, size: 105, color: Colors.white.withOpacity(0.08)),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white.withOpacity(0.16)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tune_rounded, size: 16, color: Color(0xFFB9F5DD)),
                    SizedBox(width: 7),
                    Text('تخصيص طلبك',
                        style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'لنجهّز شحنتك',
                style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w800, height: 1.4),
              ),
              const SizedBox(height: 7),
              Text(
                _hasHomePick
                    ? 'اختر الحجم والمحتوى — يُحدَّث سعر الشركة تلقائيًا.'
                    : 'اختر الحجم والمحتوى وطريقة التوصيل المناسبة لك.',
                style: TextStyle(color: Colors.white.withOpacity(0.78), fontSize: 13, height: 1.8),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  _buildHeaderStat(Icons.inventory_2_outlined, '$_count', 'عدد الشحنات'),
                  const SizedBox(width: 12),
                  _buildHeaderStat(Icons.scale_outlined, '${_kg(_weightKg)} كغ', _selectedSizeName),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _kg(double w) => w % 1 == 0 ? w.toStringAsFixed(0) : w.toStringAsFixed(1);

  Widget _buildHeaderStat(IconData icon, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.09),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: Colors.white.withOpacity(0.12)),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFFB9F5DD), size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 10)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The home-screen carrier with its price for the current size × count.
  Widget _buildPickedOfferCard() {
    final opt = _pickedOption;
    final price = opt?.priceOmr;
    final oldPrice = _homePick?.price ?? 0;
    final changed = price != null && (price - oldPrice).abs() >= 0.0005;
    final initial = _pickedName.trim().isNotEmpty ? _pickedName.trim().characters.first : '؟';

    Widget trailing;
    if (_quoteLoading) {
      trailing = SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.4, color: _primary),
      );
    } else if (price != null) {
      trailing = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(price.toStringAsFixed(3),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: _textPrimary, height: 1)),
              const SizedBox(width: 4),
              Text('ر.ع', style: TextStyle(fontSize: 11, color: _textSecondary)),
            ],
          ),
          if (changed) ...[
            const SizedBox(height: 4),
            Text(
              'كان ${oldPrice.toStringAsFixed(3)}',
              style: TextStyle(
                fontSize: 11,
                color: _textSecondary,
                decoration: TextDecoration.lineThrough,
              ),
            ),
          ],
        ],
      );
    } else {
      trailing = Icon(Icons.error_outline_rounded, color: Colors.orange[700]);
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _quoteError != null ? Colors.orange.shade300 : _teal, width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: _selectedBg, borderRadius: BorderRadius.circular(12)),
                clipBehavior: Clip.antiAlias,
                child: _pickedLogo.trim().isNotEmpty
                    ? Image.network(
                  _pickedLogo,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Center(
                    child: Text(initial, style: TextStyle(fontWeight: FontWeight.w800, color: _primary)),
                  ),
                )
                    : Center(
                  child: Text(initial, style: TextStyle(fontWeight: FontWeight.w800, color: _primary)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('شركة التوصيل المختارة', style: TextStyle(fontSize: 11, color: _textSecondary)),
                    const SizedBox(height: 2),
                    Text(
                      _pickedName.isEmpty ? 'شركة التوصيل' : _pickedName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: _textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'لطرد ${_kg(_weightKg)} كغ · ${_area?.label ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: _textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              trailing,
            ],
          ),
          if (_quoteError != null && !_quoteLoading) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(_quoteError!,
                      style: TextStyle(fontSize: 12, color: Colors.orange[800], height: 1.5)),
                ),
                TextButton(onPressed: _requoteNow, child: const Text('حاول مجددًا')),
              ],
            ),
          ] else if (changed && !_quoteLoading) ...[
            const SizedBox(height: 10),
            Text(
              'تغيّر السعر حسب حجم وعدد الشحنات.',
              style: TextStyle(fontSize: 12, color: _textSecondary),
            ),
          ],
          const SizedBox(height: 4),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _openOffers,
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: const Text('مقارنة الشركات الأخرى'),
              style: TextButton.styleFrom(foregroundColor: _primary, padding: EdgeInsets.zero),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 56, color: Colors.red[400]),
            const SizedBox(height: 16),
            const Text('تعذر تحميل البيانات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(error, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red, fontSize: 13)),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => setState(() => _future = _load()),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                elevation: 0,
              ),
              child: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    IconData icon;
    switch (title) {
      case 'حجم الشحنة':
        icon = Icons.inventory_2_outlined;
        break;
      case 'عدد الشحنات':
        icon = Icons.layers_outlined;
        break;
      case 'محتوى الشحنة':
        icon = Icons.category_outlined;
        break;
      case 'نوع التوصيل':
        icon = Icons.route_outlined;
        break;
      case 'شركة التوصيل':
        icon = Icons.local_shipping_outlined;
        break;
      default:
        icon = Icons.tune_rounded;
    }

    return Row(
      children: [
        Container(
          width: 39,
          height: 39,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: _border),
          ),
          child: Icon(icon, color: _primary, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: _textPrimary)),
        ),
        Container(
          width: 22,
          height: 3,
          decoration: BoxDecoration(color: _teal, borderRadius: BorderRadius.circular(5)),
        ),
      ],
    );
  }

// ========== PACKAGE SIZE ==========

  Widget _buildSizesRow() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _sizes.asMap().entries.map((entry) {
          return Padding(
            padding: EdgeInsetsDirectional.only(end: entry.key < _sizes.length - 1 ? 12 : 0),
            child: _buildSizeCard(entry.value),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSizeCard(PackageSize size) {
    final selected = _selectedSizeId == size.id;
    final hint = _formatSizeHint(size.minKg, size.maxKg);
    final asset = _iconForSizeCode(size.code);

    double dim = 20;
    switch (size.code.toUpperCase()) {
      case 'S':
        dim = 16;
        break;
      case 'M':
        dim = 22;
        break;
      case 'L':
        dim = 28;
        break;
      case 'XL':
        dim = 34;
        break;
    }

    return GestureDetector(
      onTap: () {
        if (_selectedSizeId == size.id) return;
        _updateWeightAndSave(() => _selectedSizeId = size.id);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 100,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: selected ? _selectedBg : _cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? _primary : _border, width: selected ? 2 : 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (asset != null)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: selected ? Colors.white : _background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Image.asset(asset, width: dim, height: dim),
              ),
            const SizedBox(height: 10),
            Text(
              size.nameAr,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? _primary : _textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(hint, textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: _textSecondary)),
          ],
        ),
      ),
    );
  }

  String _formatSizeHint(double? min, double? max) {
    String format(double v) => v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 1);
    if (min != null && max != null) return '${format(min)}-${format(max)} كجم';
    if (min != null) return '${format(min)}+ كجم';
    if (max != null) return 'حتى ${format(max)} كجم';
    return '';
  }

  String? _iconForSizeCode(String code) {
    switch (code.toUpperCase()) {
      case 'S':
        return 'assets/images/s.png';
      case 'M':
        return 'assets/images/mid.png';
      case 'L':
        return 'assets/images/l.png';
      case 'XL':
        return 'assets/images/xl.png';
      default:
        return null;
    }
  }

// ========== COUNT STEPPER ==========

  Widget _buildCountStepper() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          _buildStepperButton(
            icon: Icons.remove,
            onTap: () {
              if (_count > 1) _updateWeightAndSave(() => _count--);
            },
            enabled: _count > 1,
          ),
          Expanded(
            child: Center(
              child: Text('$_count',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: _textPrimary)),
            ),
          ),
          _buildStepperButton(
            icon: Icons.add,
            onTap: () => _updateWeightAndSave(() => _count++),
            enabled: true,
          ),
        ],
      ),
    );
  }

  Widget _buildStepperButton({required IconData icon, required VoidCallback onTap, required bool enabled}) {
    return Material(
      color: enabled ? _teal : _border,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(10),
          child: Icon(icon, size: 18, color: Colors.white),
        ),
      ),
    );
  }

// ========== CONTENT CHIPS ==========

  Widget _buildContentChips() {
    return Wrap(spacing: 10, runSpacing: 10, children: _contents.map(_buildContentChip).toList());
  }

  Widget _buildContentChip(ContentTypeM content) {
    final selected = _selectedContentIds.contains(content.id);
    final icon = _iconForContent(content.code);

    return GestureDetector(
      onTap: () => _updateAndSave(() {
        if (selected) {
          _selectedContentIds.remove(content.id);
        } else {
          _selectedContentIds.add(content.id);
        }
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? _selectedBg : _cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? _primary : _border, width: selected ? 2 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: selected ? _primary : _textSecondary),
            const SizedBox(width: 8),
            Text(
              content.nameAr,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected ? _primary : _textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _showOtherTextField() {
    for (final c in _contents) {
      if (_selectedContentIds.contains(c.id) &&
          (c.code.toUpperCase() == 'OTHER' || c.nameAr.trim() == 'أخرى')) {
        return true;
      }
    }
    return false;
  }

  Widget _buildOtherTextField() {
    return TextField(
      controller: _otherDetailsCtrl,
      decoration: InputDecoration(
        labelText: 'تفاصيل الشحنة',
        hintText: 'اكتب نوع الشحنة هنا...',
        filled: true,
        fillColor: _cardBg,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _border)),
        enabledBorder:
        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: _border)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: _primary, width: 2),
        ),
        contentPadding: const EdgeInsets.all(16),
      ),
      maxLines: 2,
      onChanged: (_) => _saveDefaults(),
    );
  }

  IconData _iconForContent(String code) {
    switch (code.toUpperCase()) {
      case 'DOC':
        return Icons.description_outlined;
      case 'ELEC':
        return Icons.devices_other_outlined;
      case 'FOOD':
        return Icons.fastfood_outlined;
      case 'CLOTHES':
        return Icons.checkroom_outlined;
      case 'CHEM':
        return Icons.science_outlined;
      case 'OTHER':
      default:
        return Icons.inventory_outlined;
    }
  }

// ========== DELIVERY OPTIONS ==========

  Widget _buildDeliveryOptions() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _delivery.asMap().entries.map((entry) {
          return Padding(
            padding: EdgeInsetsDirectional.only(end: entry.key < _delivery.length - 1 ? 12 : 0),
            child: _buildDeliveryCard(entry.value),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDeliveryCard(DeliveryTypeM deliveryType) {
    final selected = _selectedDeliveryTypeId == deliveryType.id && !_allDeliveryTypesSelected;

    return GestureDetector(
      onTap: () => _updateAndSave(() {
        _selectedDeliveryTypeId = deliveryType.id;
        _allDeliveryTypesSelected = false;
        _selectedCourierId = _suggestCourierIdForDelivery(deliveryType.id);
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 140,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? _primary : _border, width: selected ? 2 : 1),
          boxShadow: [
            BoxShadow(color: Colors.black.withOpacity(0.025), blurRadius: 12, offset: const Offset(0, 4)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(_iconForPlace(deliveryType.fromKind), size: 20, color: selected ? _primary : _textSecondary),
                const SizedBox(width: 6),
                const Icon(Icons.arrow_forward, size: 16, color: Colors.grey),
                const SizedBox(width: 6),
                Icon(_iconForPlace(deliveryType.toKind), size: 20, color: selected ? _primary : _textSecondary),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              deliveryType.nameAr,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: selected ? _primary : _textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconForPlace(String kind) {
    switch (kind) {
      case 'home':
        return Icons.home_filled;
      case 'office':
        return Icons.apartment;
      default:
        return Icons.location_on;
    }
  }

// ========== COURIERS LIST (only when nothing was picked on home) ==========

  Widget _buildCouriersList() {
    final allowed = _allowedCouriersForDelivery(_selectedDeliveryTypeId);
    final list = allowed.isEmpty ? _couriers : _couriers.where((c) => allowed.contains(c.id)).toList();
    final showAllOption = list.length >= 2;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (showAllOption) ...[
            _buildAllCouriersCard(),
            const SizedBox(width: 12),
          ],
          ...list.asMap().entries.map((entry) {
            return Padding(
              padding: EdgeInsetsDirectional.only(end: entry.key < list.length - 1 ? 12 : 0),
              child: _buildCourierCard(entry.value),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildAllCouriersCard() {
    final selected = _allCouriersSelected;
    return GestureDetector(
      onTap: () => _updateAndSave(() {
        _allCouriersSelected = true;
        _selectedCourierId = null;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 120,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? _selectedBg : _cardBg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? _teal : _border, width: selected ? 1.8 : 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: selected ? _primary.withOpacity(0.1) : _background,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.business_center, size: 26, color: selected ? _primary : _textSecondary),
            ),
            const SizedBox(height: 10),
            Text(
              'جميع الشركات',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: selected ? _primary : _textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Set<int> _allowedCouriersForDelivery(int? deliveryTypeId) {
    if (deliveryTypeId == null) return {};
    return _options
        .where((o) => o.deliveryTypeId == deliveryTypeId)
        .map((o) => o.courierCompanyId)
        .whereType<int>()
        .toSet();
  }

  Widget _buildCourierCard(CourierCompany courier) {
    final selected = _selectedCourierId == courier.id && !_allCouriersSelected;

    Widget initials() => Center(
      child: Text(
        _initials(courier.nameAr),
        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: _primary),
      ),
    );

    return GestureDetector(
      onTap: () => _updateAndSave(() {
        _selectedCourierId = courier.id;
        _allCouriersSelected = false;
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 120,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? _selectedBg : _cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _primary : _border, width: selected ? 2 : 1),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(color: _background, shape: BoxShape.circle),
              child: (courier.logoUrl ?? '').isNotEmpty
                  ? ClipOval(
                child: Image.network(
                  courier.logoUrl!,
                  width: 50,
                  height: 50,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => initials(),
                ),
              )
                  : initials(),
            ),
            const SizedBox(height: 10),
            Text(
              courier.nameAr,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: selected ? _primary : _textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _initials(String value) {
    final parts = value.trim().split(RegExp(r'\s+'));
    final first = parts.isNotEmpty && parts.first.isNotEmpty ? parts.first.substring(0, 1) : '';
    final last = parts.length > 1 && parts.last.isNotEmpty ? parts.last.substring(0, 1) : '';
    return (first + last).toUpperCase();
  }

// ========== BOTTOM BAR / NAVIGATION ==========

  /// Straight to sender/receiver details when the home-screen carrier has a
  /// price for this parcel; otherwise to the offers screen.
  bool get _canSkipOffers =>
      _hasHomePick && !_quoteLoading && _pickedOption != null && _pickedCourier != null;

  String get _ctaLabel {
    if (_confirming) return 'جارٍ حساب السعر…';
    if (_hasHomePick && _quoteLoading) return 'جارٍ تحديث السعر…';
    if (_canSkipOffers) {
      return 'متابعة مع $_pickedName · ${(_pickedOption!.priceOmr ?? 0).toStringAsFixed(3)} ر.ع';
    }
    if (_hasHomePick) return 'اختيار شركة أخرى';
    return 'متابعة إلى عروض التوصيل';
  }

  Map<String, dynamic> _navigationArguments() {
    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    final args = routeArgs is Map ? Map<String, dynamic>.from(routeArgs) : <String, dynamic>{};

    final selectedCourier =
    _couriers.cast<CourierCompany?>().firstWhere((c) => c?.id == _selectedCourierId, orElse: () => null);
    final selectedDelivery =
    _delivery.cast<DeliveryTypeM?>().firstWhere((d) => d?.id == _selectedDeliveryTypeId, orElse: () => null);
    final selectedSize =
    _sizes.cast<PackageSize?>().firstWhere((s) => s?.id == _selectedSizeId, orElse: () => null);

    return <String, dynamic>{
      'pickup': _normalizeLocation(args['pickup']),
      'destination': _normalizeLocation(args['destination']),
      'package_size_id': _selectedSizeId,
      'package_size_name': selectedSize?.nameAr,
      'shipment_count': _count,
      'content_type_ids': _selectedContentIds.toList(),
      'other_details': _otherDetailsCtrl.text.trim(),
      'delivery_type_id': _selectedDeliveryTypeId,
      'delivery_type_name': selectedDelivery?.nameAr,
      'all_couriers': _allCouriersSelected,
      'courier_company_id': _allCouriersSelected ? null : _selectedCourierId,
      'courier_company_name': _allCouriersSelected ? 'جميع الشركات' : selectedCourier?.nameAr,
    };
  }

  /// Compare all carriers on the offers screen (no auto-skip there).
  Future<void> _openOffers() async {
    await _saveDefaults();
    await clearHomePick();
    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const DeliveryOffersPage(),
        settings: RouteSettings(arguments: _navigationArguments()),
      ),
    );
  }

  /// Confirm: save the filter → require login → get the rate → next screen.
  Future<void> _continue() async {
    if (_confirming) return;
    setState(() => _confirming = true);
    try {
      await _saveDefaults();
      if (!mounted) return;
      if (!await ensureLoggedIn(context)) return;
      if (!mounted) return;

      if (_hasHomePick) {
        await _confirmHomePick();
      } else {
        await _confirmWithoutPick();
      }
    } catch (e) {
      debugPrint('Confirm filter failed: $e');
      _showMessage('تعذر المتابعة الآن، حاول مجددًا');
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }

  /// The saved delivery area, only if it belongs to the current destination.
  Future<DeliveryArea?> _currentArea() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble('destination_lat');
    final lng = prefs.getDouble('destination_lng');
    if (lat == null || lng == null) return null;
    final key = '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';
    if ((prefs.getString('dest_area_for') ?? '') != key) return null;
    return DeliveryArea.load();
  }

  /// No carrier from home: get the rates, then show them on the offers screen.
  Future<void> _confirmWithoutPick() async {
    final args = _navigationArguments();
    final area = await _currentArea();

// Without a delivery area there is nothing to price yet, so the offers
// screen opens as before.
    if (area != null) {
      final weight = ApiClient.estimatedWeightKg(_selectedSizeId, _count);
      try {
        final rates = await api.carrierRates(area: area, weightKg: weight);
        if (rates.options.isEmpty) {
          _showMessage('لا توجد عروض توصيل لهذا الحجم أو الوزن');
          return;
        }
        args['rates'] = rates;
      } catch (e) {
        debugPrint('carrierRates failed: $e');
        _showMessage('تعذر جلب الأسعار الآن، حاول مجددًا');
        return;
      }
    }

    if (!mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const DeliveryOffersPage(),
        settings: RouteSettings(arguments: args),
      ),
    );
  }

  /// Carrier picked on home: get a fresh rate and quote, then go to details.
  Future<void> _confirmHomePick() async {
    if (_canSkipOffers) {
      final shownPrice = _pickedOption!.priceOmr ?? 0;
      await _requoteNow();
      if (!mounted) return;
      if (!_canSkipOffers) {
        _showMessage(_quoteError ?? 'تعذر تحديث السعر الآن');
        return;
      }
      if (((_pickedOption!.priceOmr ?? 0) - shownPrice).abs() >= 0.0005) {
// Never continue with a price the person has not seen.
        _showMessage('تم تحديث السعر. راجعه ثم اضغط متابعة');
        return;
      }
      final opt = _pickedOption!;
      final courier = _pickedCourier!;
// Same keys the offers screen writes, with a fresh quote for this weight.
      await saveSelectedOffer(opt, courier, quoteId: _pickedQuoteId);
      await rememberHomePick(HomeOfferPick(
        carrierKey: _homePick!.carrierKey,
        price: opt.priceOmr ?? 0,
        destKey: _homePick!.destKey,
      ));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('shipment_weight_kg', _weightKg);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const DeliveryDetailsPage()),
      );
      return;
    }

// The picked carrier can't take this parcel → compare the others.
    await _openOffers();
  }

  Widget _buildBottomBar() {
    final busy = _confirming || (_hasHomePick && _quoteLoading);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _border)),
        boxShadow: [
          BoxShadow(color: _navy.withOpacity(0.045), blurRadius: 18, offset: const Offset(0, -5)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: ElevatedButton(
            onPressed: busy ? null : _continue,
            style: ElevatedButton.styleFrom(
              backgroundColor: _primary,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _primary.withOpacity(0.5),
              disabledForegroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    _ctaLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 12),
                // const Icon(Icons.arrow_back_rounded, size: 21),
              ],
            ),
          ),
        ),
      ),
    );
  }

// ========== RESET FILTERS ==========

  void _resetFilters() {
    setState(() {
      _selectedSizeId = _sizes.isNotEmpty ? _sizes.first.id : null;
      _count = 1;

      _selectedContentIds.clear();
      if (_contents.isNotEmpty) {
        final other = _contents.firstWhere(
              (c) => c.code.toUpperCase() == 'OTHER' || c.nameAr.trim() == 'أخرى',
          orElse: () => _contents.first,
        );
        _selectedContentIds.add(other.id);
      }

      _selectedDeliveryTypeId = _delivery.isNotEmpty ? _delivery.first.id : null;
      _allDeliveryTypesSelected = false;
      _selectedCourierId = _suggestCourierIdForDelivery(_selectedDeliveryTypeId);
      _allCouriersSelected = false;
      _otherDetailsCtrl.clear();
    });

    _saveDefaults();
    _scheduleRequote();
  }
}