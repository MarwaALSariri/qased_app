import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:qased_app/location_access.dart';
import 'package:qased_app/login.dart';

class WaselOnboarding extends StatefulWidget {
  const WaselOnboarding({super.key});

  @override
  State<WaselOnboarding> createState() => _WaselOnboardingState();
}

class _WaselOnboardingState extends State<WaselOnboarding> {
  static const Color navy = Color(0xFF02754F);
  static const Color cyan = Color(0xFF5A605E);
  final PageController _controller = PageController();
  int _index = 0;
  bool _hasLocationPermission = false;
  bool _checkingPermission = true;
  bool _navigating = false;

  final List<_OnboardData> _pages = const [
    _OnboardData(
      headline: 'شحنك أسهل مع قاصد',
      body: 'اختر نقطة الاستلام والوجهة، وقارن خيارات وأسعار شركات الشحن من مكان واحد.',
      asset: 'assets/images/Layer_5.png',
      icon: Icons.inventory_2_rounded,
      label: 'شحن بكل سهولة',
    ),
    _OnboardData(
      headline: 'تابع شحنتك أينما كانت',
      body: 'تابع حالة شحنتك خطوة بخطوة، واعرف آخر التحديثات حتى وصولها.',
      asset: 'assets/images/Layer_3.png',
      icon: Icons.location_on_rounded,
      label: 'تتبع مباشر',
    ),
    _OnboardData(
      headline: 'استلام وتوصيل بثقة',
      body: 'اكتشف خيارات الشحن المناسبة لك واستمتع بتجربة واضحة من البداية حتى التسليم.',
      asset: 'assets/images/Layer_4.png',
      icon: Icons.local_shipping_rounded,
      label: 'توصيل موثوق',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _checkLocationPermission();
  }

  Future<void> _checkLocationPermission() async {
    try {
      final permission = await Geolocator.checkPermission();
      if (!mounted) return;

      _hasLocationPermission = permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
      setState(() => _checkingPermission = false);

      // Preserve the original behaviour for users who already granted access.
      if (_hasLocationPermission) _openLogin();
    } catch (_) {
      if (mounted) setState(() => _checkingPermission = false);
    }
  }

  void _openLogin() {
    if (!mounted || _navigating) return;
    _navigating = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const Login()),
    );
  }

  void _goToLocationAccess() {
    if (_navigating) return;
    if (_hasLocationPermission) {
      _openLogin();
      return;
    }

    _navigating = true;
    Navigator.of(context)
        .pushReplacement(
      MaterialPageRoute(builder: (_) => const LocationAccess()),
    )
        .then((_) => _navigating = false);
  }

  void _nextPage() {
    if (_index < _pages.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _goToLocationAccess();
    }
  }

  void _previousPage() {
    if (_index > 0) {
      _controller.previousPage(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        backgroundColor: navy,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // The slides (image + text) live INSIDE the PageView so that
            // swiping in both directions works and the text moves with the image.
            PageView.builder(
              controller: _controller,
              itemCount: _pages.length,
              onPageChanged: (index) => setState(() => _index = index),
              itemBuilder: (context, index) => _SlidePage(
                key: ValueKey(index),
                data: _pages[index],
                index: index,
                total: _pages.length,
              ),
            ),

            // Top bar only covers its own height, so it never blocks swipes.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(bottom: false, child: _buildTopBar()),
            ),

            // Bottom navigation only covers its own height.
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(top: false, child: _buildBottomNavigation()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNavigation() {
    final last = _index == _pages.length - 1;
    final first = _index == 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(_pages.length, (i) {
              final active = i == _index;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: active ? 30 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: active ? navy : Colors.white.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(20),
                ),
              );
            }),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              // Previous button (hidden on the first slide)
              AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                child: first
                    ? const SizedBox.shrink()
                    : Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: SizedBox(
                    height: 57,
                    child: OutlinedButton(
                      onPressed: _previousPage,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        foregroundColor: navy,
                        backgroundColor: Colors.white,
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: const Text(
                        'السابق',
                        style: TextStyle(
                          color: Color(0xFF02754F),
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SizedBox(
                  height: 57,
                  child: ElevatedButton(
                    onPressed: _checkingPermission ? null : _nextPage,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: navy,
                      // foregroundColor: navy,
                      disabledBackgroundColor: cyan.withOpacity(0.45),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: Text(
                      last ? 'ابدأ الآن' : 'التالي',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),

        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
      child: Row(
        children: [
          // Container(
          //   width: 46,
          //   height: 46,
          //   decoration: BoxDecoration(
          //     color: Colors.white.withOpacity(0.13),
          //     borderRadius: BorderRadius.circular(16),
          //     border: Border.all(color: Colors.white.withOpacity(0.22)),
          //   ),
          //   child: const Icon(Icons.inventory_2_rounded, color: navy, size: 26),
          // ),
          // const SizedBox(width: 11),
          // const Column(
          //   crossAxisAlignment: CrossAxisAlignment.start,
          //   children: [
          //     Text(
          //       'QASED',
          //       style: TextStyle(
          //         color: navy,
          //         fontSize: 18,
          //         fontWeight: FontWeight.w900,
          //         letterSpacing: 2.4,
          //         height: 1.1,
          //         shadows: _textShadow,
          //       ),
          //     ),
          //     SizedBox(height: 4),
          //     Text(
          //       'قاصد',
          //       style: TextStyle(
          //         color: navy,
          //         fontSize: 12,
          //         fontWeight: FontWeight.w600,
          //         shadows: _textShadow,
          //       ),
          //     ),
          //   ],
          // ),
          const Spacer(),
          TextButton(
            onPressed: _goToLocationAccess,
            style: TextButton.styleFrom(
              foregroundColor: cyan,
              backgroundColor: Colors.grey.withOpacity(0.12),
              padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 10),
              shape: const StadiumBorder(),
            ),
            child: const Text(
              'تخطي',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Soft shadow so white text stays readable on the image without a gradient layer.
const List<Shadow> _textShadow = [
  Shadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 1)),
];

/// One full slide: background image + centered text content.
class _SlidePage extends StatelessWidget {
  const _SlidePage({
    super.key,
    required this.data,
    required this.index,
    required this.total,
  });

  static const Color cyan = Color(0xFF02C484);

  final _OnboardData data;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _FullCoverSlide(data: data),
        SafeArea(
          child: Padding(
            // Leave room for the top bar and the bottom navigation overlays.
            padding: const EdgeInsets.only(top: 70, bottom: 150),
            child: Center(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: cyan.withOpacity(0.18),
                        shape: BoxShape.circle,
                        border: Border.all(color: cyan.withOpacity(0.6)),
                      ),
                      child: Icon(data.icon, color: cyan, size: 30),
                    ),
                    const SizedBox(height: 22),
                    // Container(
                    //   padding: const EdgeInsets.symmetric(
                    //     horizontal: 16,
                    //     vertical: 8,
                    //   ),
                    //   decoration: BoxDecoration(
                    //     color: cyan.withOpacity(0.18),
                    //     borderRadius: BorderRadius.circular(30),
                    //   ),
                    //   child: Text(
                    //     data.label,
                    //     style: const TextStyle(
                    //       color: Color(0xFFBDF5E3),
                    //       fontSize: 13,
                    //       fontWeight: FontWeight.w700,
                    //       shadows: _textShadow,
                    //     ),
                    //   ),
                    // ),
                    // const SizedBox(height: 22),
                    Text(
                      data.headline,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _WaselOnboardingState.navy,
                        fontSize: 29,
                        height: 1.5,
                        fontWeight: FontWeight.w900,
                        // shadows: _textShadow,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      data.body,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.grey,
                        fontSize: 15,
                        height: 1.9,
                        fontWeight: FontWeight.w400,
                        // shadows: _textShadow,
                      ),
                    ),
                    // const SizedBox(height: 20),
                    // Text(
                    //   '0${index + 1} / 0$total',
                    //   textDirection: ui.TextDirection.ltr,
                    //   style: const TextStyle(
                    //     color: Color(0xFFBDF5E3),
                    //     fontSize: 12,
                    //     fontWeight: FontWeight.w700,
                    //     letterSpacing: 1.5,
                    //     shadows: _textShadow,
                    //   ),
                    // ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _FullCoverSlide extends StatelessWidget {
  const _FullCoverSlide({required this.data});

  final _OnboardData data;

  @override
  Widget build(BuildContext context) {
    return SizedBox.expand(
      child: Image.asset(
        data.asset,
        fit: BoxFit.cover,
        alignment: Alignment.center,
        errorBuilder: (_, __, ___) => Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF02C484), Color(0xFF02754F)],
            ),
          ),
          child: Center(
            child: Icon(data.icon, color: Colors.white24, size: 110),
          ),
        ),
      ),
    );
  }
}

class _OnboardData {
  final String headline;
  final String body;
  final String asset;
  final IconData icon;
  final String label;

  const _OnboardData({
    required this.headline,
    required this.body,
    required this.asset,
    required this.icon,
    required this.label,
  });
}