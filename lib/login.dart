import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qased_app/api_client.dart';

import 'auth_guard.dart';
import 'home_screen.dart';

// Public: other screens may import these.
const Color qasedGreen = Color(0xFF02C484);
const Color qasedDark = Color(0xFF02754F);
const Color qasedMint = Color(0xFFBDF5E3);
const Color qasedBackground = Color(0xFFE6FFF5);
const Color qasedSurface = Color(0xFFF7FBF9);

const Color _muted = Color(0xFF71877D);
const Color _line = Color(0xFFDCEDE5);
const Color _whatsapp = Color(0xFF25D366);

class Login extends StatefulWidget {
  const Login({super.key});

  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> with SingleTickerProviderStateMixin {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _phoneCtl = TextEditingController();
  final FocusNode _phoneFocus = FocusNode();

  late final AnimationController _animationController;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  bool _requestingOtp = false;
  bool _phoneFocused = false;
  String? _phoneError;

  String _countryFlag = '🇴🇲';
  String _countryCode = '+968';

  final List<Map<String, String>> _countries = const [
    {'name': 'Oman', 'code': '+968', 'flag': '🇴🇲'},
    {'name': 'United Arab Emirates', 'code': '+971', 'flag': '🇦🇪'},
    {'name': 'Saudi Arabia', 'code': '+966', 'flag': '🇸🇦'},
    {'name': 'Qatar', 'code': '+974', 'flag': '🇶🇦'},
    {'name': 'Kuwait', 'code': '+965', 'flag': '🇰🇼'},
    {'name': 'Bahrain', 'code': '+973', 'flag': '🇧🇭'},
    {'name': 'India', 'code': '+91', 'flag': '🇮🇳'},
    {'name': 'Egypt', 'code': '+20', 'flag': '🇪🇬'},
  ];

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _fade = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );

