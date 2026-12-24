
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qased_app/api_client.dart';
import 'package:qased_app/models/lookups.dart';

class FilterPage extends StatefulWidget {
const FilterPage({super.key});
@override
State<FilterPage> createState() => _FilterPageState();
}

class _FilterPageState extends State<FilterPage> with SingleTickerProviderStateMixin {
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

// UI
late final AnimationController _fadeCtrl;
late final Animation<double> _fadeAnimation;

final TextEditingController _otherDetailsCtrl = TextEditingController();



Future<void> _loadSavedDefaults() async {
final prefs = await SharedPreferences.getInstance();
// 0 = "nothing saved" (that's what _saveDefaults writes for null).
int? saved(String key) {
final v = prefs.getInt(key);
return (v == null || v == 0) ? null : v;
}

_selectedSizeId = saved('filter_size_id');
_selectedDeliveryTypeId = saved('filter_delivery_type_id');
_selectedCourierId = saved('filter_courier_id');
_count = prefs.getInt('filter_count') ?? 1;
if (_count < 1) _count = 1;

_allCouriersSelected = prefs.getBool('filter_all_couriers') ?? false;
_allDeliveryTypesSelected = prefs.getBool('filter_all_delivery_types') ?? false;

final contentList = prefs.getStringList('filter_content_ids');
if (contentList != null) {
_selectedContentIds
..clear()
..addAll(contentList.map(int.tryParse).whereType<int>());
}

_otherDetailsCtrl.text = prefs.getString('filter_other_details') ?? '';
}

Future<void> _saveDefaults() async {
final prefs = await SharedPreferences.getInstance();
await prefs.setInt('filter_size_id', _selectedSizeId ?? 0);
final selectedSizeObj = _sizes.firstWhere(
(s) => s.id == _selectedSizeId,
orElse: () => _sizes.isNotEmpty ? _sizes.first : PackageSize(id: 0, nameAr: '', nameEn: '', code: '', minKg: null, maxKg: null),
);
print("selectedSizeObj title");
print(selectedSizeObj.nameAr);

await prefs.setString('filter_size_name', selectedSizeObj.nameAr);
await prefs.setInt('filter_count', _count);
await prefs.setInt('filter_delivery_type_id', _selectedDeliveryTypeId ?? 0);
final selectedDelivery = _delivery.firstWhere(
(d) => d.id == _selectedDeliveryTypeId,
orElse: () => _delivery.isNotEmpty
? _delivery.first
    : DeliveryTypeM(id: 0, nameAr: '', nameEn: '', code: '', fromKind: '', toKind: ''),
);
print("selectedDelivery title");
print(selectedDelivery.nameAr);

await prefs.setString('filter_delivery_type_name', selectedDelivery.nameAr);
await prefs.setInt('filter_courier_id', _selectedCourierId ?? 0);
await prefs.setBool('filter_all_couriers', _allCouriersSelected);
await prefs.setBool('filter_all_delivery_types', _allDeliveryTypesSelected);

await prefs.setStringList(
'filter_content_ids',
_selectedContentIds.map((e) => e.toString()).toList(),
);
final selectedContents = _contents
    .where((c) => _selectedContentIds.contains(c.id))
    .map((c) => c.nameAr)
    .toList();

await prefs.setStringList('filter_content_names', selectedContents);
await prefs.setString('filter_other_details', _otherDetailsCtrl.text.trim());
}

Future<void> _updateAndSave(VoidCallback fn) async {
setState(fn);
await _saveDefaults();
}

@override
void initState() {
super.initState();
_fadeCtrl = AnimationController(
vsync: this,
duration: const Duration(milliseconds: 400),
);
_fadeAnimation = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
_init();
}

Future<void> _init() async {
await _loadSavedDefaults();
setState(() {
_future = _load();
});
}

Future<Lookups> _load() async {
final l = await api.getLookups();
_sizes = l.sizes;
_contents = l.contents;
_delivery = l.deliveryTypes;
_couriers = l.couriers;
_options = l.options;

// Ids saved on the phone that are no longer in the database → reset.
if (_selectedSizeId != null && !_sizes.any((s) => s.id == _selectedSizeId)) {
_selectedSizeId = null;
}
if (_selectedDeliveryTypeId != null && !_delivery.any((d) => d.id == _selectedDeliveryTypeId)) {
_selectedDeliveryTypeId = null;
}
if (_selectedCourierId != null && !_couriers.any((c) => c.id == _selectedCourierId)) {
_selectedCourierId = null;
}
_selectedContentIds.removeWhere((id) => !_contents.any((c) => c.id == id));

_selectedSizeId ??= _sizes.isNotEmpty ? _sizes.first.id : null;

if (_selectedContentIds.isEmpty && _contents.isNotEmpty) {
final other = _contents.firstWhere(
(c) => c.code.toUpperCase() == 'OTHER' || c.nameAr.trim() == 'أخرى',
orElse: () => _contents.first,
);
_selectedContentIds.add(other.id);
}

_selectedDeliveryTypeId ??= _delivery.isNotEmpty ? _delivery.first.id : null;
_selectedCourierId ??= _suggestCourierIdForDelivery(_selectedDeliveryTypeId);

_fadeCtrl.forward();
return l;
}

int? _suggestCourierIdForDelivery(int? dtId) {
if (dtId == null) return _couriers.isEmpty ? null : _couriers.first.id;
final allowedCourierIds = _options
    .where((o) => o.deliveryTypeId == dtId)
    .map((o) => o.courierCompanyId)
    .toSet();
if (allowedCourierIds.isEmpty) {
return _couriers.isEmpty ? null : _couriers.first.id;
}
for (final c in _couriers) {
if (allowedCourierIds.contains(c.id)) return c.id;
}
return _couriers.isEmpty ? null : _couriers.first.id;
}

@override
void dispose() {
_fadeCtrl.dispose();
_otherDetailsCtrl.dispose();
super.dispose();
}


// Add these color getters inside _FilterPageState.

Color get _primary => const Color(0xFF02C484);
Color get _background => const Color(0xFFF5FBF8);
Color get _cardBg => Colors.white;
Color get _selectedBg => const Color(0xFFE5F8F0);
Color get _border => const Color(0xFFDCEDE5);
Color get _textPrimary => const Color(0xFF02754F);
Color get _textSecondary => const Color(0xFF71877D);
Color get _accent => const Color(0xFF02C484);

// Replace your existing build() method with this version.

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
builder: (context, snapshot) {
if (snapshot.connectionState == ConnectionState.waiting) {
return _buildLoadingState();
}

if (snapshot.hasError) {
return _buildErrorState(snapshot.error.toString());
}

return FadeTransition(
opacity: _fadeAnimation,
child: Column(
children: [
Expanded(
child: ListView(
padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
children: [
_buildHeroHeader(),
const SizedBox(height: 25),

_buildSectionHeading(
'حجم الشحنة',
'اختر الحجم المناسب لطردك',
Icons.inventory_2_outlined,
),
const SizedBox(height: 14),
_buildSizesRow(),
const SizedBox(height: 27),

_buildSectionHeading(
'عدد الشحنات',
'كم طرداً تريد إرساله؟',
Icons.widgets_outlined,
),
const SizedBox(height: 14),
_buildCountStepper(),
const SizedBox(height: 27),

_buildSectionHeading(
'محتوى الشحنة',
'حدد نوع المحتويات',
Icons.category_outlined,
),
const SizedBox(height: 14),
_buildContentChips(),

if (_showOtherTextField()) ...[
const SizedBox(height: 14),
_buildOtherTextField(),
],

const SizedBox(height: 27),

_buildSectionHeading(
'نوع التوصيل',
'اختر طريقة استلام وتسليم الشحنة',
Icons.local_shipping_outlined,
),
const SizedBox(height: 14),
_buildDeliveryOptions(),
const SizedBox(height: 27),

_buildSectionHeading(
'شركة التوصيل',
'اختر شركة أو قارن الخيارات المتاحة',
Icons.business_outlined,
),
const SizedBox(height: 14),
_buildCouriersList(),
],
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

// New header for the filter screen.

Widget _buildHeroHeader() {
return Container(
width: double.infinity,
padding: const EdgeInsets.all(21),
decoration: BoxDecoration(
gradient: const LinearGradient(
colors: [
Color(0xFF02754F),
Color(0xFF02C484),
],
begin: Alignment.topRight,
end: Alignment.bottomLeft,
),
borderRadius: BorderRadius.circular(24),
),
child: Row(
children: [
Expanded(
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
const Text(
'قاصد · خصص شحنتك',
style: TextStyle(
color: Colors.white,
fontSize: 21,
fontWeight: FontWeight.w800,
),
),
const SizedBox(height: 8),
Text(
'اختر الحجم والمحتوى وطريقة التوصيل المناسبة لك.',
style: TextStyle(
color: Colors.white.withValues(alpha: 0.82),
fontSize: 12,
height: 1.7,
),
),
],
),
),
const SizedBox(width: 12),
Container(
width: 58,
height: 58,
decoration: BoxDecoration(
color: Colors.white.withValues(alpha: 0.12),
borderRadius: BorderRadius.circular(18),
),
child: const Icon(
Icons.tune_rounded,
color: Color(0xFFB9F5DD),
size: 30,
),
),
],
),
);
}

// New reusable section heading.

Widget _buildSectionHeading(
String title,
String subtitle,
IconData icon,
) {
return Row(
children: [
Container(
width: 43,
height: 43,
decoration: BoxDecoration(
color: Colors.white,
borderRadius: BorderRadius.circular(14),
border: Border.all(color: _border),
),
child: Icon(icon, color: _accent, size: 22),
),
const SizedBox(width: 12),
Expanded(
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text(
title,
style: TextStyle(
fontSize: 16,
fontWeight: FontWeight.w800,
color: _textPrimary,
),
),
const SizedBox(height: 4),
Text(
subtitle,
style: TextStyle(
fontSize: 11,
color: _textSecondary,
),
),
],
),
),
],
);
}

// Replace _buildAppBar().

PreferredSizeWidget _buildAppBar() {
return AppBar(
backgroundColor: _background,
surfaceTintColor: Colors.transparent,
elevation: 0,
centerTitle: true,
leading: IconButton(
onPressed: () => Navigator.of(context).maybePop(),
icon: const Icon(
Icons.arrow_forward_rounded,
color: Color(0xFF02754F),
),
),
title: const Text(
'تخصيص الشحنة',
style: TextStyle(
color: Color(0xFF02754F),
fontSize: 18,
fontWeight: FontWeight.w800,
),
),
actions: [
TextButton(
onPressed: _resetFilters,
child: const Text(
'إعادة تعيين',
style: TextStyle(
color: Color(0xFF02C484),
fontSize: 12,
fontWeight: FontWeight.w700,
),
),
),
const SizedBox(width: 8),
],
);
}

// Replace _buildCountStepper().

Widget _buildCountStepper() {
return Container(
padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
decoration: BoxDecoration(
color: _cardBg,
borderRadius: BorderRadius.circular(20),
border: Border.all(color: _border),
),
child: Row(
children: [
Container(
width: 45,
height: 45,
decoration: BoxDecoration(
color: _selectedBg,
borderRadius: BorderRadius.circular(14),
),
child: const Icon(
Icons.inventory_2_outlined,
color: Color(0xFF02C484),
),
),
const SizedBox(width: 12),
Expanded(
child: Column(
crossAxisAlignment: CrossAxisAlignment.start,
children: [
Text(
'عدد الطرود',
style: TextStyle(
color: _textPrimary,
fontSize: 14,
fontWeight: FontWeight.w700,
),
),
const SizedBox(height: 4),
Text(
'$_count ${_count == 1 ? 'طرد' : 'طرود'}',
style: TextStyle(
color: _textSecondary,
fontSize: 12,
),
),
],
),
),
_buildStepperButton(
icon: Icons.remove_rounded,
onTap: () {
if (_count > 1) {
_updateAndSave(() => _count--);
}
},
enabled: _count > 1,
),
const SizedBox(width: 13),
Text(
'$_count',
style: TextStyle(
fontSize: 20,
fontWeight: FontWeight.w800,
color: _textPrimary,
),
),
const SizedBox(width: 13),
_buildStepperButton(
icon: Icons.add_rounded,
onTap: () => _updateAndSave(() => _count++),
enabled: true,
),
],
),
);
}

// Replace _buildStepperButton().

Widget _buildStepperButton({
required IconData icon,
required VoidCallback onTap,
required bool enabled,
}) {
return Material(
color: enabled ? _primary : _border,
borderRadius: BorderRadius.circular(12),
child: InkWell(
onTap: enabled ? onTap : null,
borderRadius: BorderRadius.circular(12),
child: SizedBox(
width: 38,
height: 38,
child: Icon(icon, size: 19, color: Colors.white),
),
),
);
}

// Replace _buildBottomBar().

Widget _buildBottomBar() {
return Container(
padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
decoration: BoxDecoration(
color: Colors.white,
border: Border(top: BorderSide(color: _border)),
boxShadow: [
BoxShadow(
color: const Color(0xFF02754F).withValues(alpha: 0.05),
blurRadius: 18,
offset: const Offset(0, -5),
),
],
),
child: SafeArea(
top: false,
child: Column(
mainAxisSize: MainAxisSize.min,
children: [
Row(
children: [
const Icon(
Icons.verified_user_outlined,
size: 17,
color: Color(0xFF02C484),
),
const SizedBox(width: 7),
Expanded(
child: Text(
'يمكنك تعديل خيارات الشحنة قبل المتابعة',
style: TextStyle(
fontSize: 11,
color: _textSecondary,
),
),
),
],
),
const SizedBox(height: 12),
SizedBox(
width: double.infinity,
height: 54,
child: ElevatedButton(
onPressed: () async {
await _saveDefaults();
if (!mounted) return;
Navigator.of(context).pop(true);
},
style: ElevatedButton.styleFrom(
backgroundColor: _primary,
foregroundColor: Colors.white,
elevation: 0,
shape: RoundedRectangleBorder(
borderRadius: BorderRadius.circular(17),
),
),
child: const Row(
mainAxisAlignment: MainAxisAlignment.center,
children: [
Text(
'تطبيق الخيارات والمتابعة',
style: TextStyle(
fontSize: 15,
fontWeight: FontWeight.w800,
),
),
SizedBox(width: 10),
Icon(Icons.arrow_back_rounded, size: 20),
],
),
),
),
],
),
),
);
}

Widget _buildLoadingState() {
return Center(
child: Column(
mainAxisSize: MainAxisSize.min,
children: [
CircularProgressIndicator(color: _primary, strokeWidth: 3),
const SizedBox(height: 16),
Text(
'جاري التحميل...',
style: TextStyle(color: _textSecondary, fontSize: 14),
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
const Text(
'تعذر تحميل البيانات',
style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
),
const SizedBox(height: 8),
Text(
error,
textAlign: TextAlign.center,
style: const TextStyle(color: Colors.red, fontSize: 13),
),
const SizedBox(height: 24),
ElevatedButton(
onPressed: () => setState(() => _future = _load()),
style: ElevatedButton.styleFrom(
backgroundColor: _primary,
foregroundColor: Colors.white,
padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
shape: RoundedRectangleBorder(
borderRadius: BorderRadius.circular(12),
),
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
return Text(
title,
style: TextStyle(
fontSize: 16,
fontWeight: FontWeight.w600,
color: _textPrimary,
),
);
}

// ========== PACKAGE SIZE ==========
Widget _buildSizesRow() {
return SingleChildScrollView(
scrollDirection: Axis.horizontal,
child: Row(
children: _sizes.asMap().entries.map((entry) {
final index = entry.key;
final size = entry.value;
return Padding(
padding: EdgeInsetsDirectional.only(end: index < _sizes.length - 1 ? 12 : 0),
child: _buildSizeCard(size),
);
}).toList(),
),
);
}

Widget _buildSizeCard(PackageSize s) {
final selected = _selectedSizeId == s.id;
final hint = _formatSizeHint(s.minKg, s.maxKg);
final asset = _iconForSizeCode(s.code);

double w = 20, h = 20;
if (s.code.toUpperCase() == 'S') { w = 16; h = 16; }
if (s.code.toUpperCase() == 'M') { w = 22; h = 22; }
if (s.code.toUpperCase() == 'L') { w = 28; h = 28; }
if (s.code.toUpperCase() == 'XL') { w = 34; h = 34; }

return GestureDetector(
onTap: () => _updateAndSave(() => _selectedSizeId = s.id),
child: AnimatedContainer(
duration: const Duration(milliseconds: 200),
width: 100,
padding: const EdgeInsets.all(16),
decoration: BoxDecoration(
color: selected ? _selectedBg : _cardBg,
borderRadius: BorderRadius.circular(12),
border: Border.all(
color: selected ? _primary : _border,
width: selected ? 2 : 1,
),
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
child: Image.asset(asset, width: w, height: h),
),
const SizedBox(height: 10),
Text(
s.nameAr,
style: TextStyle(
fontSize: 14,
fontWeight: FontWeight.w600,
color: selected ? _primary : _textPrimary,
),
),
const SizedBox(height: 4),
Text(
hint,
textAlign: TextAlign.center,
style: TextStyle(
fontSize: 10,
color: _textSecondary,
),
),
],
),
),
);
}

String _formatSizeHint(double? min, double? max) {
String f(double v) => v.toStringAsFixed(v.truncateToDouble() == v ? 0 : 1);
if (min != null && max != null) return '${f(min)}-${f(max)} كجم';
if (min != null) return '${f(min)}+ كجم';
if (max != null) return 'حتى ${f(max)} كجم';
return '';
}

String? _iconForSizeCode(String code) {
switch (code.toUpperCase()) {
case 'S': return 'assets/images/s.png';
case 'M': return 'assets/images/mid.png';
case 'L': return 'assets/images/l.png';
case 'XL': return 'assets/images/xl.png';
default: return null;
}
}


// ========== CONTENT CHIPS ==========
Widget _buildContentChips() {
return Wrap(
spacing: 10,
runSpacing: 10,
children: _contents.map((c) => _buildContentChip(c)).toList(),
);
}

Widget _buildContentChip(ContentTypeM c) {
final selected = _selectedContentIds.contains(c.id);
final icon = _iconForContent(c.code);

return GestureDetector(
onTap: () => _updateAndSave(() {
selected
? _selectedContentIds.remove(c.id)
    : _selectedContentIds.add(c.id);
}),
child: AnimatedContainer(
duration: const Duration(milliseconds: 200),
padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
decoration: BoxDecoration(
color: selected ? _selectedBg : _cardBg,
borderRadius: BorderRadius.circular(10),
border: Border.all(
color: selected ? _primary : _border,
width: selected ? 2 : 1,
),
),
child: Row(
mainAxisSize: MainAxisSize.min,
children: [
Icon(
icon,
size: 18,
color: selected ? _primary : _textSecondary,
),
const SizedBox(width: 8),
Text(
c.nameAr,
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
border: OutlineInputBorder(
borderRadius: BorderRadius.circular(12),
borderSide: BorderSide(color: _border),
),
enabledBorder: OutlineInputBorder(
borderRadius: BorderRadius.circular(12),
borderSide: BorderSide(color: _border),
),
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
case 'DOC': return Icons.description_outlined;
case 'ELEC': return Icons.devices_other_outlined;
case 'FOOD': return Icons.fastfood_outlined;
case 'CLOTHES':
case 'CLTH': return Icons.checkroom_outlined;
case 'CHEM': return Icons.science_outlined;
case 'OTHER': default: return Icons.inventory_outlined;
}
}

// ========== DELIVERY OPTIONS ==========
Widget _buildDeliveryOptions() {
return SingleChildScrollView(
scrollDirection: Axis.horizontal,
child: Row(
children: [
..._delivery.asMap().entries.map((entry) {
final index = entry.key;
final deliveryType = entry.value;
return Padding(
padding: EdgeInsetsDirectional.only(
end: index < _delivery.length - 1 ? 12 : 0,
),
child: _buildDeliveryCard(deliveryType),
);
}).toList(),
],
),
);
}

Widget _buildDeliveryCard(DeliveryTypeM d) {
final selected = _selectedDeliveryTypeId == d.id && !_allDeliveryTypesSelected;

return GestureDetector(
onTap: () => _updateAndSave(() {
_selectedDeliveryTypeId = d.id;
_allDeliveryTypesSelected = false; // deselect all
_selectedCourierId = _suggestCourierIdForDelivery(d.id);
}),
child: AnimatedContainer(
duration: const Duration(milliseconds: 200),
width: 140,
padding: const EdgeInsets.all(14),
decoration: BoxDecoration(
color: selected ? _selectedBg : _cardBg,
borderRadius: BorderRadius.circular(12),
border: Border.all(
color: selected ? _primary : _border,
width: selected ? 2 : 1,
),
),
child: Column(
mainAxisSize: MainAxisSize.min,
children: [
Row(
mainAxisAlignment: MainAxisAlignment.center,
children: [
Icon(
_iconForPlace(d.fromKind),
size: 20,
color: selected ? _primary : _textSecondary,
),
const SizedBox(width: 6),
const Icon(Icons.arrow_forward, size: 16, color: Colors.grey),
const SizedBox(width: 6),
Icon(
_iconForPlace(d.toKind),
size: 20,
color: selected ? _primary : _textSecondary,
),
],
),
const SizedBox(height: 8),
Text(
d.nameAr,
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
case 'home': return Icons.home_filled;
case 'office': return Icons.apartment;
default: return Icons.location_on;
}
}

// ========== COURIERS LIST ==========
Widget _buildCouriersList() {
final allowed = _allowedCouriersForDelivery(_selectedDeliveryTypeId);
final list = allowed.isEmpty
? _couriers
    : _couriers.where((c) => allowed.contains(c.id)).toList();

// Show "All Companies" option if there are more than 2 couriers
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
final index = entry.key;
final courier = entry.value;
return Padding(
padding: EdgeInsetsDirectional.only(
end: index < list.length - 1 ? 12 : 0,
),
child: _buildCourierCard(courier),
);
}).toList(),
],
),
);
}

Widget _buildAllCouriersCard() {
final selected = _allCouriersSelected;

return GestureDetector(
onTap: () => _updateAndSave(() {
_allCouriersSelected = true;
_selectedCourierId = null; // Clear individual selection
}),
child: AnimatedContainer(
duration: const Duration(milliseconds: 200),
width: 120,
padding: const EdgeInsets.all(14),
decoration: BoxDecoration(
color: selected ? _selectedBg : _cardBg,
borderRadius: BorderRadius.circular(12),
border: Border.all(
color: selected ? _primary : _border,
width: selected ? 2 : 1,
),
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
child: Icon(
Icons.business_center,
size: 26,
color: selected ? _primary : _textSecondary,
),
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

Set<int> _allowedCouriersForDelivery(int? dtId) {
if (dtId == null) return {};
return _options
    .where((o) => o.deliveryTypeId == dtId)
    .map((o) => o.courierCompanyId)
    .toSet();
}

Widget _buildCourierCard(CourierCompany c) {
final selected = _selectedCourierId == c.id && !_allCouriersSelected;

return GestureDetector(
onTap: () => _updateAndSave(() {
_selectedCourierId = c.id;
_allCouriersSelected = false; // Deselect "all companies"
}),
child: AnimatedContainer(
duration: const Duration(milliseconds: 200),
width: 120,
padding: const EdgeInsets.all(14),
decoration: BoxDecoration(
color: selected ? _selectedBg : _cardBg,
borderRadius: BorderRadius.circular(12),
border: Border.all(
color: selected ? _primary : _border,
width: selected ? 2 : 1,
),
),
child: Column(
mainAxisSize: MainAxisSize.min,
children: [
Container(
width: 50,
height: 50,
decoration: BoxDecoration(
color: _background,
shape: BoxShape.circle,
),
child: c.logoUrl != null && c.logoUrl!.isNotEmpty
? ClipOval(
child: Image.network(
c.logoUrl!,
width: 50,
height: 50,
fit: BoxFit.cover,
errorBuilder: (_, __, ___) => Center(
child: Text(
_initials(c.nameAr),
style: TextStyle(
fontWeight: FontWeight.w600,
fontSize: 14,
color: _primary,
),
),
),
),
)
    : Center(
child: Text(
_initials(c.nameAr),
style: TextStyle(
fontWeight: FontWeight.w600,
fontSize: 14,
color: _primary,
),
),
),
),
const SizedBox(height: 10),
Text(
c.nameAr,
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

String _initials(String s) {
final parts = s.trim().split(RegExp(r'\s+'));
final a = parts.isNotEmpty ? parts.first.characters.first : '';
final b = parts.length > 1 ? parts.last.characters.first : '';
return (a + b).toUpperCase();
}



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
}
}