import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qased_app/flitter/content_type.dart';

/// Local enum for UI only (no conflict with your models)
enum ShipmentSize { s, m, l, xl }

class PackageSize extends StatefulWidget {
  const PackageSize({Key? key}) : super(key: key);

  @override
  State<PackageSize> createState() => _PackageSizeState();
}

class _PackageSizeState extends State<PackageSize> {
  ShipmentSize? _selected;
  int _count = 1; // 👈 عدد القطع

  // Colors & styles
  static const _primary = Color(0xFF0B7285);
  static const _chipBg  = Color(0xFFF1F3F1);
  static const _cardBg  = Colors.white;
  static const _hint    = Colors.black54;

  // Optional: persist selection
  Future<void> _saveSelection(ShipmentSize s, int count) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('package_size_code', s.name.toUpperCase()); // S / M / L / XL
    await prefs.setInt('package_count', count);                        // عدد القطع
  }

  String _label(ShipmentSize s) {
    switch (s) {
      case ShipmentSize.s:  return 'صغير';
      case ShipmentSize.m:  return 'متوسط';
      case ShipmentSize.l:  return 'كبير';
      case ShipmentSize.xl: return 'كبير جدًا';
    }
  }

  String _hintText(ShipmentSize s) {
    switch (s) {
      case ShipmentSize.s:  return '٥ كيلو +';
      case ShipmentSize.m:  return 'من ٥–١٥ كيلو';
      case ShipmentSize.l:  return 'من ١٥–٢٥ كيلو';
      case ShipmentSize.xl: return 'أكثر من ٢٥ كيلو';
    }
  }

  String _asset(ShipmentSize s) {
    switch (s) {
      case ShipmentSize.s:  return 'assets/images/s.png';
      case ShipmentSize.m:  return 'assets/images/mid.png';
      case ShipmentSize.l:  return 'assets/images/l.png';
      case ShipmentSize.xl: return 'assets/images/xl.png';
    }
  }

  double _iconSize(ShipmentSize s) {
    switch (s) {
      case ShipmentSize.s:  return 22;
      case ShipmentSize.m:  return 28;
      case ShipmentSize.l:  return 34;
      case ShipmentSize.xl: return 40;
    }
  }

  @override
  Widget build(BuildContext context) {
    final args   = ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;
    final pickup = args?['pickup'] as Map<String, dynamic>?;
    final dest   = args?['destination'] as Map<String, dynamic>?;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          elevation: 0.5,
          backgroundColor: Colors.white,
          centerTitle: true,
          title: const Text('اختيار حجم الطرد', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w700)),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(
            children: [
              // Route chips (From → To)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(child: _routeChip(icon: Icons.my_location, label: pickup?['label'] ?? 'نقطة الانطلاق')),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: Colors.black45),
                    const SizedBox(width: 8),
                    Expanded(child: _routeChip(icon: Icons.flag_outlined, label: dest?['label'] ?? 'الوجهة')),
                  ],
                ),
              ),

              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text('اختر الحجم الأنسب لشحنتك', style: TextStyle(color: Colors.black45, fontSize: 12)),
                ),
              ),
              const SizedBox(height: 12),

              // Size cards (4-wide)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: LayoutBuilder(
                  builder: (ctx, c) {
                    final items = ShipmentSize.values.map((s) => _sizeCard(s)).toList();
                    const gap = 10.0;
                    return GridView.count(
                      crossAxisCount: 2,
                      mainAxisSpacing: gap,
                      crossAxisSpacing: gap,
                      childAspectRatio: 1 / 1.08,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      children: items,
                    );
                  },
                ),
              ),

              const SizedBox(height: 24),

              // 👇 عدد القطع
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text('عدد القطع', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: Colors.black87)),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _countStepper(),
              ),

              const Spacer(),

              // Continue button
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SizedBox(
                  height: 54,
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    onPressed: _selected == null ? null : () async {
                      await _saveSelection(_selected!, _count);

                      // Move to ContentType and pass everything forward
                      final bundle = {
                        'pickup': pickup,
                        'destination': dest,
                        'size_code': _selected!.name.toUpperCase(), // S/M/L/XL
                        'size_label': _label(_selected!),
                        'count': _count,
                      };

                      if (!mounted) return;
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => const ContentType(),
                          settings: RouteSettings(arguments: bundle),
                        ),
                      );
                    },
                    child: const Text('متابعة', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- Widgets ---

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

  Widget _sizeCard(ShipmentSize s) {
    final selected = _selected == s;
    return InkWell(
      onTap: () => setState(() => _selected = s),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? _chipBg : _cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? _primary.withOpacity(.25) : const Color(0xFFDCE1DD)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: _chipBg,
              child: Image.asset(_asset(s), width: _iconSize(s), height: _iconSize(s), fit: BoxFit.contain),
            ),
            const SizedBox(height: 8),
            Text(_label(s), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Colors.black87)),
            const SizedBox(height: 4),
            Text(_hintText(s), style: const TextStyle(fontSize: 11, color: _hint)),
            const SizedBox(height: 6),
            // Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, size: 18, color: selected ? _primary : Colors.black26),
          ],
        ),
      ),
    );
  }

  Widget _countStepper() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _chipBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCE1DD)),
      ),
      child: Row(
        children: [
          _roundIconButton(Icons.remove, onTap: () {
            if (_count > 1) setState(() => _count--);
          }),
          Expanded(
            child: Center(
              child: Text('$_count', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ),
          _roundIconButton(Icons.add, onTap: () => setState(() => _count++)),
        ],
      ),
    );
  }

  Widget _roundIconButton(IconData icon, {required VoidCallback onTap}) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Icon(icon, size: 20, color: _primary),
        ),
      ),
    );
  }
}