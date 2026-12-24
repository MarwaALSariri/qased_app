import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api_client.dart';
import 'home_screen.dart';
import 'login.dart';

class SignUp extends StatefulWidget {
  const SignUp({Key? key}) : super(key: key);

  @override
  State<SignUp> createState() => _SignUpState();
}

class _SignUpState extends State<SignUp> with SingleTickerProviderStateMixin {
  static const Color _navy = Color(0xFF021639);
  static const Color _blue = Color(0xFF062F81);
  static const Color _cyan = Color(0xFF00C3F7);
  static const Color _background = Color(0xFFF4F8FD);

  final _formKey = GlobalKey<FormState>();
  final _nameCtl = TextEditingController();
  final _phoneCtl = TextEditingController();
  final _emailCtl = TextEditingController();
  late final AnimationController _animationController;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  String _countryCode = '+968';
  String _countryFlag = 'assets/om.png';
  bool _submitting = false;

  final List<Map<String, String>> _countries = const [
    {'name': 'عُمان', 'code': '+968', 'flag': 'assets/om.png'},
    {'name': 'الإمارات', 'code': '+971', 'flag': 'assets/uae.png'},
    {'name': 'السعودية', 'code': '+966', 'flag': 'assets/sa.png'},
    {'name': 'قطر', 'code': '+974', 'flag': 'assets/qa.png'},
    {'name': 'الكويت', 'code': '+965', 'flag': 'assets/kw.png'},
    {'name': 'البحرين', 'code': '+973', 'flag': 'assets/bh.png'},
    {'name': 'الهند', 'code': '+91', 'flag': 'assets/in.png'},
    {'name': 'مصر', 'code': '+20', 'flag': 'assets/eg.png'},
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 750),
    );
    _fade = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    ));
    _animationController.forward();
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    _phoneCtl.dispose();
    _emailCtl.dispose();
    _animationController.dispose();
    super.dispose();
  }

  String _normalizePhone(String phone) => phone.replaceAll(RegExp(r'\D'), '');

  void _showCountryPicker() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(height: 18),
              const Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'اختر الدولة',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: _navy),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _countries.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final country = _countries[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Image.asset(
                        country['flag']!,
                        width: 32,
                        height: 22,
                        errorBuilder: (_, __, ___) => const Icon(Icons.flag_outlined, color: _blue),
                      ),
                      title: Text(country['name']!),
                      trailing: Text(
                        country['code']!,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: _blue),
                      ),
                      onTap: () {
                        setState(() {
                          _countryCode = country['code']!;
                          _countryFlag = country['flag']!;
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
  }

  Future<String> _askOtpDialog() async {
    final controller = TextEditingController();
    String? errorText;
    bool verifying = false;

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            icon: Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: _cyan.withOpacity(0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.mark_email_read_outlined, color: _blue, size: 30),
            ),
            title: const Text(
              'تأكيد رقم الهاتف',
              textAlign: TextAlign.center,
              style: TextStyle(color: _navy, fontWeight: FontWeight.w800),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'أدخل رمز التحقق المكوّن من 6 أرقام الذي أرسلناه إلى هاتفك.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF68758A), height: 1.5),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 8),
                  decoration: InputDecoration(
                    hintText: '••••••',
                    counterText: '',
                    errorText: errorText,
                    filled: true,
                    fillColor: _background,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xFFE1EAF4))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: _cyan, width: 1.5)),
                  ),
                  onChanged: (_) => setDialogState(() => errorText = null),
                ),
              ],
            ),
            actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
            actions: [
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: verifying ? null : () => Navigator.pop(dialogContext),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                        side: const BorderSide(color: Color(0xFFD9E3EF)),
                      ),
                      child: const Text('إلغاء', style: TextStyle(color: _navy)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: verifying ? null : () {
                        final otp = controller.text.trim();
                        if (otp.length != 6) {
                          setDialogState(() => errorText = 'أدخل الرمز المكوّن من 6 أرقام');
                          return;
                        }
                        Navigator.pop(dialogContext, otp);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _blue,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      child: const Text('تأكيد'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();

    if (result == null || result.isEmpty) throw Exception('OTP cancelled');
    return result;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_submitting || !(_formKey.currentState?.validate() ?? false)) return;

    final phone = _normalizePhone('$_countryCode${_phoneCtl.text.trim()}');
    setState(() => _submitting = true);

    try {
      await api.checkPhone(phone);
      await api.requestOtp(phone: phone);
      if (!mounted) return;

      final otp = await _askOtpDialog();
      if (!mounted) return;
      final response = await api.verifyOtp(phone: phone, otp: otp);
      if (!mounted) return;

      if (response['mode'] == 'login') {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
              (route) => false,
        );
        return;
      }

      await api.register(
        name: _nameCtl.text.trim(),
        phone: phone,
        email: _emailCtl.text.trim(),
      );
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إنشاء حسابك بنجاح. يمكنك تسجيل الدخول الآن.')),
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const Login()),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      if (message.toLowerCase().contains('cancelled')) return;

      if (message.toLowerCase().contains('already registered') ||
          message.toLowerCase().contains('already exists')) {
        _showMessageDialog(
          title: 'الرقم مسجّل مسبقًا',
          message: 'هذا الرقم مرتبط بحساب موجود. هل ترغب في تسجيل الدخول؟',
          onConfirm: () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const Login()));
          },
        );
      } else {
        _showMessageDialog(title: 'تعذّر إنشاء الحساب', message: message);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showMessageDialog({required String title, required String message, VoidCallback? onConfirm}) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(title, style: const TextStyle(color: _navy, fontWeight: FontWeight.w800)),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إغلاق'),
            ),
            if (onConfirm != null)
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  onConfirm();
                },
                style: ElevatedButton.styleFrom(backgroundColor: _blue, foregroundColor: Colors.white),
                child: const Text('تسجيل الدخول'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _background,
        body: Stack(
          children: [
            Positioned(top: -115, left: -95, child: _GlowCircle(size: 270, color: _cyan.withOpacity(0.12))),
            Positioned(top: 170, right: -150, child: _GlowCircle(size: 260, color: _blue.withOpacity(0.06))),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                    child: Row(
                      children: [
                        _RoundIconButton(
                          icon: Icons.arrow_forward_rounded,
                          onTap: () => Navigator.maybePop(context),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () {},
                          icon: const Icon(Icons.language_rounded, size: 18),
                          label: const Text('العربية'),
                          style: TextButton.styleFrom(foregroundColor: _blue),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(22, 8, 22, 28),
                      child: FadeTransition(
                        opacity: _fade,
                        child: SlideTransition(
                          position: _slide,
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 2),
                                Center(
                                  child: Container(
                                    width: 104,
                                    height: 104,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(30),
                                      boxShadow: [
                                        BoxShadow(color: _blue.withOpacity(0.10), blurRadius: 28, offset: const Offset(0, 12)),
                                      ],
                                    ),
                                    child: Image.asset(
                                      'assets/images/logo_navy.png',
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) => const Icon(Icons.local_shipping_rounded, size: 56, color: _blue),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 22),
                                const Text(
                                  'انضم إلى سير',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 28, height: 1.2, fontWeight: FontWeight.w900, color: _navy, letterSpacing: -0.5),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'أنشئ حسابك وابدأ بإدارة شحناتك بكل سهولة.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 14, color: Color(0xFF68758A), height: 1.6),
                                ),
                                const SizedBox(height: 26),
                                const _FieldLabel('الاسم الكامل'),
                                const SizedBox(height: 8),
                                _InputCard(
                                  controller: _nameCtl,
                                  hint: 'اكتب اسمك الكامل',
                                  icon: Icons.person_outline_rounded,
                                  textCapitalization: TextCapitalization.words,
                                  validator: (value) => (value?.trim().isEmpty ?? true) ? 'يرجى إدخال الاسم الكامل' : null,
                                ),
                                const SizedBox(height: 17),
                                const _FieldLabel('رقم الهاتف'),
                                const SizedBox(height: 8),
                                Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(17),
                                    border: Border.all(color: const Color(0xFFE3EAF3)),
                                    boxShadow: [BoxShadow(color: _navy.withOpacity(0.035), blurRadius: 18, offset: const Offset(0, 6))],
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 13),
                                  child: Row(
                                    children: [
                                      InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: _showCountryPicker,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 2),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Image.asset(_countryFlag, width: 26, height: 18, errorBuilder: (_, __, ___) => const Icon(Icons.flag_outlined, size: 22, color: _blue)),
                                              const SizedBox(width: 6),
                                              Text(_countryCode, style: const TextStyle(fontWeight: FontWeight.w800, color: _navy)),
                                              const SizedBox(width: 2),
                                              const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF718096)),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Container(width: 1, height: 28, color: const Color(0xFFE3EAF3)),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: TextFormField(
                                          controller: _phoneCtl,
                                          keyboardType: TextInputType.phone,
                                          textDirection: TextDirection.ltr,
                                          textAlign: TextAlign.right,
                                          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(15)],
                                          decoration: const InputDecoration(
                                            hintText: 'رقم الهاتف',
                                            hintStyle: TextStyle(color: Color(0xFF9AA6B6), fontSize: 14),
                                            border: InputBorder.none,
                                          ),
                                          validator: (value) {
                                            final phone = value?.trim() ?? '';
                                            if (phone.isEmpty) return 'يرجى إدخال رقم الهاتف';
                                            if (phone.length < 7) return 'يرجى التأكد من رقم الهاتف';
                                            return null;
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 17),
                                const _FieldLabel('البريد الإلكتروني'),
                                const SizedBox(height: 8),
                                _InputCard(
                                  controller: _emailCtl,
                                  hint: 'name@example.com',
                                  icon: Icons.mail_outline_rounded,
                                  keyboardType: TextInputType.emailAddress,
                                  textDirection: TextDirection.ltr,
                                  validator: (value) {
                                    final email = value?.trim() ?? '';
                                    if (email.isEmpty) return 'يرجى إدخال البريد الإلكتروني';
                                    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) return 'يرجى إدخال بريد إلكتروني صحيح';
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 24),
                                SizedBox(
                                  height: 56,
                                  child: ElevatedButton(
                                    onPressed: _submitting ? null : _submit,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _blue,
                                      disabledBackgroundColor: _blue.withOpacity(0.55),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
                                    ),
                                    child: _submitting
                                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.3, color: Colors.white))
                                        : const Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text('إنشاء الحساب', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                                        SizedBox(width: 9),
                                        Icon(Icons.arrow_back_rounded, size: 20),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text('لديك حساب بالفعل؟', style: TextStyle(color: Color(0xFF68758A), fontSize: 13)),
                                    TextButton(
                                      onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const Login())),
                                      style: TextButton.styleFrom(foregroundColor: _blue, padding: const EdgeInsets.symmetric(horizontal: 8)),
                                      child: const Text('تسجيل الدخول', style: TextStyle(fontWeight: FontWeight.w900)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.lock_outline_rounded, size: 14, color: _blue.withOpacity(0.7)),
                                    const SizedBox(width: 6),
                                    const Text('بياناتك محمية وتُستخدم لإنشاء حسابك فقط', style: TextStyle(fontSize: 11, color: Color(0xFF8995A7))),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF243752)),
  );
}

