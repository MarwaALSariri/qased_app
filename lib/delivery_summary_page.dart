import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'shipment_tracking_page.dart';

class DeliverySummaryPage extends StatefulWidget {
  final Map filterData;
  final String senderName;
  final String senderPhone;
  final String receiverName;
  final String receiverPhone;
  final double price;
  final String notes;

  const DeliverySummaryPage({
    super.key,
    required this.filterData,
    required this.senderName,
    required this.senderPhone,
    required this.receiverName,
    required this.receiverPhone,
    required this.price,
    required this.notes,
  });

  @override
  State<DeliverySummaryPage> createState() => _DeliverySummaryPageState();
}

class _DeliverySummaryPageState extends State<DeliverySummaryPage> {
// Qased application palette
  static const Color _primary = Color(0xFF02C484);
  static const Color _navy = Color(0xFF02754F);
  static const Color _accent = Color(0xFF02C484);

  static const Color _background = Color(0xFFF4FAF7);
  static const Color _border = Color(0xFFE2EFE8);
  static const Color _muted = Color(0xFF82968C);

  static const Color _success = Color(0xFF02754F);
  static const Color _successBg = Color(0xFFE5F6EF);
  static const Color _warningBg = Color(0xFFFFF8E9);
  LatLng? _pickup;
  LatLng? _destination;

  String _pickupLabel = '';
  String _destinationLabel = '';

  String _optionLabel = '';
  String _optionCode = '';
  String? _optionBadge;
  String? _optionLogo;

  int? _deliveryTypeId;
  int? _courierCompanyId;
  int? _etaMinHours ;
  int? _etaMaxHours;
  int? _selectedOptionId;
  String? _carrierId;

  double _price = 0;
  bool _loading = true;
  bool _submitting = false;

  /// What the confirm button says while working.
  String _stage = 'جاري إرسال الطلب...';
  String? _loadError;

  String _paymentType = 'cash';

  /// Optional comment for the courier — typed here, on the final screen.
  late final TextEditingController _notes = TextEditingController(text: widget.notes);

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  /// State / wilaya / area picked on the offers screen (carriers need it).
  DeliveryArea? _area;
  DeliveryArea? _pickupArea;

  late Map<String, dynamic> _filterData;

  @override
  void initState() {
    super.initState();
    _filterData = Map<String, dynamic>.from(widget.filterData);
    _loadData();
  }

  // ---------------------------------------------------------------------------
  // DATA
  // ---------------------------------------------------------------------------

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      double? readDouble(String key) {
        final value = prefs.get(key);
        if (value is double) return value;
        if (value is int) return value.toDouble();
        if (value is String) return double.tryParse(value);
        return null;
      }

      int? readInt(String key) {
        final value = prefs.get(key);
        if (value is int) return value;
        if (value is double) return value.toInt();
        if (value is String) return int.tryParse(value);
        return null;
      }

      String? readString(List<String> keys) {
        for (final key in keys) {
          final value = prefs.getString(key);
          if (value != null && value.trim().isNotEmpty) {
            return value.trim();
          }
        }
        return null;
      }

      final pickupLat = readDouble('pickup_lat');
      final pickupLng = readDouble('pickup_lng');
      final destinationLat = readDouble('destination_lat');
      final destinationLng = readDouble('destination_lng');

      final sizeName = readString([
        'filter_size_name',
        'size_name',
        'selected_size_name',
      ]) ??
          _filterData['size_name']?.toString();

      final deliveryTypeName = readString([
        'filter_delivery_type_name',
        'delivery_type_name',
        'selected_delivery_type_name',
      ]) ??
          _filterData['delivery_type_name']?.toString();

      final courierName = readString([
        'selected_courier_name',
        'filter_courier_name',
        'courier_name',
      ]) ??
          _filterData['courier_name']?.toString();

      final contentNames = prefs.getStringList('filter_content_names') ??
          prefs.getStringList('content_names') ??
          _asStringList(_filterData['content_names']);

      final count = readInt('filter_count') ??
          readInt('count') ??
          int.tryParse('${_filterData['count'] ?? 1}') ??
          1;

      final carrierId = readString(['selected_carrier_id']) ??
          _filterData['carrier_id']?.toString();

      final area = await DeliveryArea.load();
      // Only if it was picked for this same pickup point (not an old one).
      var pickupArea = await DeliveryArea.load(prefix: 'pickup');
      if (pickupArea != null &&
          (pickupLat == null ||
              pickupLng == null ||
              prefs.getString('pickup_area_for') !=
                  DeliveryArea.positionKey(pickupLat, pickupLng))) {
        pickupArea = null;
      }

