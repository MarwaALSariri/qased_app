import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qased_app/api_client.dart';
import 'package:qased_app/delivery_offers_page.dart';
import 'package:qased_app/models/lookups.dart' as lk;

// Synthetic "All couriers" option id
const int kAllCouriersId = -1;

class CourierCompanyPage extends StatefulWidget {
  const CourierCompanyPage({Key? key}) : super(key: key);

  @override
  State<CourierCompanyPage> createState() => _CourierCompanyPageState();
}

class _CourierCompanyPageState extends State<CourierCompanyPage> {
  Future<_VM>? _future;
  int? _selectedCourierId;

  // theme
  static const _primary = Color(0xFF0B7285);
  static const _chipBg   = Color(0xFFF1F3F1);
  static const _border   = Color(0xFFDCE1DD);

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_VM> _load() async {
    final prefs = await SharedPreferences.getInstance();

    // 1) Load lookups
    final lookups = await api.getLookups();
    final couriers = lookups.couriers;
    final deliveryTypes = lookups.deliveryTypes;
    final options = lookups.options; // DeliveryOption rows that map delivery_type_id <-> courier_company_id

    // 2) Restore upstream selections
    final pickupLabel = prefs.getString('pickup_label') ?? '';
    final destLabel   = prefs.getString('destination_label') ?? '';
    final sizeLabel   = prefs.getString('package_size_label') ?? '';
    final sizeCode    = prefs.getString('package_size_code') ?? '';
    final sizeId      = prefs.getInt('package_size_id');
    final count       = prefs.getInt('package_count') ?? 1;

    // Content
    final savedContentIds = prefs.getStringList('content_ids')?.map(int.parse).toSet() ?? {};
    final contentOther    = prefs.getString('content_other') ?? '';
    final contentMap = { for (final c in lookups.contents) c.id : c };
    final contentNames = savedContentIds.where(contentMap.containsKey).map((id) => contentMap[id]!.nameAr).toList();

    // Delivery type (required to filter couriers)
    final deliveryTypeId   = prefs.getInt('delivery_type_id');
    final deliveryTypeCode = prefs.getString('delivery_type_code') ?? '';
    final deliveryTypeName = prefs.getString('delivery_type_label') ?? '';
    final fromKind         = prefs.getString('delivery_from_kind') ?? '';
    final toKind           = prefs.getString('delivery_to_kind') ?? '';

    // 3) Filter allowed couriers by selected delivery type (if options exist)
    Set<int> allowedCourierIds = {};
    if (deliveryTypeId != null) {
      allowedCourierIds = options
          .where((o) => o.deliveryTypeId == deliveryTypeId)
          .map((o) => o.courierCompanyId)
          .toSet();
    }
    final filteredCouriers = allowedCourierIds.isEmpty
        ? couriers
        : couriers.where((c) => allowedCourierIds.contains(c.id)).toList();

    // 👇 Prepend "All" synthetic option
    final allOption = lk.CourierCompany(
      id: kAllCouriersId,
      code: 'ALL',
      nameAr: 'الكل',
      nameEn: 'All',
      logoUrl: null,
    );
    final withAll = [allOption, ...filteredCouriers];

    // 4) Restore previously selected courier if any; else pick "All"
    final savedId = prefs.getInt('courier_company_id');
    _selectedCourierId = savedId ?? kAllCouriersId;

    return _VM(
      couriers: withAll,                  // use list with "All"
      allCouriers: [allOption, ...couriers],
      hasFilter: allowedCourierIds.isNotEmpty,
      pickupLabel: pickupLabel,
      destinationLabel: destLabel,
      sizeLabel: sizeLabel,
      sizeCode: sizeCode,
      sizeId: sizeId,
      count: count,
      contentNames: contentNames,
      otherDetails: contentOther,
      deliveryTypeId: deliveryTypeId,
      deliveryTypeCode: deliveryTypeCode,
      deliveryTypeName: deliveryTypeName,
      fromKind: fromKind,
      toKind: toKind,
      deliveryTypes: deliveryTypes,
    );
  }

