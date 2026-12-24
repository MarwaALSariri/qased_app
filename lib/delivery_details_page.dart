import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'auth_guard.dart';
import 'delivery_summary_page.dart';
import 'filter_page.dart';

// Qased theme
const Color _primary = Color(0xFF02C484);
const Color _dark = Color(0xFF02754F);
const Color _background = Color(0xFFF5FBF8);
const Color _softGreen = Color(0xFFE5F8F0);
const Color _border = Color(0xFFDCEDE5);
const Color _textPrimary = Color(0xFF17352B);
const Color _textSecondary = Color(0xFF71877D);
const Color _danger = Color(0xFFC62828);

class DeliveryDetailsPage extends StatefulWidget {
  const DeliveryDetailsPage({super.key});

  @override
  State<DeliveryDetailsPage> createState() => _DeliveryDetailsPageState();
}

class _DeliveryDetailsPageState extends State<DeliveryDetailsPage> {
  // Location
  LatLng? _pickup;
  LatLng? _destination;
  String _pickupLabel = '';
  String _destinationLabel = '';

  // Delivery option
  String _optionLabel = '';
  String? _optionBadge;
  String? _optionLogo;
  double _price = 0;
  int? _etaMinHours;
  int? _etaMaxHours;

  /// Passed to the summary page, which reads these exact keys.
  Map<String, dynamic> _filterData = {};

  final _senderName = TextEditingController();
  final _senderPhone = TextEditingController();
  final _receiverName = TextEditingController();
  final _receiverPhone = TextEditingController();

  final _receiverNameFocus = FocusNode();
  final _receiverPhoneFocus = FocusNode();

  // Sender = the signed-in user by default (saved at login), editable.
  String _profileName = '';
  String _profilePhone = '';
  bool _editingSender = false;