      if (!mounted) return;

      setState(() {
        _pickup = pickupLat != null && pickupLng != null
            ? LatLng(pickupLat, pickupLng)
            : null;

        _destination =
        destinationLat != null && destinationLng != null
            ? LatLng(destinationLat, destinationLng)
            : null;

        _pickupLabel = readString(['pickup_label']) ??
            _filterData['pickup_label']?.toString() ??
            'موقع الاستلام';

        _destinationLabel = readString(['destination_label']) ??
            _filterData['destination_label']?.toString() ??
            'موقع التسليم';

        _optionLabel =
            readString(['delivery_option_label']) ?? 'خدمة التوصيل';

        _optionCode = readString(['delivery_option_code']) ?? '';

        _optionBadge = readString([
          'delivery_option_badge_ar',
          'delivery_option_badge',
        ]);

        _optionLogo = readString([
          'selected_courier_logo',
          'delivery_option_logo',
        ]);

        _deliveryTypeId = readInt('selected_delivery_type_id') ??
            _toInt(_filterData['delivery_type_id']);

        _courierCompanyId = readInt('selected_courier_company_id') ??
            _toInt(_filterData['courier_company_id']);

        _selectedOptionId = readInt('selected_option_id');
        _etaMinHours = readInt('delivery_option_eta_min');
        _etaMaxHours = readInt('delivery_option_eta_max');
        _carrierId = carrierId;
        _area = area;
        _pickupArea = pickupArea;

        _price = readDouble('delivery_option_price') ?? widget.price;

        _filterData = {
          ..._filterData,
          'pickup_lat': pickupLat,
          'pickup_lng': pickupLng,
          'destination_lat': destinationLat,
          'destination_lng': destinationLng,
          'pickup_label': _pickupLabel,
          'destination_label': _destinationLabel,
          'size_name': sizeName ?? '-',
          'count': count,
          'delivery_type_name': deliveryTypeName ?? '-',
          'courier_name': courierName ?? '-',
          'content_names': contentNames,
          'courier_company_id': _courierCompanyId,
          'delivery_type_id': _deliveryTypeId,
          'carrier_id': _carrierId,
        };

        _loading = false;

        if (_pickup == null || _destination == null) {
          _loadError =
          'تعذر العثور على إحداثيات الاستلام أو التسليم. '
              'ارجع إلى صفحة المواقع وحدد الموقعين مرة أخرى.';
        }
      });
    } catch (e, stackTrace) {
      debugPrint('Summary load error: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _loading = false;
        _loadError = 'تعذر تحميل تفاصيل الشحنة. حاول مرة أخرى.';
      });
    }
  }

  static int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is double) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }

  static List<String> _asStringList(dynamic value) {
    if (value is List) {
      return value.map((item) => item.toString()).toList();
    }
    return <String>[];
  }

  String _display(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == 'null' ? '-' : text;
  }

  // ---------------------------------------------------------------------------
  // REUSABLE DESIGN COMPONENTS
  // ---------------------------------------------------------------------------

  Widget _iconTile(
      IconData icon, {
        Color color = _primary,
        double size = 22,
        double tileSize = 44,
        double radius = 13,
      }) {
    return Container(
      width: tileSize,
      height: tileSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: color.withOpacity(0.08),
        ),
      ),
      child: Icon(
        icon,
        size: size,
        color: color,
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: _border,
        width: 1,
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0802754F),
          blurRadius: 16,
          offset: Offset(0, 5),
        ),
      ],
    );
  }
  Widget _sectionTitle(
      String title,
      String subtitle,
      IconData icon,
      ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _iconTile(
          icon,
          color: _primary,
          tileSize: 46,
          size: 23,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  color: _navy,
                  fontWeight: FontWeight.w800,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: _muted,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _detailDivider() {
    return const Divider(
      height: 1,
      thickness: 1,
      color: _border,
    );
  }

  // ---------------------------------------------------------------------------
  // MAIN LAYOUT
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _navy,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: true,
          title: const Column(
            children: [
              Text(
                'مراجعة الطلب',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: _navy,
                ),
              ),
              SizedBox(height: 3),
              Text(
                'قاصد | Qased',
                style: TextStyle(
                  fontSize: 10,
                  color: _muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(
              height: 1,
              color: _border,
            ),
          ),
        ),
        body: _loading
            ? const Center(
          child: CircularProgressIndicator(
            color: _primary,
          ),
        )
            : _loadError != null
            ? _buildLoadError()
            : Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  16,
                  18,
                  16,
                  24,
                ),
                children: [
                  _buildProgress(),
                  const SizedBox(height: 24),

                  // Payment first, then the comment; the details to review come after.
                  _sectionTitle(
                    'طريقة الدفع',
                    'اختر طريقة الدفع المناسبة',
                    Icons.account_balance_wallet_outlined,
                  ),
                  const SizedBox(height: 12),
                  _buildPaymentOptions(),
                  const SizedBox(height: 26),

                  _sectionTitle(
                    'ملاحظات (اختياري)',
                    'تعليمات خاصة لشركة التوصيل',
                    Icons.sticky_note_2_outlined,
                  ),
                  const SizedBox(height: 12),
                  _buildNotes(),
                  const SizedBox(height: 26),

                  _sectionTitle(
                    'المرسل والمستلم',
                    'اضغط «تعديل» للرجوع وتغيير البيانات',
                    Icons.people_outline_rounded,
                  ),
                  const SizedBox(height: 12),
                  _buildPeopleCard(),
                  const SizedBox(height: 26),

                  _sectionTitle(
                    'خدمة التوصيل',
                    'الخدمة المختارة وتكلفة الشحن',
                    Icons.local_shipping_outlined,
                  ),
                  const SizedBox(height: 12),
                  _buildDeliveryCard(),
                  const SizedBox(height: 26),

                  _sectionTitle(
                    'تفاصيل الشحنة',
                    'تأكد من معلومات الطرد قبل التأكيد',
                    Icons.inventory_2_outlined,
                  ),
                  const SizedBox(height: 12),
                  _buildShipmentDetails(),
                  const SizedBox(height: 26),

                  _buildMapCard(),
                  const SizedBox(height: 16),
                  _buildNotice(),
                ],
              ),
            ),
            _buildBottomBar(),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ERROR STATE
  // ---------------------------------------------------------------------------

  Widget _buildLoadError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _iconTile(
              Icons.location_off_outlined,
              color: _primary,
              tileSize: 66,
              size: 32,
            ),
            const SizedBox(height: 16),
            Text(
              _loadError ?? 'تعذر تحميل البيانات',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _navy,
                fontSize: 14,
                height: 1.7,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('إعادة المحاولة'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 13,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PROGRESS INDICATOR
  // ---------------------------------------------------------------------------

  Widget _buildProgress() {
    return Row(
      children: [
        _progressStep('المواقع', true, complete: true),
        Expanded(
          child: Container(
            height: 2,
            color: _primary,
            margin: const EdgeInsets.only(bottom: 21),
          ),
        ),
        _progressStep('المراجعة', true),
        Expanded(
          child: Container(
            height: 2,
            color: _border,
            margin: const EdgeInsets.only(bottom: 21),
          ),
        ),
        _progressStep('التأكيد', false),
      ],
    );
  }

  Widget _progressStep(
      String label,
      bool active, {
        bool complete = false,
      }) {
    return SizedBox(
      width: 65,
      child: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 34,
            width: 34,
            decoration: BoxDecoration(
              color: active ? _primary : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: active ? _primary : _border,
              ),
              boxShadow: active
                  ? const [
                BoxShadow(
                  color: Color(0x2602C484),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ]
                  : null,
            ),
            child: Icon(
              complete
                  ? Icons.check_rounded
                  : active
                  ? Icons.edit_outlined
                  : Icons.circle_outlined,
              color: active ? Colors.white : _muted,
              size: 17,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: active ? _navy : _muted,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // MAP AND LOCATIONS
  // ---------------------------------------------------------------------------


  Widget _buildMapCard() {
    final pickup = _pickup!;
    final destination = _destination!;

    return Container(
      decoration: _cardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Stack(
            children: [
              SizedBox(
                height: 205,
                child: GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: LatLng(
                      (pickup.latitude + destination.latitude) / 2,
                      (pickup.longitude + destination.longitude) / 2,
                    ),
                    zoom: 8,
                  ),
                  onMapCreated: (GoogleMapController controller) {
                    WidgetsBinding.instance.addPostFrameCallback((_) async {
                      if (!mounted) return;

                      try {
                        final south = pickup.latitude < destination.latitude
                            ? pickup.latitude
                            : destination.latitude;
                        final north = pickup.latitude > destination.latitude
                            ? pickup.latitude
                            : destination.latitude;
                        final west = pickup.longitude < destination.longitude
                            ? pickup.longitude
                            : destination.longitude;
                        final east = pickup.longitude > destination.longitude
                            ? pickup.longitude
                            : destination.longitude;

                        if (south == north && west == east) {
                          await controller.animateCamera(
                            CameraUpdate.newLatLngZoom(pickup, 14),
                          );
                        } else {
                          await controller.animateCamera(
                            CameraUpdate.newLatLngBounds(
                              LatLngBounds(
                                southwest: LatLng(south, west),
                                northeast: LatLng(north, east),
                              ),
                              42,
                            ),
                          );
                        }
                      } catch (e) {
                        debugPrint('Map camera update failed: $e');
                      }
                    });
                  },
                  markers: {
                    Marker(
                      markerId: const MarkerId('pickup'),
                      position: pickup,
                      infoWindow: const InfoWindow(
                        title: 'نقطة الاستلام',
                      ),
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                        BitmapDescriptor.hueGreen,
                      ),
                    ),
                    Marker(
                      markerId: const MarkerId('destination'),
                      position: destination,
                      infoWindow: const InfoWindow(
                        title: 'نقطة التسليم',
                      ),
                      icon: BitmapDescriptor.defaultMarkerWithHue(
                        BitmapDescriptor.hueAzure,
                      ),
                    ),
                  },
                  polylines: {
                    Polyline(
                      polylineId: const PolylineId('route'),
                      points: <LatLng>[pickup, destination],
                      color: _primary,
                      width: 4,
                      geodesic: true,
                    ),
                  },
                  zoomControlsEnabled: false,
                  mapToolbarEnabled: false,
                  myLocationButtonEnabled: false,
                  compassEnabled: false,
                  mapType: MapType.normal,
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.96),
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x10021639),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.route_outlined,
                        color: _primary,
                        size: 17,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'مسار الشحنة',
                        style: TextStyle(
                          color: _navy,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _locationRow(
                  icon: Icons.trip_origin_rounded,
                  color: _success,
                  label: 'الاستلام من',
                  address: _pickupLabel,
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 13),
                  child: Divider(
                    color: _border,
                    height: 1,
                  ),
                ),
                _locationRow(
                  icon: Icons.location_on_outlined,
                  color: _primary,
                  label: 'التسليم إلى',
                  address: _area == null
                      ? _destinationLabel
                      : '${_area!.label}\n$_destinationLabel',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _locationRow({
    required IconData icon,
    required Color color,
    required String label,
    required String address,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _iconTile(
          icon,
          color: color,
          tileSize: 40,
          size: 21,
          radius: 12,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: _muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                address.isEmpty ? 'غير محدد' : address,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  color: _navy,
                  fontWeight: FontWeight.w700,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // DELIVERY SERVICE
  // ---------------------------------------------------------------------------

  /// Delivery time in hours. A missing or 0 value shows the default 12 - 48.
  String _etaText() {
    int? known(int? hours) => hours != null && hours > 0 ? hours : null;
    final knownMin = known(_etaMinHours);
    final knownMax = known(_etaMaxHours);
    final min = knownMin ?? 12;
    final max = knownMax ?? 48;
    // Only one value came and it is outside the default range.
    if (min >= max) return '${knownMax ?? min} ساعة';
    return '$min - $max ساعة';
  }

  Widget _buildDeliveryCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 60,
                width: 60,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _background,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: _border),
                ),
                child: _optionLogo != null && _optionLogo!.isNotEmpty
                    ? Image.network(
                  _optionLogo!,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) {
                    return const Icon(
                      Icons.local_shipping_outlined,
                      color: _primary,
                      size: 29,
                    );
                  },
                )
                    : const Icon(
                  Icons.local_shipping_outlined,
                  color: _primary,
                  size: 29,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _optionLabel.isEmpty ? 'خدمة التوصيل' : _optionLabel,
                      style: const TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                    if (_optionCode.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        'رمز الخدمة: $_optionCode',
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                    if (_optionBadge != null &&
                        _optionBadge!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _successBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _optionBadge!,
                          style: const TextStyle(
                            color: _success,
                            fontWeight: FontWeight.w800,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _price.toStringAsFixed(3),
                    style: const TextStyle(
                      color: _primary,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'ر.ع.',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: _background,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                _iconTile(
                  Icons.schedule_outlined,
                  color: _primary,
                  tileSize: 34,
                  size: 18,
                  radius: 10,
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'المدة المتوقعة للتوصيل',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 11,
                    ),
                  ),
                ),
                Text(
                  _etaText(),
                  style: const TextStyle(
                    color: _navy,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SHIPMENT DETAILS
  // ---------------------------------------------------------------------------

  Widget _buildShipmentDetails() {
    final contents = _asStringList(_filterData['content_names']);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 5),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          _detailRow(
            Icons.straighten_outlined,
            'حجم الشحنة',
            _display(_filterData['size_name']),
          ),
          _detailDivider(),
          _detailRow(
            Icons.numbers_rounded,
            'عدد الطرود',
            '${_filterData['count'] ?? 1}',
          ),
          _detailDivider(),
          _detailRow(
            Icons.local_shipping_outlined,
            'نوع التوصيل',
            _display(_filterData['delivery_type_name']),
          ),
          _detailDivider(),
          _detailRow(
            Icons.business_outlined,
            'شركة التوصيل',
            _display(_filterData['courier_name']),
          ),
          if (contents.isNotEmpty) ...[
            _detailDivider(),
            const SizedBox(height: 13),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'محتويات الشحنة',
                style: const TextStyle(
                  color: _navy,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: contents.map((item) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _background,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: _border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.inventory_2_outlined,
                          size: 15,
                          color: _primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item,
                          style: const TextStyle(
                            fontSize: 11,
                            color: _navy,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 13),
          ],
        ],
      ),
    );
  }

  Widget _detailRow(
      IconData icon,
      String label,
      String value,
      ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _iconTile(
            icon,
            color: _primary,
            tileSize: 36,
            size: 18,
            radius: 11,
          ),
          const SizedBox(width: 11),
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: _muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            flex: 5,
            child: Text(
              value.isEmpty ? '-' : value,
              textAlign: TextAlign.left,
              style: const TextStyle(
                fontSize: 12,
                color: _navy,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // NOTES
  // ---------------------------------------------------------------------------

  Widget _buildNotes() {
    return Container(
      decoration: _cardDecoration(),
      child: TextField(
        controller: _notes,
        enabled: !_submitting,
        minLines: 1,
        maxLines: 3,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(
          hintText: 'أضف أي ملاحظات خاصة بالتوصيل...',
          hintStyle: TextStyle(color: _muted, fontSize: 13),
          prefixIcon: Icon(Icons.sticky_note_2_outlined, size: 20, color: _muted),
          border: InputBorder.none,
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
      ),
    );
  }

  /// Sender and receiver in one card, with a way back to change them.
  Widget _buildPeopleCard() {
    Widget row(IconData icon, String role, String name, String phone) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          _iconTile(icon, tileSize: 36, size: 18, radius: 11),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(role, style: const TextStyle(fontSize: 11, color: _muted)),
                const SizedBox(height: 3),
                Text(
                  name.trim().isEmpty ? 'غير متوفر' : name.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: _navy, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
          Text(
            phone.trim().isEmpty ? '-' : phone.trim(),
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 12, color: _navy, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(15, 5, 15, 0),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          row(Icons.person_pin_circle_outlined, 'المستلم', widget.receiverName, widget.receiverPhone),
          _detailDivider(),
          row(Icons.person_outline_rounded, 'المرسل', widget.senderName, widget.senderPhone),
          _detailDivider(),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: _submitting ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('تعديل', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
              style: TextButton.styleFrom(foregroundColor: _primary),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PAYMENT OPTIONS
  // ---------------------------------------------------------------------------

  Widget _buildPaymentOptions() {
    return Column(
      children: [
        _paymentOption(
          value: 'cash',
          title: 'الدفع عند الاستلام',
          subtitle: 'تحصيل تكلفة الشحن عند التسليم',
          icon: Icons.payments_outlined,
        ),
        const SizedBox(height: 11),
        _paymentOption(
          value: 'prepaid',
          title: 'مسبق الدفع',
          subtitle: 'يتطلب بوابة دفع إلكترونية مفعّلة',
          icon: Icons.credit_card_outlined,
        ),
      ],
    );
  }

  Widget _paymentOption({
    required String value,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final selected = _paymentType == value;

    return InkWell(
      onTap: _submitting
          ? null
          : () => setState(() => _paymentType = value),
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFE5F6EF)
              : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? _primary : _border,
            width: selected ? 1.6 : 1,
          ),
          boxShadow: selected
              ? const [
            BoxShadow(
              color: Color(0x1202C484),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ]
              : null,
        ),
        child: Row(
          children: [
            _iconTile(
              icon,
              color: selected ? _primary : _muted,
              tileSize: 43,
              size: 22,
              radius: 12,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? _primary : _muted,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // NOTICE
  // ---------------------------------------------------------------------------

  Widget _buildNotice() {
    const Color noticeColor = Color(0xFF9A6A12);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _warningBg,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: const Color(0xFFF4E4BD),
        ),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: noticeColor,
            size: 21,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'يرجى مراجعة بيانات الشحنة قبل التأكيد. '
                  'سيتم إرسال الطلب إلى الخادم لإنشاء الشحنة.',
              style: TextStyle(
                color: Color(0xFF76541A),
                fontSize: 12,
                height: 1.7,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // FIXED BOTTOM BAR
  // ---------------------------------------------------------------------------

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: _border),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x0A021639),
            blurRadius: 18,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'الإجمالي',
                    style: TextStyle(
                      color: _muted,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${_price.toStringAsFixed(3)} ر.ع.',
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 5,
              child: SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _handleContinue,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: _primary.withOpacity(0.55),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(17),
                    ),
                  ),
                  child: _submitting
                      ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 9),
                      Flexible(
                        child: Text(
                          _stage,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  )
                      : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          'تأكيد وإرسال الطلب',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 19,
                      ),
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

  // ---------------------------------------------------------------------------
  // VALIDATION AND SHIPMENT SUBMISSION
  // ---------------------------------------------------------------------------

  Future<void> _handleContinue() async {
    if (_submitting) return;

    if (_pickup == null || _destination == null) {
      _showMessage('حدد موقع الاستلام وموقع التسليم أولاً.');
      return;
    }

    if (widget.senderName.trim().isEmpty ||
        widget.senderPhone.trim().isEmpty ||
        widget.receiverName.trim().isEmpty ||
        widget.receiverPhone.trim().isEmpty) {
      _showMessage(
        'بيانات المرسل أو المستلم غير مكتملة. ارجع وأكمل البيانات.',
      );
      return;
    }

    if (_paymentType == 'prepaid') {
      _showMessage(
        'الدفع الإلكتروني غير مفعّل في هذا المسار. '
            'لن يتم إنشاء طلب مدفوع قبل تأكيد الدفع من بوابة الدفع.',
      );
      return;
    }

    if (_courierCompanyId == null &&
        (_carrierId == null || _carrierId!.trim().isEmpty)) {
      _showMessage(
        'لم يتم تحديد شركة توصيل. ارجع واختر شركة وخدمة التوصيل.',
      );
      return;
    }

    await _processShipment(isPaid: false);
  }

  Future<void> _processShipment({required bool isPaid}) async {
    if (_submitting) return;

    setState(() => _submitting = true);

    try {
      // 1) Sender and receiver must exist as clients on the carrier.
      await _checkParties();

      // 2) Create the shipment (FictionX → the chosen carrier).
      if (mounted) setState(() => _stage = 'جاري إنشاء الشحنة...');
      final created = await _saveShipmentToDB(isPaid: isPaid);

      if (!mounted) return;

      final fxReference =
      (created['fx_reference'] ?? '').toString().trim();

      if (fxReference.isEmpty) {
        debugPrint(
          'Shipment API response missing fx_reference: $created',
        );

        _showMessage(
          'استجاب الخادم، لكن لم يتم إرجاع رقم تتبع الشحنة. '
              'تحقق من استجابة API قبل إعادة المحاولة.',
        );
        return;
      }

      // The offer is used up; a new shipment needs fresh prices.
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('selected_quote_id');
      if (!mounted) return;

      if (created['sent_to_carrier'] == false) {
        _showMessage('تم حفظ الطلب، وسيتم إرساله لشركة التوصيل لاحقاً.');
      }

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => ShipmentTrackingPage(
            fxReference: fxReference,
          ),
        ),
      );
    } catch (e, stackTrace) {
      debugPrint('Shipment creation failed: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      _showMessage(_friendlyError(e));
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  /// Checks the sender and receiver on the carrier (client/check-exists) and
  /// creates whichever is missing (client/create). If the carrier refuses one
  /// of them (e.g. invalid phone number) the order stops here. If the check
  /// itself can't be made, the server checks again while creating the shipment.
  Future<void> _checkParties() async {
    String? refused;
    final carrierId = (_carrierId ?? '').trim();
    if (carrierId.isEmpty) return;
    if (mounted) setState(() => _stage = 'نتحقق من بيانات المرسل والمستلم...');
    try {
      final r = await api.checkParties(
        carrierId: carrierId,
        senderName: widget.senderName.trim(),
        senderPhone: widget.senderPhone.trim(),
        receiverName: widget.receiverName.trim(),
        receiverPhone: widget.receiverPhone.trim(),
      );
      if (r['skipped'] == true) return; // carrier without client accounts (Aramex, DHL)

      String line(String role, String who) {
        final p = r[role];
        if (p is! Map) return '$who: —';
        final status = p['status']?.toString() ?? '';
        final text = switch (status) {
          'cached' || 'found' => 'موجود',
          'created' => 'تم إنشاؤه',
          _ => 'تعذر التحقق (${p['error'] ?? ''})',
        };
        debugPrint('Party $role: $status client_id=${p['client_id']} ${p['error'] ?? ''}');
        return '$who: $text';
      }

      final sender = line('sender', 'المرسل');
      final receiver = line('receiver', 'المستلم');
      debugPrint('Parties → $sender | $receiver');
      String? bad(String role, String who) {
        final p = r[role];
        if (p is! Map || p['status']?.toString() != 'failed') return null;
        final err = (p['error'] ?? '').toString();
        final why = err.toLowerCase().contains('phone') ? 'رقم الهاتف غير صحيح' : err;
        return '$who: $why';
      }

      final problems = [bad('receiver', 'المستلم'), bad('sender', 'المرسل')].whereType<String>();
      if (problems.isNotEmpty) {
        refused = 'لم يتم إنشاء الشحنة. ${problems.join(' — ')}. اضغط «تعديل» لتصحيح البيانات.';
      }
    } catch (e) {
      debugPrint('Party check could not run (server re-checks on create): $e');
    }
    if (refused != null) throw _PartyRefused(refused);
  }

  Future<Map<String, dynamic>> _saveShipmentToDB({
    required bool isPaid,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final now = DateTime.now().toIso8601String();
    final shipmentCode =
        'ORD-${DateTime.now().millisecondsSinceEpoch}';

    final contentNames =
    _asStringList(_filterData['content_names']);

    // Live-rate offer the user picked: fixes the price on the server and
    // tells it which state / wilaya / area to send to the carrier.
    final quoteId = prefs.getString('selected_quote_id');
    final weightKg = prefs.getDouble('shipment_weight_kg') ?? 1.0;

    final shipmentData = <String, dynamic>{
      // Replace with the authenticated user's ID when provided by your API.
      'user_id': 1,
      'code': shipmentCode,
      'status_id': 1,
      'type': 1,
      'shipping_date': now,
      'created_at': now,

      'courier_company_id': _courierCompanyId,
      'delivery_type_id': _deliveryTypeId,
      'company_delivery_option_id':
      _selectedOptionId ?? prefs.getInt('selected_option_id'),
      'courier_name': _filterData['courier_name'],
      'delivery_option_name': _optionLabel,
      'delivery_option_code': _optionCode,
      'courier_logo': _optionLogo,
      'carrier_id': _carrierId,

      'sender_name': widget.senderName.trim(),
      'sender_phone': widget.senderPhone.trim(),
      'receiver_name': widget.receiverName.trim(),
      'receiver_phone': widget.receiverPhone.trim(),

      'pickup_address': _pickupLabel,
      'destination_address': _destinationLabel,
      'pickup_lat': _pickup!.latitude,
      'pickup_lng': _pickup!.longitude,
      'destination_lat': _destination!.latitude,
      'destination_lng': _destination!.longitude,

      'size_name': _filterData['size_name'],
      'count': _filterData['count'] ?? 1,
      'content_names': contentNames,
      'eta_min_hours': _etaMinHours,
      'eta_max_hours': _etaMaxHours,

      'payment_type': _paymentType == 'cash' ? 1 : 2,
      'paid': isPaid ? 1 : 0,
      'shipping_cost': _price,
      'total_cost': _price,
      'amount_to_be_collected':
      _paymentType == 'cash' ? _price : 0,

      'notes': _notes.text.trim(),
      'from_country_id': 1,
      'to_country_id': 1,

      // ── Fields the server actually reads ──
      'pickup': {
        'name': widget.senderName.trim(),
        'phone': widget.senderPhone.trim(),
        'address': _pickupLabel,
        'lat': _pickup!.latitude,
        'lng': _pickup!.longitude,
        if (_pickupArea != null) 'state_id': _pickupArea!.stateId,
        if (_pickupArea != null) 'welaya_id': _pickupArea!.welayaId,
        if (_pickupArea != null) 'area_id': _pickupArea!.areaId,
      },
      'drop': {
        'name': widget.receiverName.trim(),
        'phone': widget.receiverPhone.trim(),
        'address': _area == null ? _destinationLabel : '${_area!.label} - $_destinationLabel',
        'lat': _destination!.latitude,
        'lng': _destination!.longitude,
        if (_area != null) 'state_id': _area!.stateId,
        if (_area != null) 'welaya_id': _area!.welayaId,
        if (_area != null) 'area_id': _area!.areaId,
      },
      if (quoteId != null && quoteId.isNotEmpty) 'quote_id': quoteId,
      'weight_kg': weightKg,
      // Cash on delivery: the amount the courier collects from the receiver.
      'cod_amount': _paymentType == 'cash' ? _price : 0,
      'more_info': _notes.text.trim(),

    };

    print(
      'Creating shipment: '
          'companyId=$_courierCompanyId, '
          'deliveryTypeId=$_deliveryTypeId, '
          'optionId=${shipmentData['company_delivery_option_id']}, '
          'carrierId=$_carrierId, '
          'paymentType=${shipmentData['payment_type']}',
    );

    final response = await api.saveShipmentToDB(shipmentData);

    print(
      'Shipment API response keys: ${response.keys.toList()}',
    );
    print('Shipment: ${response['fx_reference']} | '
        'sent_to_carrier=${response['sent_to_carrier']} | '
        'carrier_code=${response['carrier_code']} | '
        'carrier_error=${response['carrier_error']} | '
        'total=${response['total_cost']} | '
        'area=${response['to_state_id']}/${response['to_welaya_id']}/${response['to_area_id']}');
    return response;

  }

  // ---------------------------------------------------------------------------
  // ERROR HANDLING
  // ---------------------------------------------------------------------------

  String _friendlyError(Object error) {
    if (error is _PartyRefused) return error.message;
    final raw = error.toString();
    final normalized = raw.toLowerCase();

    // The server already explains these in Arabic (receiver refused, carrier
    // refused the shipment, price changed…): show its message as it is.
    if (RegExp(r'[\u0600-\u06FF]').hasMatch(raw)) {
      return raw.replaceFirst('Exception: ', '').trim();
    }

    if (normalized.contains('no active carrier account') ||
        normalized.contains('link your account to this carrier')) {
      return 'لا يوجد حساب توصيل نشط مرتبط بشركة التوصيل المختارة. '
          'يرجى ربط حساب الشركة أو التواصل مع المسؤول، ثم المحاولة مرة أخرى.';
    }

    if (normalized.contains('expired') ||
        normalized.contains('refresh the offers') ||
        normalized.contains('already used')) {
      return 'انتهت صلاحية السعر المعروض. ارجع لصفحة العروض لتحديث الأسعار ثم أكمل الطلب.';
    }

    if (normalized.contains('does not deliver')) {
      return 'شركة التوصيل المختارة لا تخدم منطقة التسليم. اختر شركة أخرى من العروض.';
    }

    if (normalized.contains('unauthorized') ||
        normalized.contains('unauthenticated') ||
        normalized.contains('401')) {
      return 'انتهت جلسة الدخول أو لا تملك صلاحية إنشاء الشحنة. '
          'سجّل الدخول مرة أخرى.';
    }

    if (normalized.contains('timeout') ||
        normalized.contains('socketexception')) {
      return 'تعذر الاتصال بالخادم. تحقق من الإنترنت وحاول مرة أخرى.';
    }

    if (normalized.contains('422') ||
        normalized.contains('validation')) {
      return 'بعض بيانات الشحنة غير مقبولة من الخادم. '
          'تحقق من شركة التوصيل والخدمة المختارة.';
    }

    final cleaned = raw.replaceFirst('Exception: ', '').trim();

    return 'فشل إرسال الطلب: '
        '${cleaned.length > 240 ? '${cleaned.substring(0, 240)}…' : cleaned}';
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            textDirection: TextDirection.rtl,
          ),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _navy,
          duration: const Duration(seconds: 5),
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 18),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }
}

/// The carrier refused the sender or the receiver; no shipment was created.
class _PartyRefused implements Exception {
  final String message;
  const _PartyRefused(this.message);

  @override
  String toString() => message;
}