    _slide = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeOutCubic,
      ),
    );

    _phoneFocus.addListener(() {
      if (mounted) setState(() => _phoneFocused = _phoneFocus.hasFocus);
    });

    _animationController.forward();
  }

  @override
  void dispose() {
    _phoneCtl.dispose();
    _phoneFocus.dispose();
    _animationController.dispose();
    super.dispose();
  }

  String _normalizePhone(String phone) {
    return phone.replaceAll(RegExp(r'\D'), '');
  }

  /// Full international number, e.g. +96891234567.
  String _fullPhone() {
    final localPhone = _normalizePhone(_phoneCtl.text.trim());
    return '$_countryCode$localPhone';
  }

  /// Continue without an account: go back if possible, otherwise open home.
  void _skipLogin() {
    if (_requestingOtp) return;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    }
  }

  String _cleanError(Object e) =>
      e.toString().replaceFirst('Exception: ', '');

  String? _validatePhone(String value) {
    final digits = _normalizePhone(value);
    if (digits.isEmpty) return 'أدخل رقم الهاتف';
    if (digits.length < 7 || digits.length > 12) return 'تحقق من رقم الهاتف';
    return null;
  }

  // ---------------------------------------------------------
  // COUNTRY PICKER
  // ---------------------------------------------------------

  void _showCountryPicker() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(sheetContext).size.height * 0.68,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(28),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  const _SheetHandle(),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(22, 22, 22, 14),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        'اختر الدولة',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: qasedDark,
                        ),
                      ),
                    ),
                  ),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: _countries.length,
                      separatorBuilder: (_, __) => const Divider(
                        height: 1,
                        indent: 22,
                        endIndent: 22,
                        color: Color(0xFFDCEDE5),
                      ),
                      itemBuilder: (ctx, index) {
                        final country = _countries[index];
                        final selected = country['code'] == _countryCode;

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 22,
                            vertical: 3,
                          ),
                          leading: Text(
                            country['flag']!,
                            style: const TextStyle(fontSize: 24),
                          ),
                          title: Text(
                            country['name']!,
                            style: TextStyle(
                              fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                              color: qasedDark,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                country['code']!,
                                textDirection: TextDirection.ltr,
                                style: const TextStyle(color: _muted),
                              ),
                              if (selected) ...[
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.check_circle,
                                  color: qasedGreen,
                                  size: 20,
                                ),
                              ],
                            ],
                          ),
                          onTap: () {
                            if (!mounted) return;
                            setState(() {
                              _countryFlag = country['flag']!;
                              _countryCode = country['code']!;
                            });
                            Navigator.pop(sheetContext);
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------
  // MESSAGE DIALOG
  // ---------------------------------------------------------

  void _showMessage({
    required String title,
    required String message,
    String buttonText = 'حسنًا',
    VoidCallback? onPressed,
  }) {
    if (!mounted) return;

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: qasedDark,
              ),
            ),
            content: Text(
              message,
              style: const TextStyle(height: 1.5),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  onPressed?.call();
                },
                child: Text(
                  buttonText,
                  style: const TextStyle(
                    color: qasedGreen,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------
  // STEP 1: CHECK NUMBER → SEND OTP, OR → REGISTER
  // ---------------------------------------------------------

  Future<void> _onLogin() async {
    FocusScope.of(context).unfocus();

    if (_requestingOtp) return;

    final error = _validatePhone(_phoneCtl.text);
    setState(() => _phoneError = error);
    if (error != null) return;

    final phone = _fullPhone();

    setState(() => _requestingOtp = true);

    try {
      await _sendOtp(phone);
    } finally {
      if (mounted) setState(() => _requestingOtp = false);
    }
  }

  /// Asks the server for an OTP. If the number is not registered,
  /// opens the registration sheet instead.
  Future<void> _sendOtp(String phone) async {
    try {
      final sent = await api.requestOtp(phone: phone);
      if (!mounted) return;

      if (sent['registered'] == false) {
        // Not awaited, so the "Continue" button stops spinning.
        _openRegisterSheet(phone);
        return;
      }

      _onOtpSent(phone, sent);
    } catch (e) {
      if (!mounted) return;

      final message = _cleanError(e);
      final lower = message.toLowerCase();

      if (lower.contains('not found') ||
          lower.contains('not registered') ||
          lower.contains('no user')) {
        _openRegisterSheet(phone);
      } else {
        _showOtpError(message);
      }
    }
  }

  void _showOtpError(String message) {
    if (message.contains('WhatsApp')) {
      _showMessage(
        title: 'لم يصل الرمز',
        message:
        'تعذّر إرسال الرمز على واتساب. تأكد أن الرقم مسجّل في واتساب ثم حاول بعد قليل.',
      );
    } else if (message.contains('Too many')) {
      _showMessage(
        title: 'محاولات كثيرة',
        message: 'طلبت عدة رموز خلال وقت قصير. انتظر بضع دقائق ثم حاول مجددًا.',
      );
    } else {
      _showMessage(
        title: 'تعذر تسجيل الدخول',
        message: message,
      );
    }
  }

  /// Common handling once the server has sent (or, in test mode, returned)
  /// an OTP — used by both login and registration.
  void _onOtpSent(String phone, Map<dynamic, dynamic> sent) {
    final testCode = sent['debug_code']?.toString();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          testCode != null
              ? 'وضع الاختبار — رمز التحقق: $testCode'
              : 'أرسلنا رمز التحقق على واتساب',
        ),
      ),
    );

    _askForOtpAndVerify(phone, debugCode: testCode);
  }

  // ---------------------------------------------------------
  // STEP 1b: REGISTER (opened automatically for new numbers)
  // ---------------------------------------------------------

  Future<void> _openRegisterSheet(String phone) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _RegisterSheet(phone: phone),
    );

    if (!mounted || result == null) return;

    if (result['already_registered'] == true) {
      await _sendOtp(phone);
      return;
    }

    _onOtpSent(phone, result);
  }

  // ---------------------------------------------------------
  // STEP 2: OTP DIALOG
  // ---------------------------------------------------------

  void _askForOtpAndVerify(
      String phone, {
        String? debugCode,
      }) {
    final codeController = TextEditingController(text: debugCode ?? '');

    String? testCode = debugCode;
    String? error;

    Timer? timer;
    int seconds = 60;

    bool verifying = false;
    bool sending = false;
    bool dialogOpen = true;

    StateSetter? dialogSetState;

    void updateDialog(VoidCallback callback) {
      if (!mounted || !dialogOpen || dialogSetState == null) return;
      dialogSetState!(callback);
    }

    void startTimer() {
      timer?.cancel();
      seconds = 60;
      updateDialog(() {});

      timer = Timer.periodic(const Duration(seconds: 1), (currentTimer) {
        if (!mounted || !dialogOpen) {
          currentTimer.cancel();
          return;
        }

        if (seconds <= 1) {
          seconds = 0;
          currentTimer.cancel();
        } else {
          seconds--;
        }

        updateDialog(() {});
      });
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (ctx, setDialogState) {
              dialogSetState = setDialogState;

              if (timer == null) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (dialogOpen &&
                      mounted &&
                      dialogSetState != null &&
                      timer == null) {
                    startTimer();
                  }
                });
              }

              return AlertDialog(
                backgroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
                titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                title: const Text(
                  'أدخل رمز التحقق',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: qasedDark,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                content: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: qasedSurface,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Icon(
                            Icons.sms_outlined,
                            color: qasedGreen,
                            size: 30,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          testCode != null
                              ? 'رمز الدخول للرقم\n\u2066$phone\u2069'
                              : 'أرسلنا رمزًا من 6 أرقام على واتساب إلى\n\u2066$phone\u2069',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: _muted, height: 1.5),
                        ),
                        if (testCode != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF4E5),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  'وضع الاختبار — الرمز لا يُرسل على واتساب',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF8A4B00),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                SelectableText(
                                  testCode!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 26,
                                    letterSpacing: 6,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF8A4B00),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        TextField(
                          controller: codeController,
                          autofocus: true,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            letterSpacing: 10,
                            fontWeight: FontWeight.w800,
                            color: qasedDark,
                          ),
                          maxLength: 6,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: InputDecoration(
                            hintText: '••••••',
                            hintStyle: const TextStyle(
                              letterSpacing: 6,
                              color: Color(0xFFA9BBB2),
                            ),
                            counterText: '',
                            filled: true,
                            fillColor: qasedSurface,
                            contentPadding:
                            const EdgeInsets.symmetric(vertical: 14),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide:
                              const BorderSide(color: Color(0xFFDCEDE5)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(16),
                              borderSide:
                              const BorderSide(color: qasedGreen, width: 1.5),
                            ),
                          ),
                          onChanged: (_) => updateDialog(() => error = null),
                        ),
                        if (error != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFC62828),
                              fontSize: 12,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: seconds == 0 && !sending && !verifying
                              ? () async {
                            updateDialog(() {
                              sending = true;
                              error = null;
                            });

                            try {
                              final again =
                              await api.requestOtp(phone: phone);

                              if (!mounted ||
                                  !dialogOpen ||
                                  !dialogContext.mounted) {
                                return;
                              }

                              final newCode =
                              again['debug_code']?.toString();

                              updateDialog(() {
                                sending = false;
                                if (newCode != null) {
                                  testCode = newCode;
                                  codeController.text = newCode;
                                }
                              });

                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('تم إرسال رمز جديد'),
                                ),
                              );

                              startTimer();
                            } catch (e) {
                              updateDialog(() {
                                sending = false;
                                error = 'تعذر إرسال الرمز. حاول مرة أخرى.';
                              });
                            }
                          }
                              : null,
                          child: sending
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child:
                            CircularProgressIndicator(strokeWidth: 2),
                          )
                              : Text(
                            seconds == 0
                                ? 'إعادة إرسال الرمز'
                                : 'إعادة الإرسال بعد $seconds ثانية',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: verifying
                        ? null
                        : () {
                      timer?.cancel();
                      Navigator.pop(dialogContext);
                    },
                    child: const Text(
                      'إلغاء',
                      style: TextStyle(color: _muted),
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: qasedGreen,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    onPressed: !verifying &&
                        codeController.text.trim().length == 6
                        ? () async {
                      FocusScope.of(ctx).unfocus();

                      updateDialog(() {
                        verifying = true;
                        error = null;
                      });

                      try {
                        final response = await api.verifyOtp(
                          phone: phone,
                          otp: codeController.text.trim(),
                        );

                        if (!mounted ||
                            !dialogOpen ||
                            !dialogContext.mounted) {
                          return;
                        }

                        if (!_isVerified(response)) {
                          throw Exception('OTP rejected');
                        }

                        await _saveSession(phone, response);

                        if (!mounted ||
                            !dialogOpen ||
                            !dialogContext.mounted) {
                          return;
                        }

                        timer?.cancel();
                        dialogOpen = false;
                        Navigator.pop(dialogContext);

                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('أهلًا بك في قاصد'),
                          ),
                        );

                        // Login was opened from an order → back to it.
                        if (finishLogin(context)) return;

                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (_) => const HomeScreen(),
                          ),
                              (_) => false,
                        );
                      } catch (e) {
                        updateDialog(() {
                          verifying = false;
                          error = 'رمز التحقق غير صحيح أو انتهت صلاحيته.';
                        });
                      }
                    }
                        : null,
                    child: verifying
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                        : const Text(
                      'تأكيد الدخول',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    ).whenComplete(() {
      dialogOpen = false;
      timer?.cancel();
      timer = null;
      dialogSetState = null;
      // Dispose after the close animation so the TextField isn't
      // still using the controller.
      Future.delayed(const Duration(milliseconds: 400), codeController.dispose);
    });
  }

  bool _isVerified(Map<dynamic, dynamic> response) {
    if (response['success'] == false) return false;
    return response['success'] == true ||
        response['token'] != null ||
        response['user'] is Map;
  }

  /// Name from a server user object, or '' if there is none.
  String _displayName(Map<dynamic, dynamic> user) {
    String read(String key) => (user[key] ?? '').toString().trim();
    final name = read('name');
    if (name.isNotEmpty) return name;
    return '${read('first_name')} ${read('last_name')}'.trim();
  }

  Future<void> _saveSession(String phone, Map<dynamic, dynamic> response) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setBool('is_logged_in', true);
    await prefs.setString('user_phone', phone);

    // The user comes as {user: {...}} or as flat user_id / user_name fields.
    final rawUser = response['user'];
    final Map<dynamic, dynamic> user = rawUser is Map
        ? rawUser
        : {'id': response['user_id'], 'name': response['user_name']};

    final name = _displayName(user);
    if (name.isNotEmpty) {
      await prefs.setString('user_name', name);
    } else {
      await prefs.remove('user_name');
    }

    final email = (user['email'] ?? '').toString();
    if (email.isNotEmpty) await prefs.setString('user_email', email);

    // HomeScreen reads user_id with getInt, so save it as an int.
    final id = int.tryParse('${user['id'] ?? response['user_id'] ?? ''}');
    if (id != null) await prefs.setInt('user_id', id);

    final token = response['token'];
    if (token != null) {
      await prefs.setString('token', token.toString());
    }
  }

  // ---------------------------------------------------------
  // LOGIN SCREEN UI
  // Navy hero on top, white panel with the phone form below.
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final compact = size.height < 720;
    final topInset = MediaQuery.paddingOf(context).top;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: Colors.white,
          body: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                keyboardDismissBehavior:
                ScrollViewKeyboardDismissBehavior.onDrag,
                child: ConstrainedBox(
                  constraints:
                  BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildHero(compact: compact, topInset: topInset),
                        Expanded(
                          child: FadeTransition(
                            opacity: _fade,
                            child: SlideTransition(
                              position: _slide,
                              child: _buildPanel(compact: compact),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHero({required bool compact, required double topInset}) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [qasedGreen, qasedDark],
        ),
      ),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          Positioned(
            top: -90,
            left: -70,
            child: _circle(240, qasedMint.withOpacity(0.16)),
          ),
          Positioned(
            bottom: -60,
            right: -50,
            child: _circle(190, Colors.white.withOpacity(0.05)),
          ),
          Positioned(
            top: topInset + 40,
            right: 36,
            child: _circle(10, qasedMint.withOpacity(0.7)),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              topInset + (compact ? 24 : 40),
              24,
              compact ? 44 : 60,
            ),
            child: Column(
              children: [
                Container(
                  width: compact ? 78 : 92,
                  height: compact ? 78 : 92,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.25),
                        blurRadius: 30,
                        offset: const Offset(0, 14),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.local_shipping_rounded,
                    size: 48,
                    color: qasedGreen,
                  ),
                ),
                SizedBox(height: compact ? 18 : 24),
                const Text(
                  'أهلًا بك في قاصد',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    height: 1.2,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'أسرع .. أسهل .. أقرب إليك',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.72),
                    fontSize: 14.5,
                    height: 1.5,
                  ),
                ),
                SizedBox(height: compact ? 16 : 22),
                const Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeroChip(icon: Icons.bolt_rounded, label: 'أسعار فورية'),
                    _HeroChip(
                      icon: Icons.location_on_outlined,
                      label: 'تتبع مباشر',
                    ),
                    _HeroChip(
                      icon: Icons.key_off_outlined,
                      label: 'بدون كلمة مرور',
                    ),
                  ],
                ),
              ],
            ),
          ),
          PositionedDirectional(
            top: topInset + 10,
            end: 16,
            child: TextButton(
              onPressed: _skipLogin,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: Colors.white.withOpacity(0.16),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                shape: const StadiumBorder(),
              ),
              child: const Text(
                'تخطي',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPanel({required bool compact}) {
    return Container(
      // Pull the panel up over the hero so the rounded corners overlap it.
      transform: Matrix4.translationValues(0, -28, 0),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, compact ? 26 : 32, 24, 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تسجيل الدخول',
                  style: TextStyle(
                    color: qasedDark,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'أدخل رقم هاتفك للمتابعة',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                SizedBox(height: compact ? 20 : 26),

                _buildPhoneField(),

                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  child: _phoneError == null
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                    padding: const EdgeInsets.only(top: 8, right: 4),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 15,
                          color: Color(0xFFC62828),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _phoneError!,
                          style: const TextStyle(
                            color: Color(0xFFC62828),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // WhatsApp note
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _whatsapp.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.chat_rounded,
                        size: 18,
                        color: Color(0xFF128C4B),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'سيصلك رمز تحقق من 6 أرقام على واتساب.',
                          style: TextStyle(
                            color: Color(0xFF0E6B3A),
                            fontSize: 12.5,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                SizedBox(height: compact ? 22 : 28),

                // CONTINUE BUTTON
                SizedBox(
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _requestingOtp ? null : _onLogin,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: qasedGreen,
                      disabledBackgroundColor: qasedGreen.withOpacity(0.65),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: _requestingOtp
                        ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                        : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'متابعة',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(width: 10),
                        Icon(Icons.arrow_back_rounded, size: 20),
                      ],
                    ),
                  ),
                ),

                const Spacer(),
                const SizedBox(height: 24),

                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 15,
                      color: Color(0xFF8FA39A),
                    ),
                    SizedBox(width: 6),
                    Text(
                      'دخول آمن برمز تحقق لمرة واحدة',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF8FA39A),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhoneField() {
    final hasError = _phoneError != null;
    final borderColor = hasError
        ? const Color(0xFFC62828)
        : _phoneFocused
        ? qasedGreen
        : _line;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      height: 62,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: _phoneFocused ? Colors.white : qasedSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: borderColor,
          width: _phoneFocused || hasError ? 1.6 : 1,
        ),
        boxShadow: _phoneFocused
            ? [
          BoxShadow(
            color: qasedGreen.withOpacity(0.18),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ]
            : const [],
      ),
      child: Row(
        children: [
          // COUNTRY PILL
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _showCountryPicker,
              child: Container(
                height: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _line),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_countryFlag, style: const TextStyle(fontSize: 19)),
                    const SizedBox(width: 6),
                    Text(
                      _countryCode,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: qasedDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    const Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: Color(0xFF71877D),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(width: 12),

          // PHONE INPUT
          Expanded(
            child: TextField(
              controller: _phoneCtl,
              focusNode: _phoneFocus,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _onLogin(),
              onChanged: (_) {
                if (_phoneError != null) setState(() => _phoneError = null);
              },
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(12),
              ],
              style: const TextStyle(
                color: qasedDark,
                fontSize: 18,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
              ),
              cursorColor: qasedGreen,
              decoration: const InputDecoration(
                hintText: '9X XXX XXX',
                hintTextDirection: TextDirection.ltr,
                hintStyle: TextStyle(
                  color: Color(0xFFA9BBB2),
                  fontSize: 17,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w500,
                ),
                border: InputBorder.none,
                isCollapsed: true,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _circle(double size, Color color) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.10),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.white.withOpacity(0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: qasedMint),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================
// REGISTRATION SHEET
// Opened automatically when the entered number isn't registered.
// Name is required, email is optional. On success the server
// creates the account and sends the WhatsApp OTP; the sheet pops
// with the request-otp response.
// =============================================================

class _RegisterSheet extends StatefulWidget {
  const _RegisterSheet({required this.phone});

  final String phone;

  @override
  State<_RegisterSheet> createState() => _RegisterSheetState();
}

class _RegisterSheetState extends State<_RegisterSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtl = TextEditingController();
  final TextEditingController _emailCtl = TextEditingController();
  final FocusNode _emailFocus = FocusNode();

  bool _submitting = false;
  String? _error;

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _nameCtl.dispose();
    _emailCtl.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    final email = _emailCtl.text.trim();

    try {
      final res = await api.register(
        phone: widget.phone,
        name: _nameCtl.text.trim(),
        email: email,
      );

      if (!mounted) return;
      final data = Map<String, dynamic>.from(res);
      final otpSent = data['debug_code'] != null || data.containsKey('sent');
      // If register didn't send an OTP itself, the login screen requests one.
      Navigator.pop(context, otpSent ? data : {'already_registered': true});
    } catch (e) {
      if (!mounted) return;

      final message = e.toString().replaceFirst('Exception: ', '');
      final lower = message.toLowerCase();

      if (lower.contains('already') || lower.contains('exists')) {
        if (lower.contains('email')) {
          setState(() {
            _submitting = false;
            _error = 'هذا البريد الإلكتروني مستخدم في حساب آخر.';
          });
        } else {
          Navigator.pop(context, {'already_registered': true});
        }
        return;
      }

      setState(() {
        _submitting = false;
        if (message.contains('WhatsApp')) {
          _error =
          'تم إنشاء الحساب لكن تعذّر إرسال الرمز على واتساب. تأكد أن الرقم مسجّل في واتساب ثم حاول مجددًا.';
        } else if (message.contains('Too many')) {
          _error = 'محاولات كثيرة. انتظر بضع دقائق ثم حاول مجددًا.';
        } else {
          _error =
          message.isEmpty ? 'تعذر إنشاء الحساب. حاول مرة أخرى.' : message;
        }
      });
    }
  }

  InputDecoration _decoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF9DB0A7), fontSize: 14),
      prefixIcon: Icon(icon, color: const Color(0xFF71877D), size: 21),
      filled: true,
      fillColor: qasedSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFDCEDE5)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: qasedGreen, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFC62828)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xFFC62828), width: 1.5),
      ),
    );
  }

  Widget _label(String text, {String? suffix}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(
            text,
            style: const TextStyle(
              color: qasedDark,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          if (suffix != null) ...[
            const SizedBox(width: 6),
            Text(
              suffix,
              style: const TextStyle(color: Color(0xFF8FA39A), fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: _SheetHandle()),
                    const SizedBox(height: 20),
                    Center(
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: qasedSurface,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Icon(
                          Icons.person_add_alt_1_rounded,
                          color: qasedGreen,
                          size: 30,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'أكمل بياناتك',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: qasedDark,
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(color: _muted, height: 1.6),
                        children: [
                          const TextSpan(text: 'الرقم '),
                          TextSpan(
                            text: '\u2066${widget.phone}\u2069',
                            style: const TextStyle(
                              color: qasedDark,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const TextSpan(
                            text:
                            ' جديد لدينا.\nأدخل اسمك وسنرسل لك رمز التحقق على واتساب.',
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 22),

                    // NAME (required)
                    _label('الاسم الكامل', suffix: '*'),
                    TextFormField(
                      controller: _nameCtl,
                      autofocus: true,
                      enabled: !_submitting,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      onFieldSubmitted: (_) => _emailFocus.requestFocus(),
                      inputFormatters: [LengthLimitingTextInputFormatter(80)],
                      style: const TextStyle(
                        color: qasedDark,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: _decoration(
                        hint: 'مثال: أحمد البلوشي',
                        icon: Icons.person_outline_rounded,
                      ),
                      validator: (value) {
                        final name = (value ?? '').trim();
                        if (name.isEmpty) return 'الاسم مطلوب';
                        if (name.length < 2) return 'أدخل اسمًا صحيحًا';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // EMAIL (optional)
                    _label('البريد الإلكتروني', suffix: '(اختياري)'),
                    TextFormField(
                      controller: _emailCtl,
                      focusNode: _emailFocus,
                      enabled: !_submitting,
                      keyboardType: TextInputType.emailAddress,
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.right,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      onFieldSubmitted: (_) => _submit(),
                      style: const TextStyle(
                        color: qasedDark,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: _decoration(
                        hint: 'name@example.com',
                        icon: Icons.alternate_email_rounded,
                      ),
                      validator: (value) {
                        final email = (value ?? '').trim();
                        if (email.isEmpty) return null; // optional
                        if (!_emailPattern.hasMatch(email)) {
                          return 'صيغة البريد الإلكتروني غير صحيحة';
                        }
                        return null;
                      },
                    ),

                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDECEC),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFC62828),
                            fontSize: 12.5,
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 22),

                    SizedBox(
                      height: 54,
                      child: ElevatedButton(
                        onPressed: _submitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: qasedGreen,
                          disabledBackgroundColor: qasedGreen.withOpacity(0.65),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        child: _submitting
                            ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                            : const Text(
                          'متابعة وإرسال الرمز',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed:
                      _submitting ? null : () => Navigator.pop(context),
                      child: const Text(
                        'تغيير رقم الهاتف',
                        style: TextStyle(color: _muted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 4,
      decoration: BoxDecoration(
        color: const Color(0xFFDCEDE5),
        borderRadius: BorderRadius.circular(10),
      ),
    );
  }
}