  bool _showErrors = false; // on after the first press of continue
  bool _continuing = false;
  bool _pickingContact = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_senderName, _senderPhone, _receiverName, _receiverPhone]) {
      c.addListener(_onFieldChanged);
    }
    _loadData();
  }

  @override
  void dispose() {
    _senderName.dispose();
    _senderPhone.dispose();
    _receiverName.dispose();
    _receiverPhone.dispose();
    _receiverNameFocus.dispose();
    _receiverPhoneFocus.dispose();
    super.dispose();
  }

  /// Error texts disappear as soon as the field is filled.
  void _onFieldChanged() {
    if (mounted && _showErrors) setState(() {});
  }

  // ---------------------------------------------------------
  // DATA
  // ---------------------------------------------------------

  Future<void> _loadData() async {
    await _loadOrder();
    await _loadSender();
  }

  /// Everything chosen on the previous screens.
  Future<void> _loadOrder() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    final pLat = prefs.getDouble('pickup_lat');
    final pLng = prefs.getDouble('pickup_lng');
    final dLat = prefs.getDouble('destination_lat');
    final dLng = prefs.getDouble('destination_lng');

    setState(() {
      _pickup = pLat != null && pLng != null ? LatLng(pLat, pLng) : null;
      _destination = dLat != null && dLng != null ? LatLng(dLat, dLng) : null;
      _pickupLabel = prefs.getString('pickup_label') ?? '';
      _destinationLabel = prefs.getString('destination_label') ?? '';

      _optionLabel = prefs.getString('delivery_option_label') ?? '';
      _etaMinHours = prefs.getInt('delivery_option_eta_min');
      _etaMaxHours = prefs.getInt('delivery_option_eta_max');
      _price = prefs.getDouble('delivery_option_price') ?? 0;
      _optionBadge = prefs.getString('delivery_option_badge_ar') ??
          prefs.getString('delivery_option_badge');
      _optionLogo = prefs.getString('selected_courier_logo') ??
          prefs.getString('delivery_option_logo');

      _filterData = {
        'pickup_lat': pLat,
        'pickup_lng': pLng,
        'destination_lat': dLat,
        'destination_lng': dLng,
        'pickup_label': _pickupLabel,
        'destination_label': _destinationLabel,
        'size_name': prefs.getString('filter_size_name') ?? '-',
        'count': prefs.getInt('filter_count') ?? 1,
        'delivery_type_name': prefs.getString('filter_delivery_type_name') ?? '-',
        'courier_name': prefs.getString('selected_courier_name') ?? '-',
        'content_names': prefs.getStringList('filter_content_names') ?? <String>[],
        'courier_company_id': prefs.getInt('selected_courier_company_id'),
        'delivery_type_id': prefs.getInt('selected_delivery_type_id'),
      };
    });
  }

  /// Sender details from the login profile.
  Future<void> _loadSender() async {
    final prefs = await SharedPreferences.getInstance();
    const placeholder = 'مستخدم';

    var name = (prefs.getString('user_name') ?? '').trim();
    if ((name.isEmpty || name == placeholder) && await isLoggedIn()) {
      // No name saved at login → ask the server once.
      try {
        name = (await api.refreshProfile() ?? '').trim();
      } catch (e) {
        debugPrint('refreshProfile failed: $e');
      }
    }
    if (!mounted) return;

    setState(() {
      _profileName = name == placeholder ? '' : name;
      _profilePhone = (prefs.getString('user_phone') ?? '').trim();
      if (_senderName.text.isEmpty && _senderPhone.text.isEmpty) {
        _senderName.text = _profileName;
        _senderPhone.text = _profilePhone;
      }
      // Something is missing → let the user type it.
      _editingSender = _isBlank(_senderName) || _isBlank(_senderPhone);
    });
  }

  bool _isBlank(TextEditingController c) => c.text.trim().isEmpty;

  bool get _hasProfile => _profileName.isNotEmpty && _profilePhone.isNotEmpty;

  String get _priceText => _price.toStringAsFixed(3);

  // ---------------------------------------------------------
  // PAGE
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _background,
        appBar: _buildAppBar(),
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildRouteCard(),
                    const SizedBox(height: 14),
                    _buildReceiverCard(),
                    const SizedBox(height: 14),
                    _buildSenderCard(),
                    const SizedBox(height: 14),
                    _buildOrderCard(),
                  ],
                ),
              ),
            ),
            _buildBottomBar(), // always visible, above the keyboard
          ],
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
          icon: const Icon(Icons.arrow_back_ios_rounded, size: 20),
          color: _textPrimary,
          style: IconButton.styleFrom(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: _border),
            ),
          ),
        ),
      ),
      title: const Text(
        'المستلم والمرسل',
        style: TextStyle(color: _textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
      ),
    );
  }

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(16)}) {
    return Container(
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: child,
    );
  }

  Widget _cardTitle(String title, {Widget? trailing}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(color: _textPrimary, fontSize: 16, fontWeight: FontWeight.w800),
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  // ---------------------------------------------------------
  // ROUTE
  // ---------------------------------------------------------

  Widget _buildRouteCard() {
    return _card(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (_pickup != null && _destination != null)
            SizedBox(height: 140, child: _buildMap(_pickup!, _destination!)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _buildStop(Icons.radio_button_checked, _primary, 'من', _pickupLabel),
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(start: 10),
                    child: SizedBox(
                      height: 14,
                      width: 2,
                      child: ColoredBox(color: _border),
                    ),
                  ),
                ),
                _buildStop(Icons.location_on_rounded, Colors.redAccent, 'إلى', _destinationLabel),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStop(IconData icon, Color color, String title, String value) {
    return Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 10),
        SizedBox(
          width: 30,
          child: Text(title, style: const TextStyle(color: _textSecondary, fontSize: 13)),
        ),
        Expanded(
          child: Text(
            value.isNotEmpty ? value : 'لم يتم تحديد الموقع',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _textPrimary, fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  /// A still preview showing both points; touches go to the page scroll.
  Widget _buildMap(LatLng from, LatLng to) {
    final bounds = LatLngBounds(
      southwest: LatLng(
        from.latitude < to.latitude ? from.latitude : to.latitude,
        from.longitude < to.longitude ? from.longitude : to.longitude,
      ),
      northeast: LatLng(
        from.latitude > to.latitude ? from.latitude : to.latitude,
        from.longitude > to.longitude ? from.longitude : to.longitude,
      ),
    );

    return IgnorePointer(
      child: GoogleMap(
        initialCameraPosition: CameraPosition(
          target: LatLng(
            (from.latitude + to.latitude) / 2,
            (from.longitude + to.longitude) / 2,
          ),
          zoom: 10,
        ),
        minMaxZoomPreference: const MinMaxZoomPreference(null, 16),
        onMapCreated: (controller) async {
          // The map needs its size before it can fit both points.
          await Future<void>.delayed(const Duration(milliseconds: 300));
          if (!mounted) return;
          try {
            await controller.moveCamera(CameraUpdate.newLatLngBounds(bounds, 36));
          } catch (e) {
            debugPrint('Could not fit the map: $e');
          }
        },
        markers: {
          Marker(
            markerId: const MarkerId('pickup'),
            position: from,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
          ),
          Marker(
            markerId: const MarkerId('destination'),
            position: to,
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
          ),
        },
        polylines: {
          Polyline(
            polylineId: const PolylineId('route'),
            points: [from, to],
            width: 4,
            color: _primary,
            patterns: [PatternItem.dash(20), PatternItem.gap(10)],
          ),
        },
        zoomControlsEnabled: false,
        mapToolbarEnabled: false,
        myLocationButtonEnabled: false,
      ),
    );
  }

  // ---------------------------------------------------------
  // RECEIVER / SENDER
  // ---------------------------------------------------------

  Widget _buildReceiverCard() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle('لمن الشحنة؟'),
          const SizedBox(height: 14),
          _contactsButton(isSender: false),
          const SizedBox(height: 12),
          _field(
            controller: _receiverName,
            focusNode: _receiverNameFocus,
            label: 'اسم المستلم',
            icon: Icons.person_outline_rounded,
            error: 'أدخل اسم المستلم',
            onSubmitted: (_) => _receiverPhoneFocus.requestFocus(),
          ),
          const SizedBox(height: 12),
          _field(
            controller: _receiverPhone,
            focusNode: _receiverPhoneFocus,
            label: 'رقم هاتف المستلم',
            icon: Icons.phone_outlined,
            error: 'أدخل رقم هاتف المستلم',
            isPhone: true,
            action: TextInputAction.done,
          ),
        ],
      ),
    );
  }

  Widget _buildSenderCard() {
    return _card(
      child: _editingSender ? _buildSenderForm() : _buildSenderRow(),
    );
  }

  Widget _buildSenderRow() {
    final name = _senderName.text.trim();
    final phone = _senderPhone.text.trim();

    return Row(
      children: [
        CircleAvatar(
          radius: 21,
          backgroundColor: _softGreen,
          child: Text(
            name.isNotEmpty ? name.characters.first : '؟',
            style: const TextStyle(color: _dark, fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('المرسل', style: TextStyle(color: _textSecondary, fontSize: 12)),
              const SizedBox(height: 2),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _textPrimary, fontSize: 14, fontWeight: FontWeight.w800),
              ),
              Text(
                phone,
                textDirection: TextDirection.ltr,
                style: const TextStyle(color: _textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => setState(() => _editingSender = true),
          style: TextButton.styleFrom(foregroundColor: _dark),
          child: const Text('تغيير', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  Widget _buildSenderForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cardTitle(
          'المرسل',
          trailing: _hasProfile
              ? TextButton(
            onPressed: () => setState(() {
              _senderName.text = _profileName;
              _senderPhone.text = _profilePhone;
              _editingSender = false;
            }),
            style: TextButton.styleFrom(foregroundColor: _dark),
            child: const Text('استخدام بياناتي', style: TextStyle(fontWeight: FontWeight.w700)),
          )
              : null,
        ),
        const SizedBox(height: 12),
        _contactsButton(isSender: true),
        const SizedBox(height: 12),
        _field(
          controller: _senderName,
          label: 'اسم المرسل',
          icon: Icons.person_outline_rounded,
          error: 'أدخل اسم المرسل',
        ),
        const SizedBox(height: 12),
        _field(
          controller: _senderPhone,
          label: 'رقم هاتف المرسل',
          icon: Icons.phone_outlined,
          error: 'أدخل رقم هاتف المرسل',
          isPhone: true,
          action: TextInputAction.done,
        ),
      ],
    );
  }

  Widget _contactsButton({required bool isSender}) {
    return SizedBox(
      height: 48,
      child: TextButton.icon(
        onPressed: () => _pickContact(isSender: isSender),
        icon: const Icon(Icons.contacts_outlined, size: 19),
        label: const Text('اختيار من جهات الاتصال', style: TextStyle(fontWeight: FontWeight.w700)),
        style: TextButton.styleFrom(
          foregroundColor: _dark,
          backgroundColor: _softGreen,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }

  InputDecoration _decoration({String? label, IconData? icon, String? errorText}) {
    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );

    return InputDecoration(
      labelText: label,
      errorText: errorText,
      labelStyle: const TextStyle(color: _textSecondary, fontSize: 14),
      prefixIcon: icon == null ? null : Icon(icon, size: 20, color: _textSecondary),
      filled: true,
      fillColor: _background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: border(_border),
      focusedBorder: border(_primary, 1.6),
      errorBorder: border(_danger),
      focusedErrorBorder: border(_danger, 1.6),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required String error,
    FocusNode? focusNode,
    bool isPhone = false,
    TextInputAction action = TextInputAction.next,
    ValueChanged<String>? onSubmitted,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      keyboardType: isPhone ? TextInputType.phone : TextInputType.name,
      textInputAction: action,
      textDirection: isPhone ? TextDirection.ltr : null,
      textAlign: isPhone ? TextAlign.right : TextAlign.start,
      onSubmitted: onSubmitted,
      style: const TextStyle(color: _textPrimary, fontSize: 15, fontWeight: FontWeight.w600),
      decoration: _decoration(
        label: label,
        icon: icon,
        errorText: _showErrors && _isBlank(controller) ? error : null,
      ),
    );
  }

  // ---------------------------------------------------------
  // ORDER DETAILS
  // ---------------------------------------------------------

  Widget _buildOrderCard() {
    String read(String key) {
      final value = (_filterData[key] ?? '').toString().trim();
      return value.isEmpty ? '-' : value;
    }

    final courier = read('courier_name');
    final title = courier != '-'
        ? courier
        : (_optionLabel.isNotEmpty ? _optionLabel : 'خدمة التوصيل');
    final contents = (_filterData['content_names'] as List? ?? const []).join('، ');
    final badge = (_optionBadge ?? '').trim();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle(
            'تفاصيل الطلب',
            trailing: TextButton(
              onPressed: _editOrder,
              style: TextButton.styleFrom(foregroundColor: _dark),
              child: const Text('تعديل', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _buildLogo(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _textPrimary, fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    if (_optionLabel.isNotEmpty && _optionLabel != title)
                      Text(
                        _optionLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _textSecondary, fontSize: 12.5),
                      ),
                    if (badge.isNotEmpty)
                      Text(
                        badge,
                        style: const TextStyle(color: _dark, fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: _border),
          ),
          _detailRow('مدة التوصيل', _etaText()),
          _detailRow('حجم الشحنة', read('size_name')),
          _detailRow('عدد القطع', '${_filterData['count'] ?? 1}'),
          _detailRow('نوع التوصيل', read('delivery_type_name')),
          if (contents.isNotEmpty) _detailRow('المحتويات', contents),
        ],
      ),
    );
  }

  Widget _buildLogo() {
    const fallback = Icon(Icons.local_shipping_outlined, size: 24, color: _dark);
    final logo = (_optionLogo ?? '').trim();

    return Container(
      width: 46,
      height: 46,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: _softGreen, borderRadius: BorderRadius.circular(12)),
      child: logo.isEmpty
          ? fallback
          : Image.network(logo, fit: BoxFit.contain, errorBuilder: (_, __, ___) => fallback),
    );
  }

  Widget _detailRow(String title, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(title, style: const TextStyle(color: _textSecondary, fontSize: 13)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(color: _textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  /// The carriers answer in hours; show days from 24 hours up.
  /// A missing or 0 value shows the default 12 - 48 hours.
  String _etaText() {
    int? known(int? hours) => hours != null && hours > 0 ? hours : null;
    final knownMin = known(_etaMinHours);
    final knownMax = known(_etaMaxHours);
    if (knownMin == null && knownMax == null) return '12 - 48 ساعة';

    var min = knownMin ?? 12;
    var max = knownMax ?? 48;
    // Only one value came and it is outside the default range.
    if (min > max) min = max = knownMax ?? min;
    if (max < 24) return min == max ? '$max ساعة' : '$min - $max ساعة';

    final a = (min / 24).ceil();
    final b = (max / 24).ceil();
    if (a != b) return '$a - $b ${b > 10 ? 'يومًا' : 'أيام'}';
    if (b == 1) return 'يوم واحد';
    if (b == 2) return 'يومان';
    return '$b ${b > 10 ? 'يومًا' : 'أيام'}';
  }

  Future<void> _editOrder() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const FilterPage()),
    );
    if (mounted) await _loadOrder(); // show what was changed there
  }

  // ---------------------------------------------------------
  // CONTINUE
  // ---------------------------------------------------------

  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _border)),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الإجمالي', style: TextStyle(fontSize: 12, color: _textSecondary)),
                Text(
                  '$_priceText ر.ع',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: _textPrimary),
                ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: SizedBox(
                height: 54,
                child: ElevatedButton(
                  onPressed: _handleContinue,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text(
                    'متابعة للدفع',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleContinue() async {
    if (_continuing) return;
    _continuing = true;
    try {
      await _validateAndContinue();
    } finally {
      _continuing = false;
    }
  }

  Future<void> _validateAndContinue() async {
    FocusScope.of(context).unfocus();
    setState(() => _showErrors = true);

    // Focusing the empty field also scrolls to it.
    if (_isBlank(_receiverName)) {
      _receiverNameFocus.requestFocus();
      return;
    }
    if (_isBlank(_receiverPhone)) {
      _receiverPhoneFocus.requestFocus();
      return;
    }

    // Must be signed in before payment.
    if (!await isLoggedIn()) {
      if (!mounted) return;
      if (!await ensureLoggedIn(context)) return;
      if (!mounted) return;
      await _loadSender(); // fills the sender from the new profile
    }
    if (!mounted) return;

    if (_isBlank(_senderName) || _isBlank(_senderPhone)) {
      setState(() => _editingSender = true);
      _showMessage('أكمل بيانات المرسل');
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DeliverySummaryPage(
          filterData: _filterData,
          senderName: _senderName.text.trim(),
          senderPhone: _senderPhone.text.trim(),
          receiverName: _receiverName.text.trim(),
          receiverPhone: _receiverPhone.text.trim(),
          price: _price,
          notes: '', // typed on the summary page
        ),
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), behavior: SnackBarBehavior.floating));
  }

  // ---------------------------------------------------------
  // CONTACTS
  // ---------------------------------------------------------

  Future<void> _pickContact({required bool isSender}) async {
    if (_pickingContact) return;
    _pickingContact = true;
    FocusScope.of(context).unfocus();

    try {
      // flutter_contacts asks the system itself. permission_handler is not used
      // here: on iOS it always answers "denied" unless PERMISSION_CONTACTS=1 is
      // set in the build, and the system prompt never appears.
      final status = await FlutterContacts.permissions.request(PermissionType.read);
      debugPrint('Contacts permission: ${status.name}');
      if (!mounted) return;

      // "limited" = iOS 18+, the user shared only some contacts.
      final limited = status == PermissionStatus.limited;
      if (status != PermissionStatus.granted && !limited) {
        await _showSettingsDialog(
          title: 'لا يمكن الوصول إلى جهات الاتصال',
          message: 'فعّل إذن جهات الاتصال من إعدادات الجهاز، أو اكتب الاسم والرقم يدويًا.',
        );
        return;
      }

      final contacts = await FlutterContacts.getAll(
        properties: {ContactProperty.name, ContactProperty.phone},
      );
      if (!mounted) return;

      // One row per number, so a contact with two numbers can be chosen exactly.
      final entries = <_ContactEntry>[
        for (final contact in contacts)
          for (final phone in contact.phones)
            if (phone.number.trim().isNotEmpty)
              _ContactEntry((contact.displayName ?? '').trim(), phone.number.trim()),
      ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      if (entries.isEmpty) {
        if (limited) {
          await _showSettingsDialog(
            title: 'لا توجد جهات اتصال متاحة',
            message: 'سمحت للتطبيق بجهات اتصال محددة فقط. يمكنك إضافة المزيد من إعدادات الجهاز.',
          );
        } else {
          _showMessage('لا توجد جهات اتصال تحتوي على رقم هاتف');
        }
        return;
      }

      final picked = await showModalBottomSheet<_ContactEntry>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ContactPickerSheet(entries: entries),
      );
      if (!mounted || picked == null) return;

      setState(() {
        final name = isSender ? _senderName : _receiverName;
        final phone = isSender ? _senderPhone : _receiverPhone;
        name.text = picked.name;
        phone.text = _cleanPhone(picked.phone);
        if (isSender) _editingSender = _isBlank(name) || _isBlank(phone);
      });
    } catch (e) {
      debugPrint('Contact picker failed: $e');
      _showMessage('تعذر فتح جهات الاتصال. يمكنك إدخال البيانات يدويًا.');
    } finally {
      _pickingContact = false;
    }
  }

  Future<void> _showSettingsDialog({required String title, required String message}) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            title,
            style: const TextStyle(color: _textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
          ),
          content: Text(message, style: const TextStyle(color: _textSecondary, height: 1.6)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إدخال يدوي', style: TextStyle(color: _textSecondary)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'فتح الإعدادات',
                style: TextStyle(color: _dark, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
    if (open == true) await FlutterContacts.permissions.openSettings();
  }
}

/// Digits and a leading "+" only; Arabic digits become 0-9.
String _cleanPhone(String raw) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final latin = raw.split('').map((c) {
    final i = arabic.indexOf(c);
    return i < 0 ? c : '$i';
  }).join();
  final digits = latin.replaceAll(RegExp(r'[^0-9]'), '');
  return latin.contains('+') ? '+$digits' : digits;
}

class _ContactEntry {
  const _ContactEntry(this.name, this.phone);

  final String name;
  final String phone;
}

// ---------------------------------------------------------
// CONTACT PICKER SHEET
// ---------------------------------------------------------

class _ContactPickerSheet extends StatefulWidget {
  const _ContactPickerSheet({required this.entries});

  final List<_ContactEntry> entries;

  @override
  State<_ContactPickerSheet> createState() => _ContactPickerSheetState();
}

class _ContactPickerSheetState extends State<_ContactPickerSheet> {
  late List<_ContactEntry> _results = widget.entries;

  void _search(String value) {
    final query = value.trim().toLowerCase();
    final digits = _cleanPhone(query);
    setState(() {
      _results = widget.entries.where((e) {
        return e.name.toLowerCase().contains(query) ||
            (digits.isNotEmpty && _cleanPhone(e.phone).contains(digits));
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: FractionallySizedBox(
          heightFactor: 0.9,
          child: Material(
            color: Colors.white,
            clipBehavior: Clip.antiAlias,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 14, 8, 8),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'اختر جهة اتصال',
                          style: TextStyle(color: _textPrimary, fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        tooltip: 'إغلاق',
                        icon: const Icon(Icons.close_rounded, color: _textSecondary),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    onChanged: _search,
                    decoration: InputDecoration(
                      hintText: 'ابحث بالاسم أو الرقم',
                      hintStyle: const TextStyle(color: _textSecondary, fontSize: 14),
                      prefixIcon: const Icon(Icons.search_rounded, color: _textSecondary),
                      filled: true,
                      fillColor: _background,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: _results.isEmpty
                      ? const Center(
                    child: Text(
                      'لا توجد نتائج مطابقة',
                      style: TextStyle(color: _textSecondary),
                    ),
                  )
                      : ListView.builder(
                    itemCount: _results.length,
                    itemBuilder: (context, index) {
                      final entry = _results[index];
                      final name = entry.name.isEmpty ? 'بدون اسم' : entry.name;
                      return ListTile(
                        onTap: () => Navigator.pop(context, entry),
                        leading: CircleAvatar(
                          backgroundColor: _softGreen,
                          child: Text(
                            name.characters.first.toUpperCase(),
                            style: const TextStyle(color: _dark, fontWeight: FontWeight.w800),
                          ),
                        ),
                        title: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            entry.phone,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(color: _textSecondary, fontSize: 13),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}