class _InputCard extends StatelessWidget {
  const _InputCard({
    required this.controller,
    required this.hint,
    required this.icon,
    this.keyboardType,
    this.textDirection,
    this.textCapitalization = TextCapitalization.none,
    this.validator,
  });

  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final TextInputType? keyboardType;
  final TextDirection? textDirection;
  final TextCapitalization textCapitalization;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    const navy = Color(0xFF021639);
    const blue = Color(0xFF062F81);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE3EAF3)),
        boxShadow: [BoxShadow(color: navy.withOpacity(0.035), blurRadius: 18, offset: const Offset(0, 6))],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: Row(
        children: [
          Icon(icon, color: blue.withOpacity(0.72), size: 21),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: controller,
              keyboardType: keyboardType,
              textDirection: textDirection,
              textCapitalization: textCapitalization,
              validator: validator,
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(color: Color(0xFF9AA6B6), fontSize: 14),
                border: InputBorder.none,
                errorStyle: const TextStyle(fontSize: 11),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withOpacity(0.9),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Color(0xFFE3EAF3))),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: SizedBox(width: 42, height: 42, child: Icon(icon, color: const Color(0xFF021639), size: 20)),
    ),
  );
}

class _GlowCircle extends StatelessWidget {
  const _GlowCircle({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}
