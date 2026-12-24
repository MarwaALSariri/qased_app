import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'login.dart'; // CHANGE if your login file has another name

Widget _loginScreen() => const Login();

/// The order screen that asked for login, so we can return to it.
Route<dynamic>? _returnTo;

/// Call after the OTP is verified and user_phone is saved, before going home.
/// Returns true if login was opened from an order: the order screen is then
/// shown again, and you should not navigate to home.
bool finishLogin(BuildContext context) {
  final target = _returnTo;
  _returnTo = null;
  if (target == null || !target.isActive) return false;
  Navigator.of(context).popUntil((route) => route == target);
  return true;
}

/// Both keys are saved by the login screen after the OTP is verified.
/// Logout must clear at least one of them.
Future<bool> isLoggedIn() async {
  final prefs = await SharedPreferences.getInstance();
  return (prefs.getBool('is_logged_in') ?? false) &&
      (prefs.getString('user_phone') ?? '').trim().isNotEmpty;
}

/// Returns true when the user is signed in. Otherwise asks them to sign in,
/// opens the login screen, and checks again when they come back.
Future<bool> ensureLoggedIn(BuildContext context) async {
  if (await isLoggedIn()) return true;
  if (!context.mounted) return false;

  final wantsLogin = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _LoginRequiredSheet(),
  );
  if (wantsLogin != true || !context.mounted) return false;

  _returnTo = ModalRoute.of(context);
  await Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => _loginScreen()),
  );
  return isLoggedIn();
}

class _LoginRequiredSheet extends StatelessWidget {
  const _LoginRequiredSheet();

  static const Color _primary = Color(0xFF02C484);
  static const Color _navy = Color(0xFF02754F);
  static const Color _textSecondary = Color(0xFF71877D);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded, size: 52, color: _primary),
              const SizedBox(height: 16),
              const Text(
                'سجّل الدخول للمتابعة',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _navy),
              ),
              const SizedBox(height: 10),
              const Text(
                'يجب تسجيل الدخول لإكمال طلب التوصيل. ستبقى تفاصيل شحنتك محفوظة.',
                textAlign: TextAlign.center,
                style: TextStyle(height: 1.6, color: _textSecondary),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('تسجيل الدخول', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('لاحقاً', style: TextStyle(color: _textSecondary)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}