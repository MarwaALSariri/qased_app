import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qased_app/api_client.dart';
import 'package:qased_app/flitter/delivery_type.dart';
import 'package:qased_app/models/lookups.dart' as lk;

class ContentType extends StatefulWidget {
  const ContentType({Key? key}) : super(key: key);

  @override
  State<ContentType> createState() => _ContentTypeState();
}

class _ContentTypeState extends State<ContentType> {
  Future<_VM>? _future;
  final Set<int> _selectedIds = {};
  final _otherDetailsCtrl = TextEditingController();

  // theme
  static const _primary = Color(0xFF0B7285);
  static const _chipBg = Color(0xFFF1F3F1);
  static const _border = Color(0xFFDCE1DD);

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_VM> _load() async {
    final prefs = await SharedPreferences.getInstance();

    // 1) Load lookups
    final lookups = await api.getLookups();
    final contents = lookups.contents;

    // 2) Restore previous selections (content)
    final savedIds = prefs.getStringList('content_ids')?.map(int.parse).toSet() ?? {};
    if (savedIds.isNotEmpty) {
      _selectedIds.addAll(savedIds);
    } else if (contents.isNotEmpty) {
      // default to "Other" if exists
      final other = contents.firstWhere(
            (c) => c.code.toUpperCase() == 'OTHER' || c.nameAr.trim() == 'أخرى',
        orElse: () => contents.first,
      );
      _selectedIds.add(other.id);
    }
    _otherDetailsCtrl.text = prefs.getString('content_other') ?? '';

    // 3) Pickup & Destination + size & count (from route args; fallback to prefs)
    // NOTE: we cannot access ModalRoute here, so we fallback to prefs first,
    // then we’ll re-read args inside build to override display only.
    final pickupLabel = prefs.getString('pickup_label') ?? '';
    final destLabel   = prefs.getString('destination_label') ?? '';
    final sizeLabel   = prefs.getString('package_size_label') ?? ''; // saved by PackageSize page
    final sizeCode    = prefs.getString('package_size_code') ?? '';
    final sizeId      = prefs.getInt('package_size_id');
    final count       = prefs.getInt('package_count') ?? 1;

    return _VM(
      contents: contents,
      pickupLabel: pickupLabel,
      destinationLabel: destLabel,
      sizeLabel: sizeLabel,
      sizeCode: sizeCode,
      sizeId: sizeId,
      count: count,
    );
  }

