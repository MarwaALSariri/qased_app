import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qased_app/api_client.dart';
import 'package:qased_app/flitter/Courier_company_page.dart';
import 'package:qased_app/models/lookups.dart' as lk;

class DeliveryType extends StatefulWidget {
  const DeliveryType({Key? key}) : super(key: key);

  @override
  State<DeliveryType> createState() => _DeliveryTypeState();
}

class _DeliveryTypeState extends State<DeliveryType> {
  Future<_VM>? _future;
  int? _selectedDeliveryTypeId;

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

    // Load lookups
    final lookups = await api.getLookups();
    final delivery = lookups.deliveryTypes;

    // Restore saved delivery type (if any)
    _selectedDeliveryTypeId = prefs.getInt('delivery_type_id') ??
        (delivery.isNotEmpty ? delivery.first.id : null);

    // Restore prior bundle (fallbacks)
    final pickupLabel = prefs.getString('pickup_label') ?? '';
    final destLabel   = prefs.getString('destination_label') ?? '';
    final sizeLabel   = prefs.getString('package_size_label') ?? '';
    final sizeCode    = prefs.getString('package_size_code') ?? '';
    final sizeId      = prefs.getInt('package_size_id');
    final count       = prefs.getInt('package_count') ?? 1;

    // Selected content summary
    final savedIds = prefs.getStringList('content_ids')?.map(int.parse).toSet() ?? {};
    final other    = prefs.getString('content_other');
    // Build a compact summary using current lookups (names in Arabic)
    final contentMap = {
      for (final c in lookups.contents) c.id: c,
    };
    final selectedNames = savedIds
        .where((id) => contentMap.containsKey(id))
        .map((id) => contentMap[id]!.nameAr)
        .toList();

    return _VM(
      deliveryTypes: delivery,
      pickupLabel: pickupLabel,
      destinationLabel: destLabel,
      sizeLabel: sizeLabel,
      sizeCode: sizeCode,
      sizeId: sizeId,
      count: count,
      selectedContentNames: selectedNames,
      otherDetails: other,
    );
  }

  Future<void> _saveSelection(int dtId, lk.DeliveryTypeM dt) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('delivery_type_id', dtId);
    await prefs.setString('delivery_type_code', dt.code);
    await prefs.setString('delivery_type_label', dt.nameAr);
    await prefs.setString('delivery_from_kind', dt.fromKind);
    await prefs.setString('delivery_to_kind', dt.toKind);
  }

  @override
  Widget build(BuildContext context) {
    // Route args (override what we render if provided)
    final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final pickupArg = args?['pickup'] as Map<String, dynamic>?;
    final destArg   = args?['destination'] as Map<String, dynamic>?;
    final sizeLabelArg = args?['size_label'] as String?;
    final countArg  = args?['count'] as int?;
    final selectedContentArg = args?['selected_content'] as List<Map<String, dynamic>>?;
    final otherDetailsArg    = args?['other_details'] as String?;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          elevation: 0.5,
          backgroundColor: Colors.white,
          centerTitle: true,
          title: const Text('نوع التوصيل',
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

              // Content summary (args > prefs)
              final contentNames = (selectedContentArg != null && selectedContentArg.isNotEmpty)
                  ? selectedContentArg.map((e) => (e['name_ar'] ?? e['code'] ?? '').toString()).toList()
                  : vm.selectedContentNames;
              final otherDetails = (otherDetailsArg != null && otherDetailsArg.trim().isNotEmpty)
                  ? otherDetailsArg
                  : (vm.otherDetails ?? '');

              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                children: [
                  // Previous selections chips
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
                  if (contentNames.isNotEmpty || otherDetails.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _contentSummary(contentNames: contentNames, other: otherDetails),
                  ],

                  const SizedBox(height: 18),
                  const Text('اختر نوع التوصيل', style: TextStyle(color: Colors.black54, fontSize: 13)),
                  const SizedBox(height: 10),

                  // Grid copied from FilterPage style (3 columns)
                  GridView.count(
                    crossAxisCount: 3,
                    childAspectRatio: 1.18,
                    physics: const NeverScrollableScrollPhysics(),
                    shrinkWrap: true,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    children: vm.deliveryTypes.map((d) {
                      final selected = _selectedDeliveryTypeId == d.id;
                      return _deliveryCard(
                        d,
                        selected: selected,
                        onTap: () => setState(() => _selectedDeliveryTypeId = d.id),
                      );
                    }).toList(),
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
                      onPressed: _selectedDeliveryTypeId == null ? null : () async {
                        final dt = vm.deliveryTypes.firstWhere((e) => e.id == _selectedDeliveryTypeId);
                        await _saveSelection(dt.id, dt);

                        final bundle = {
                          // carry forward
                          'pickup': pickupArg,
                          'destination': destArg,
                          'size_id': vm.sizeId,
                          'size_code': vm.sizeCode,
                          'size_label': sizeLabel,
                          'count': count,
                          'selected_content': selectedContentArg, // may be null; fine
                          'other_details': otherDetails.isEmpty ? null : otherDetails,

                          // current
                          'delivery_type_id': dt.id,
                          'delivery_type_code': dt.code,
                          'delivery_type_label': dt.nameAr,
                          'from_kind': dt.fromKind,
                          'to_kind': dt.toKind,
                        };

                        if (!mounted) return;
                        // TODO: navigate to the next step (e.g., choose courier)
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const CourierCompanyPage(),
                            settings: RouteSettings(arguments: bundle),
                          ),
                        );
                        // showModalBottomSheet(
                        //   context: context,
                        //   shape: const RoundedRectangleBorder(
                        //       borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
                        //   builder: (_) => Padding(
                        //     padding: const EdgeInsets.all(16),
                        //     child: Text('تم الحفظ:\n$bundle', textAlign: TextAlign.start),
                        //   ),
                        // );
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

  Widget _deliveryCard(lk.DeliveryTypeM d, {required bool selected, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? _chipBg : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _primary.withOpacity(.25) : _border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(_iconForPlace(d.fromKind), size: 22, color: selected ? _primary : Colors.lightBlue),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.black38),
              const SizedBox(width: 8),
              Icon(_iconForPlace(d.toKind), size: 22, color: selected ? _primary : const Color(0xFF10182B)),
            ]),
            const SizedBox(height: 8),
            Text(d.nameAr, maxLines: 2, overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, size: 20, color: selected ? _primary : Colors.black26),
          ],
        ),
      ),
    );
  }

  IconData _iconForPlace(String kind) {
    switch (kind.toLowerCase()) {
      case 'home':   return Icons.home_filled;
      case 'office': return Icons.apartment;
      case 'port':   return Icons.local_shipping_outlined;
      case 'shop':   return Icons.store_mall_directory;
      default:       return Icons.location_on;
    }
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
  final List<lk.DeliveryTypeM> deliveryTypes;
  final String pickupLabel;
  final String destinationLabel;
  final String sizeLabel;
  final String sizeCode;
  final int? sizeId;
  final int count;
  final List<String> selectedContentNames;
  final String? otherDetails;

  _VM({
    required this.deliveryTypes,
    required this.pickupLabel,
    required this.destinationLabel,
    required this.sizeLabel,
    required this.sizeCode,
    required this.sizeId,
    required this.count,
    required this.selectedContentNames,
    required this.otherDetails,
  });
}