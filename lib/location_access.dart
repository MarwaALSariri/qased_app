import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:qased_app/login.dart';

class LocationAccess extends StatefulWidget {
  const LocationAccess({super.key});

  @override
  State<LocationAccess> createState() => _LocationAccessState();
}

class _LocationAccessState extends State<LocationAccess>
    with WidgetsBindingObserver {
  static const Color _primary = Color(0xFF02C484);
  static const Color _darkGreen = Color(0xFF02754F);
  static const Color _mint = Color(0xFFE6FFF5);
  static const Color _muted = Color(0xFF71877F);

  bool _isRequesting = false;
  bool _navigated = false;

  /// True after we sent the user to the system/app settings, so we re-check
  /// automatically when they come back to the app.
  bool _waitingForSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _waitingForSettings) {
      _waitingForSettings = false;
      _handlePermission();
    }
  }

  bool _isGranted(LocationPermission p) =>
      p == LocationPermission.always || p == LocationPermission.whileInUse;

  void _goToLogin() {
    if (!mounted || _navigated) return;
    _navigated = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const Login()),
    );
  }

  Future<void> _handlePermission() async {
    if (!mounted || _isRequesting || _navigated) return;
    setState(() => _isRequesting = true);

    try {
      // 1) Ask for the app permission first. This works even when the
      //    device's location (GPS) is switched off.
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        final openSettings = await _showPermissionDialog(
          icon: Icons.lock_rounded,
          title: 'نحتاج إذن الموقع',
          message:
          'تم رفض الإذن سابقًا. افتح إعدادات التطبيق واسمح بالوصول إلى الموقع للمتابعة.',
          cancelText: 'لاحقًا',
          confirmText: 'إعدادات التطبيق',
        );
        if (openSettings == true) {
          _waitingForSettings = true;
          await Geolocator.openAppSettings();
        }
        return;
      }

      if (!_isGranted(permission)) {
        if (mounted) {
          _showMessage('لم يتم منح إذن الموقع. يمكنك المحاولة مرة أخرى.');
        }
        return;
      }

      // 2) Permission granted – make sure the device location service is on.
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (!mounted) return;
        final openSettings = await _showPermissionDialog(
          icon: Icons.location_off_rounded,
          title: 'خدمة الموقع غير مفعّلة',
          message:
          'فعّل خدمة الموقع من إعدادات الجهاز، ثم ارجع إلى قاصد للمتابعة.',
          cancelText: 'ليس الآن',
          confirmText: 'فتح الإعدادات',
        );
        if (openSettings == true) {
          _waitingForSettings = true;
          await Geolocator.openLocationSettings();
        }
        return;
      }

      _goToLogin();
    } on PermissionDefinitionsNotFoundException catch (e) {
      // Missing entries in AndroidManifest.xml / Info.plist.
      debugPrint('Location permission not declared in platform files: $e');
      if (mounted) {
        _showMessage('إعدادات إذن الموقع غير مكتملة في التطبيق.');
      }
    } catch (error, stackTrace) {
      debugPrint('Location permission error: $error\n$stackTrace');
      if (mounted) {
        _showMessage('تعذّر طلب إذن الموقع. حاول مرة أخرى.');
      }
    } finally {
      if (mounted) setState(() => _isRequesting = false);
    }
  }

  Future<bool?> _showPermissionDialog({
    required IconData icon,
    required String title,
    required String message,
    required String cancelText,
    required String confirmText,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: Colors.white,
          elevation: 0,
          insetPadding: const EdgeInsets.symmetric(horizontal: 26),
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: _mint,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(icon, color: _darkGreen, size: 32),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _darkGreen,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 14,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _primary,
                      foregroundColor: _darkGreen,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                    ),
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: Text(
                      confirmText,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(
                    cancelText,
                    style: const TextStyle(
                      color: _muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _skip() => _goToLogin();

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, textDirection: TextDirection.rtl),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _darkGreen,
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.all(16),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7FCF9),
        body: Stack(
          children: [
            const Positioned(
              top: -115,
              left: -95,
              child: _GlowCircle(size: 280, color: Color(0x3325DDA4)),
            ),
            const Positioned(
              top: 300,
              right: -155,
              child: _GlowCircle(size: 260, color: Color(0x1A02C484)),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: ConstrainedBox(
                      constraints:
                      BoxConstraints(minHeight: constraints.maxHeight),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 12, 24, 26),
                        child: Column(
                          children: [
                            _buildHeader(),
                            const SizedBox(height: 18),
                            const _LocationArtwork(),
                            const SizedBox(height: 18),
                            const Text(
                              'خلّ قاصد يوصلك بسهولة',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _darkGreen,
                                fontSize: 27,
                                fontWeight: FontWeight.w900,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 5),
                              child: Text(
                                'فعّل موقعك عشان نحدد مكان الاستلام والتوصيل بدقة، ونساعدك تحصل على تجربة شحن أسرع وأسهل.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _muted,
                                  fontSize: 14,
                                  height: 1.8,
                                ),
                              ),
                            ),
                            const SizedBox(height: 22),
                            const _BenefitRow(
                              icon: Icons.my_location_rounded,
                              title: 'تحديد موقعك بدقة',
                              subtitle: 'حدد موقع الاستلام أو التوصيل بسهولة',
                            ),
                            const SizedBox(height: 10),
                            const _BenefitRow(
                              icon: Icons.route_rounded,
                              title: 'خيارات شحن أوضح',
                              subtitle: 'تجربة أسهل من اختيار الموقع حتى التسليم',
                            ),
                            const SizedBox(height: 24),
                            _buildActionButton(),
                            const SizedBox(height: 14),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Icon(
                                  Icons.shield_outlined,
                                  size: 15,
                                  color: _darkGreen,
                                ),
                                SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'نستخدم موقعك لتسهيل عملية الشحن فقط',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: _muted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 50,
          height: 50,
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(17),
            boxShadow: [
              BoxShadow(
                color: _darkGreen.withOpacity(.08),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Image.asset(
            'assets/images/logo.png',
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.inventory_2_rounded,
              color: _darkGreen,
              size: 29,
            ),
          ),
        ),
        const SizedBox(width: 11),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'قاصد',
              style: TextStyle(
                color: _darkGreen,
                fontSize: 22,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
            ),
            SizedBox(height: 4),
            Text(
              'QASED',
              style: TextStyle(
                color: _muted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
        const Spacer(),
        TextButton(
          onPressed: _skip,
          style: TextButton.styleFrom(
            foregroundColor: _darkGreen,
            backgroundColor: const Color(0xFFEAF8F1),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            shape: const StadiumBorder(),
          ),
          child: const Text(
            'ليس الآن',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton() {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: FilledButton(
        onPressed: _isRequesting ? null : _handlePermission,
        style: FilledButton.styleFrom(
          backgroundColor: _primary,
          disabledBackgroundColor: _primary.withOpacity(.6),
          foregroundColor: _darkGreen,
          elevation: 0,
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _isRequesting
              ? const SizedBox(
            key: ValueKey('loading'),
            width: 23,
            height: 23,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: _darkGreen,
            ),
          )
              : const Row(
            key: ValueKey('label'),
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Icon(Icons.location_on_rounded, size: 21),
              // SizedBox(width: 9),
              Text(
                'تفعيل الموقع',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              // SizedBox(width: 7),
              // Icon(Icons.arrow_back_rounded, size: 19),
            ],
          ),
        ),
      ),
    );
  }
}

class _LocationArtwork extends StatelessWidget {
  const _LocationArtwork();

  static const Color _primary = Color(0xFF02C484);
  static const Color _darkGreen = Color(0xFF02754F);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 218,
      width: double.infinity,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 205,
            height: 205,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  Color(0x3325DDA4),
                  Color(0x1A02C484),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          Container(
            width: 174,
            height: 174,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: _primary.withOpacity(.20), width: 1.3),
            ),
          ),
          Container(
            width: 132,
            height: 132,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: _darkGreen.withOpacity(.12),
                  blurRadius: 30,
                  offset: const Offset(0, 13),
                ),
              ],
            ),
            padding: const EdgeInsets.all(13),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(35),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_primary, _darkGreen],
                ),
              ),
              child: const Icon(
                Icons.location_on_rounded,
                size: 66,
                color: Colors.white,
              ),
            ),
          ),
          const Positioned(
            top: 18,
            right: 42,
            child: _FloatingBadge(icon: Icons.near_me_rounded),
          ),
          const Positioned(
            bottom: 20,
            left: 39,
            child: _FloatingBadge(icon: Icons.route_rounded),
          ),
          Positioned(
            bottom: 27,
            right: 32,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(13),
                boxShadow: [
                  BoxShadow(
                    color: _darkGreen.withOpacity(.08),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_rounded,
                      color: _primary, size: 15),
                  SizedBox(width: 5),
                  Text(
                    'موقعك جاهز',
                    style: TextStyle(
                      color: _darkGreen,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingBadge extends StatelessWidget {
  const _FloatingBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 43,
      height: 43,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF02754F).withOpacity(.10),
            blurRadius: 17,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Icon(icon, color: const Color(0xFF02754F), size: 22),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.94),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE2F1E9)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF02754F).withOpacity(.035),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: const Color(0xFFE6FFF5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: const Color(0xFF02754F), size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Color(0xFF164B3B),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Color(0xFF71877F),
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}