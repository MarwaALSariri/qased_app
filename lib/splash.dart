
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:qased_app/home_screen.dart';
import 'wasel_on_boarding.dart';

class Splash extends StatefulWidget {
  const Splash({super.key});

  @override
  State<Splash> createState() => _SplashState();
}

class _SplashState extends State<Splash>
    with TickerProviderStateMixin {
  static const Color navy = Color(0xFF02754F);
  static const Color cyan = Color(0xFF5A605E);

  late final AnimationController _introController;
  late final AnimationController _glowController;

  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<Offset> _logoSlide;

  Timer? _navigationTimer;
  bool _isNavigating = false;

  @override
  void initState() {
    super.initState();

    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    _glowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _logoOpacity = CurvedAnimation(
      parent: _introController,
      curve: const Interval(
        0.0,
        0.75,
        curve: Curves.easeOut,
      ),
    );

    _logoScale = Tween<double>(
      begin: 0.78,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _introController,
        curve: Curves.easeOutBack,
      ),
    );

    _logoSlide = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _introController,
        curve: Curves.easeOutCubic,
      ),
    );

    _introController.forward();
    _startNavigation();
  }

  Future<void> _startNavigation() async {
    _navigationTimer = Timer(
      const Duration(seconds: 3),
      _navigateNext,
    );
  }

  /// Leaves the splash no matter what. Reading the login flag gets one short
  /// retry; if it still fails (e.g. a plugin error in a release build) the app
  /// opens onboarding instead of staying on the splash. Errors are printed so
  /// they show in `adb logcat` / `flutter logs` in release builds too.
  Future<void> _navigateNext() async {
    if (!mounted || _isNavigating) return;
    _isNavigating = true;

    var isLoggedIn = false;
    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        final prefs = await SharedPreferences.getInstance()
            .timeout(const Duration(seconds: 3));
        isLoggedIn = prefs.getBool('is_logged_in') ?? false;
        break;
      } catch (e, st) {
        // ignore: avoid_print
        print('[Splash] reading login state failed (try $attempt): $e\n$st');
        if (attempt < 2) await Future.delayed(const Duration(milliseconds: 600));
      }
    }

    if (!mounted) return;
    final Widget destination =
        isLoggedIn ? const HomeScreen() : const WaselOnboarding();

    try {
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          pageBuilder: (_, animation, secondaryAnimation) => destination,
          transitionsBuilder: (_, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
          transitionDuration: const Duration(milliseconds: 450),
        ),
      );
    } catch (e, st) {
      // ignore: avoid_print
      print('[Splash] navigation failed: $e\n$st');
      _isNavigating = false;
    }
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _introController.dispose();
    _glowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      body: SizedBox.expand(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // FULL SCREEN BACKGROUND
            Image.asset(
              'assets/images/backgroundS.jpeg',
              fit: BoxFit.cover,
              alignment: Alignment.center,
              errorBuilder: (_, __, ___) =>
              const ColoredBox(color: navy),
            ),

            // // CINEMATIC DARK OVERLAY
            // const DecoratedBox(
            //   decoration: BoxDecoration(
            //     gradient: LinearGradient(
            //       begin: Alignment.topCenter,
            //       end: Alignment.bottomCenter,
            //       colors: [
            //         Color(0x55021639),
            //         Color(0x22021639),
            //         Color(0xCC021639),
            //       ],
            //       stops: [0.0, 0.42, 1.0],
            //     ),
            //   ),
            // ),
            //
            // // SUBTLE ANIMATED LIGHT
            // Positioned(
            //   top: -100,
            //   right: -90,
            //   child: AnimatedBuilder(
            //     animation: _glowController,
            //     builder: (_, child) {
            //       return Opacity(
            //         opacity:
            //         0.10 + (_glowController.value * 0.12),
            //         child: child,
            //       );
            //     },
            //     child: Container(
            //       width: 290,
            //       height: 290,
            //       decoration: const BoxDecoration(
            //         shape: BoxShape.circle,
            //         gradient: RadialGradient(
            //           colors: [
            //             cyan,
            //             Color(0x0000C3F7),
            //           ],
            //         ),
            //       ),
            //     ),
            //   ),
            // ),
            //
            // // BRAND CONTENT
            // SafeArea(
            //   child: Center(
            //     child: FadeTransition(
            //       opacity: _logoOpacity,
            //       child: SlideTransition(
            //         position: _logoSlide,
            //         child: ScaleTransition(
            //           scale: _logoScale,
            //           child: Column(
            //             mainAxisSize: MainAxisSize.min,
            //             children: [
            //               // LOGO
            //               Container(
            //                 width: 156,
            //                 height: 156,
            //                 padding: const EdgeInsets.all(15),
            //                 decoration: BoxDecoration(
            //                   color: Colors.white.withOpacity(0.08),
            //                   borderRadius:
            //                   BorderRadius.circular(38),
            //                   border: Border.all(
            //                     color:
            //                     Colors.white.withOpacity(0.15),
            //                   ),
            //                   boxShadow: [
            //                     BoxShadow(
            //                       color: cyan.withOpacity(0.12),
            //                       blurRadius: 45,
            //                       spreadRadius: 3,
            //                     ),
            //                   ],
            //                 ),
            //                 child: Image.asset(
            //                   'assets/images/seer_logo.png',
            //                   fit: BoxFit.contain,
            //                   errorBuilder: (_, __, ___) =>
            //                   const Icon(
            //                     Icons.route_rounded,
            //                     size: 90,
            //                     color: cyan,
            //                   ),
            //                 ),
            //               ),
            //
            //               const SizedBox(height: 30),
            //
            //               // APP NAME
            //               const Text(
            //                 'SEER',
            //                 style: TextStyle(
            //                   color: Colors.white,
            //                   fontSize: 43,
            //                   fontWeight: FontWeight.w800,
            //                   letterSpacing: 11,
            //                   height: 1.1,
            //                 ),
            //               ),
            //
            //               const SizedBox(height: 8),
            //
            //               const Text(
            //                 'سير',
            //                 textDirection: TextDirection.rtl,
            //                 style: TextStyle(
            //                   color: cyan,
            //                   fontSize: 29,
            //                   fontWeight: FontWeight.w600,
            //                 ),
            //               ),
            //
            //               const SizedBox(height: 24),
            //
            //               // BRAND DIVIDER
            //               Container(
            //                 width: 48,
            //                 height: 3,
            //                 decoration: BoxDecoration(
            //                   color: cyan,
            //                   borderRadius:
            //                   BorderRadius.circular(10),
            //                 ),
            //               ),
            //
            //               const SizedBox(height: 20),
            //
            //               const Text(
            //                 'YOUR JOURNEY, SIMPLIFIED',
            //                 textAlign: TextAlign.center,
            //                 style: TextStyle(
            //                   color: Colors.white,
            //                   fontSize: 11,
            //                   fontWeight: FontWeight.w600,
            //                   letterSpacing: 3,
            //                 ),
            //               ),
            //
            //               const SizedBox(height: 9),
            //
            //               Text(
            //                 'Ride • Deliver • Explore',
            //                 style: TextStyle(
            //                   color: Colors.white.withOpacity(0.7),
            //                   fontSize: 13,
            //                   letterSpacing: 1,
            //                 ),
            //               ),
            //             ],
            //           ),
            //         ),
            //       ),
            //     ),
            //   ),
            // ),
            //
            // // BOTTOM LOADING INDICATOR
            // Positioned(
            //   left: 0,
            //   right: 0,
            //   bottom: 38,
            //   child: SafeArea(
            //     top: false,
            //     child: FadeTransition(
            //       opacity: _logoOpacity,
            //       child: Column(
            //         children: [
            //           SizedBox(
            //             width: 105,
            //             child: ClipRRect(
            //               borderRadius:
            //               BorderRadius.circular(10),
            //               child: const LinearProgressIndicator(
            //                 minHeight: 3,
            //                 backgroundColor: Color(0x44FFFFFF),
            //                 valueColor:
            //                 AlwaysStoppedAnimation<Color>(
            //                   cyan,
            //                 ),
            //               ),
            //             ),
            //           ),
            //           const SizedBox(height: 15),
            //           Text(
            //             'MADE FOR THE WAY YOU MOVE',
            //             style: TextStyle(
            //               color: Colors.white.withOpacity(0.58),
            //               fontSize: 9,
            //               fontWeight: FontWeight.w500,
            //               letterSpacing: 2,
            //             ),
            //           ),
            //         ],
            //       ),
            //     ),
            //   ),
            // ),
            //


          ],
        ),
      ),
    );
  }
}