  Future<void> _saveSelection() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'content_ids',
      _selectedIds.map((e) => e.toString()).toList(),
    );
    if (_showOtherField()) {
      await prefs.setString('content_other', _otherDetailsCtrl.text.trim());
    } else {
      await prefs.remove('content_other');
    }
  }

  bool _showOtherField() {
    final vm = (_future == null) ? null : null;
    // check by code/name
    // we’ll fetch list from snapshot in build, so here just a simple guard; real check done in build.
    return false;
  }

  bool _showOtherFieldWithList(List<lk.ContentTypeM> contents) {
    for (final c in contents) {
      if (_selectedIds.contains(c.id) &&
          (c.code.toUpperCase() == 'OTHER' || c.nameAr.trim() == 'أخرى')) {
        return true;
      }
    }
    return false;
  }

  IconData _iconForCode(String code) {
    switch (code.toUpperCase()) {
      case 'DOC':  return Icons.description;
      case 'ELEC': return Icons.devices_other;
      case 'FOOD': return Icons.fastfood;
      case 'CHEM': return Icons.science;
      default:     return Icons.all_inbox;
    }
  }

  Color _colorForCode(String code) {
    switch (code.toUpperCase()) {
      case 'DOC':  return Colors.indigo;
      case 'ELEC': return Color(0xFF0B7285);
      case 'FOOD': return Colors.orange;
      case 'CHEM': return Colors.purple;
      default:     return Colors.grey;
    }
  }

  @override
  void dispose() {
    _otherDetailsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Try to override pickup/destination/size/count with fresh route args when available
    final args = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final pickupArg = args?['pickup'] as Map<String, dynamic>?;
    final destArg   = args?['destination'] as Map<String, dynamic>?;
    final sizeLabelArg = args?['size_label'] as String?;
    final countArg  = args?['count'] as int?;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          elevation: 0.5,
          backgroundColor: Colors.white,
          centerTitle: true,
          title: const Text('محتوى الشحنة',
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
              // display values (route args override prefs-loaded)
              final pickupLabel = pickupArg?['label'] as String? ?? vm.pickupLabel;
              final destLabel   = destArg?['label']   as String? ?? vm.destinationLabel;
              final sizeLabel   = sizeLabelArg ?? vm.sizeLabel;
              final count       = countArg ?? vm.count;

              final showOther = _showOtherFieldWithList(vm.contents);

              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                children: [
                  // ---- Previous selections summary: Pickup / Destination / Size+Count ----
                  Row(
                    children: [
                      Expanded(child: _routeChip(icon: Icons.my_location, label: pickupLabel.isEmpty ? 'نقطة الانطلاق' : pickupLabel)),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: Colors.black45),
                      const SizedBox(width: 8),
                      Expanded(child: _routeChip(icon: Icons.flag_outlined, label: destLabel.isEmpty ? 'الوجهة' : destLabel)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _infoChip(icon: Icons.inventory_2_outlined, label: sizeLabel.isEmpty ? 'حجم الطرد' : sizeLabel)),
                      const SizedBox(width: 8),
                      Expanded(child: _infoChip(icon: Icons.confirmation_number_outlined, label: 'العدد: $count')),
                    ],
                  ),

                  const SizedBox(height: 20),
                  const Text(
                    'اختر نوع المحتوى الذي ترغب في شحنه',
                    textAlign: TextAlign.right,
                    style: TextStyle(color: Colors.black54, fontSize: 13),
                  ),
                  const SizedBox(height: 12),

                  // ---- Content grid ----
                  _contentGrid(vm.contents),

                  if (showOther) ...[
                    const SizedBox(height: 16),
                    TextField(
                      controller: _otherDetailsCtrl,
                      decoration: InputDecoration(
                        labelText: 'تفاصيل الشحنة الأخرى',
                        hintText: 'اكتب نوع الشحنة هنا...',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      maxLines: 2,
                    ),
                  ],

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
                      onPressed: () async {
                        // persist content selection
                        await _saveSelection();

                        final selectedContent = vm.contents
                            .where((c) => _selectedIds.contains(c.id))
                            .map((c) => {
                          'id': c.id,
                          'code': c.code,
                          'name_ar': c.nameAr,
                          'name_en': c.nameEn,
                          'is_fragile': c.isFragile,
                          'requires_permit': c.requiresPermit,
                        })
                            .toList();

                        final bundle = {
                          // bring forward previous bundle (if present)
                          'pickup': pickupArg,
                          'destination': destArg,
                          'size_id': vm.sizeId,
                          'size_code': vm.sizeCode,
                          'size_label': sizeLabel,
                          'count': count,
                          // current screen data
                          'selected_content': selectedContent,
                          'other_details':
                          showOther ? _otherDetailsCtrl.text.trim() : null,
                        };

                        if (!mounted) return;
                        // TODO: replace with next page navigation (e.g., DeliveryType / Courier)
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (_) => const DeliveryType(),
                            settings: RouteSettings(arguments: bundle),
                          ),
                        );
                        // showModalBottomSheet(
                        //   context: context,
                        //   shape: const RoundedRectangleBorder(
                        //     borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                        //   ),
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

  // ---------- UI bits ----------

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

  Widget _contentGrid(List<lk.ContentTypeM> contents) {
    return LayoutBuilder(builder: (context, constraints) {
      const cardW = 140.0;
      const gap = 10.0;
      final maxAcross = ((constraints.maxWidth + gap) / (cardW + gap)).floor();
      if (maxAcross >= 4) {
        return GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
          childAspectRatio: cardW / 150,
          children: contents.map((c) => _contentTile(c)).toList(),
        );
      }
      return SizedBox(
        height: 150,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: contents.length,
          separatorBuilder: (_, __) => const SizedBox(width: gap),
          itemBuilder: (_, i) => _contentTile(contents[i]),
        ),
      );
    });
  }

  Widget _contentTile(lk.ContentTypeM c) {
    final selected = _selectedIds.contains(c.id);
    final icon = _iconForCode(c.code);
    final color = _colorForCode(c.code);

    return SizedBox(
      width: 110,
      child: InkWell(
        onTap: () => setState(() {
          selected ? _selectedIds.remove(c.id) : _selectedIds.add(c.id);
        }),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? _chipBg : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? _primary.withOpacity(.25) : _border),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 30, color: selected ? _primary : color),
              const SizedBox(height: 8),
              Text(
                c.nameAr,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: Colors.black87),
              ),
              const SizedBox(height: 4),

              if (c.isFragile || c.requiresPermit)
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 4,
                  runSpacing: 2,
                  children: [
                    if (c.isFragile) _miniBadge('قابل للكسر', Colors.orange.shade100, Colors.orange),
                    if (c.requiresPermit) _miniBadge('يتطلب تصريح', Colors.red.shade100, Colors.red),
                  ],
                ),

              const SizedBox(height: 6),
              Icon(selected ? Icons.check_box : Icons.check_box_outline_blank, size: 20, color: selected ? _primary : Colors.black26),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniBadge(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 9, color: fg, fontWeight: FontWeight.w600)),
    );
  }
}

// ---- view model (for FutureBuilder payload) ----
class _VM {
  final List<lk.ContentTypeM> contents;
  final String pickupLabel;
  final String destinationLabel;
  final String sizeLabel;
  final String sizeCode;
  final int? sizeId;
  final int count;

  _VM({
    required this.contents,
    required this.pickupLabel,
    required this.destinationLabel,
    required this.sizeLabel,
    required this.sizeCode,
    required this.sizeId,
    required this.count,
  });
}