  Future<void> _saveSelection(lk.CourierCompany c) async {
    final prefs = await SharedPreferences.getInstance();
    if (c.id == kAllCouriersId) {
      // Clear specific courier, keep label for display
      await prefs.remove('courier_company_id');
      await prefs.remove('courier_company_code');
      await prefs.setString('courier_company_label', 'الكل');
      await prefs.remove('courier_company_logo');
      return;
    }
    await prefs.setInt('courier_company_id', c.id);
    await prefs.setString('courier_company_code', c.code);
    await prefs.setString('courier_company_label', c.nameAr);
    if ((c.logoUrl ?? '').isNotEmpty) {
      await prefs.setString('courier_company_logo', c.logoUrl!);
    } else {
      await prefs.remove('courier_company_logo');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Route args (override display if provided)
    final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final pickupArg = args?['pickup'] as Map<String, dynamic>?;
    final destArg   = args?['destination'] as Map<String, dynamic>?;
    final sizeLabelArg = args?['size_label'] as String?;
    final countArg     = args?['count'] as int?;
    final contentArg   = args?['selected_content'] as List<Map<String, dynamic>>?;
    final otherArg     = args?['other_details'] as String?;
    final dtNameArg    = args?['delivery_type_label'] as String?;
    final fromKindArg  = args?['from_kind'] as String?;
    final toKindArg    = args?['to_kind'] as String?;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          elevation: 0.5,
          backgroundColor: Colors.white,
          centerTitle: true,
          title: const Text('شركة التوصيل',
              style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w700)),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        backgroundColor: Colors.white,
        body: SafeArea(
          child: FutureBuilder<_VM>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(strokeWidth: 2));
              }
              if (snap.hasError || !snap.hasData) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('تعذر تحميل البيانات'),
                      const SizedBox(height: 8),
                      Text('${snap.error}', textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 8),
                      ElevatedButton(
                        onPressed: () => setState(() => _future = _load()),
                        child: const Text('إعادة المحاولة'),
                      ),
                    ]),
                  ),
                );
              }

              final vm = snap.data!;
              // Display values (args > prefs)
              final pickupLabel = pickupArg?['label'] as String? ?? vm.pickupLabel;
              final destLabel   = destArg?['label']   as String? ?? vm.destinationLabel;
              final sizeLabel   = sizeLabelArg ?? vm.sizeLabel;
              final count       = countArg ?? vm.count;
              final dtName      = dtNameArg ?? vm.deliveryTypeName;
              final fromKind    = (fromKindArg ?? vm.fromKind).toLowerCase();
              final toKind      = (toKindArg ?? vm.toKind).toLowerCase();

              // Content summary (args > prefs)
              final contentNames = (contentArg != null && contentArg.isNotEmpty)
                  ? contentArg.map((e) => (e['name_ar'] ?? e['code'] ?? '').toString()).toList()
                  : vm.contentNames;
              final otherDetails = (otherArg != null && otherArg.trim().isNotEmpty)
                  ? otherArg
                  : (vm.otherDetails ?? '');

              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                children: [
                  // Previous selections header
                  Row(
                    children: [
                      Expanded(child: _routeChip(icon: Icons.my_location, label: pickupLabel.isEmpty ? 'نقطة الانطلاق' : pickupLabel)),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: Colors.black45),
                      const SizedBox(width: 8),
                      Expanded(child: _routeChip(icon: Icons.flag_outlined, label: destLabel.isEmpty ? 'الوجهة' : destLabel)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _infoChip(icon: Icons.inventory_2_outlined, label: sizeLabel.isEmpty ? 'حجم الطرد' : sizeLabel)),
                      const SizedBox(width: 8),
                      Expanded(child: _infoChip(icon: Icons.confirmation_number_outlined, label: 'العدد: $count')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _infoChip(
                    icon: Icons.alt_route,
                    label: dtName.isEmpty ? 'نوع التوصيل' : dtName,
                  ),
                  if (contentNames.isNotEmpty || otherDetails.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _contentSummary(contentNames: contentNames, other: otherDetails),
                  ],

                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Text('اختر شركة التوصيل', style: TextStyle(color: Colors.black54, fontSize: 13)),
                      if (vm.hasFilter) const Text(' (مطابقة لنوع التوصيل)', style: TextStyle(color: Colors.black38, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Horizontal row like your Filter page
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: vm.couriers.map((c) {
                        final selected = _selectedCourierId == c.id;
                        return Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: _courierCard(c, selected: selected, onTap: () {
                            setState(() => _selectedCourierId = c.id);
                          }),
                        );
                      }).toList(),
                    ),
                  ),

                  const SizedBox(height: 24),
                  SizedBox(
                    height: 54,
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      onPressed: _selectedCourierId == null ? null : () async {
                        final c = vm.allCouriers.firstWhere((e) => e.id == _selectedCourierId);
                        await _saveSelection(c);

                        // If "All" is selected, pass null courier so offers show all
                        final selectedCourierIdForOffers = (c.id == kAllCouriersId) ? null : c.id;

                        if (!mounted) return;
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const DeliveryOffersPage(),
                            settings: RouteSettings(arguments: {
                              'pickup': args?['pickup'],             // {lat, lng, label}
                              'destination': args?['destination'],   // {lat, lng, label}
                              'delivery_type_id': vm.deliveryTypeId, // filter by delivery type
                              'courier_company_id': selectedCourierIdForOffers, // null = ALL
                              // optional labels
                              'delivery_type_label': vm.deliveryTypeName,
                              'courier_company_label': (c.id == kAllCouriersId) ? 'الكل' : c.nameAr,
                            }),
                          ),
                        );
                      },
                      child: const Text('متابعة',
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  // ---- UI parts ----

  Widget _courierCard(lk.CourierCompany c, {required bool selected, required VoidCallback onTap}) {
    final isAll = c.id == kAllCouriersId;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? _chipBg : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _primary.withOpacity(.25) : _border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: _chipBg,
              child: isAll
                  ? const Icon(Icons.all_inclusive, size: 26, color: Colors.black54)
                  : ( (c.logoUrl != null && c.logoUrl!.trim().isNotEmpty)
                  ? ClipOval(
                child: Image.network(
                  c.logoUrl!,
                  width: 45,
                  height: 45,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Text(_initials(c.nameAr), style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              )
                  : Text(_initials(c.nameAr), style: const TextStyle(fontWeight: FontWeight.bold))
              ),
            ),
            const SizedBox(height: 5),
            SizedBox(
              width: 110,
              child: Text(
                isAll ? 'الكل' : c.nameAr,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 6),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: selected ? _primary : Colors.black26),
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

  Widget _routeChip({required IconData icon, required String label}) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: _chipBg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoChip({required IconData icon, required String label}) {
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _chipBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: _primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _contentSummary({required List<String> contentNames, required String other}) {
    final chips = <Widget>[
      for (final n in contentNames)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _chipBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Text(n, style: const TextStyle(fontSize: 12)),
        ),
      if (other.trim().isNotEmpty)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _chipBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _border),
          ),
          child: Text(other, style: const TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
        ),
    ];

    if (chips.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _chipBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: chips,
      ),
    );
  }
}

// View model payload
class _VM {
  final List<lk.CourierCompany> couriers;     // filtered + "All"
  final List<lk.CourierCompany> allCouriers;  // full + "All"
  final bool hasFilter;

  final String pickupLabel;
  final String destinationLabel;
  final String sizeLabel;
  final String sizeCode;
  final int? sizeId;
  final int count;

  final List<String> contentNames;
  final String? otherDetails;

  final int? deliveryTypeId;
  final String deliveryTypeCode;
  final String deliveryTypeName;
  final String fromKind;
  final String toKind;

  final List<lk.DeliveryTypeM> deliveryTypes;

  _VM({
    required this.couriers,
    required this.allCouriers,
    required this.hasFilter,
    required this.pickupLabel,
    required this.destinationLabel,
    required this.sizeLabel,
    required this.sizeCode,
    required this.sizeId,
    required this.count,
    required this.contentNames,
    required this.otherDetails,
    required this.deliveryTypeId,
    required this.deliveryTypeCode,
    required this.deliveryTypeName,
    required this.fromKind,
    required this.toKind,
    required this.deliveryTypes,
  });
}