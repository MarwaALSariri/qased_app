import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'aggregator_api.dart';
import 'api_client.dart';
import 'help_centre_page.dart';
import 'login.dart';
import 'my_history.dart';
import 'my_orders.dart';
import 'notifications_page.dart';
import 'promotions_page.dart';
import 'safety_centre_page.dart';
import 'ui/fx_ui.dart';

/// Profile: shows the signed-in user's data from `GET /auth/me`
/// and lets them edit it through `PUT /auth/me`.
///
/// `/auth/me` replies `{user: {...}, permissions: [...]}`; the fields live
/// under `user` (users + user_profiles joined on the server).
class Profile extends StatefulWidget {
  const Profile({Key? key}) : super(key: key);

  @override
  State<Profile> createState() => _ProfileState();
}

class _ProfileState extends State<Profile> {
  bool _loading = true;
  bool _isLoggedIn = false;
  Map<String, dynamic> _user = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await aggregator.init();
    final prefs = await SharedPreferences.getInstance();
    final logged = aggregator.isAuthenticated || (prefs.getBool('is_logged_in') ?? false);
    if (!mounted) return;
    setState(() => _isLoggedIn = logged);
    if (!logged) {
      setState(() => _loading = false);
      return;
    }
    await _load();
  }

  Future<void> _load() async {
    try {
      final me = await api.me();
      if (!mounted) return;
      setState(() {
        _user = _extractUser(me);
        _error = null;
        _loading = false;
      });
    } on AggregatorException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.firstError;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
  }

  Map<String, dynamic> _extractUser(Map<String, dynamic> data) {
    final u = data['user'];
    if (u is Map) return Map<String, dynamic>.from(u);
    return data;
  }

  // ── Helpers ─────────────────────────────────────────────────────────────

  String _s(String key) {
    final v = _user[key];
    if (v == null) return '';
    final t = v.toString().trim();
    return t == 'null' ? '' : t;
  }

  String _displayName() {
    final full = [_s('first_name'), _s('last_name')].where((s) => s.isNotEmpty).join(' ');
    if (full.isNotEmpty) return full;
    if (_s('name').isNotEmpty) return _s('name');
    return 'مستخدم Seer';
  }

  String _memberSince() {
    final raw = _s('created_at');
    if (raw.isEmpty) return '';
    final d = DateTime.tryParse(raw.replaceFirst(' ', 'T'));
    if (d == null) return '';
    return '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
  }

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: error ? FxColors.danger : FxColors.ink,
        behavior: SnackBarBehavior.floating,
      ));
  }

  // ── Actions ─────────────────────────────────────────────────────────────

  Future<void> _logout() async {
    await api.logout();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_logged_in', false);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const Login()),
          (route) => false,
    );
  }

  void _requestAccountDeletion() {
    Share.share(
      'طلب حذف حساب Seer\n'
          'الاسم: ${_displayName()}\n'
          'الهاتف: ${_s('phone')}\n'
          'يرجى حذف حسابي وبياناتي من المنصة.',
    );
  }

  Future<void> _openEditSheet() async {
    final updated = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _EditProfileSheet(user: _user),
    );
    if (updated == null || !mounted) return;

    setState(() => _user = updated);

    // Keep the drawer header in sync.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_name', _displayName());
    if (_s('email').isNotEmpty) await prefs.setString('user_email', _s('email'));

    if (mounted) _toast('تم حفظ بياناتك');
  }

  // ── UI ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: FxColors.surface,
        body: Column(
          children: [
            FxGradientHeader(
              icon: Icons.person_rounded,
              title: 'حسابي',
              subtitle: 'بياناتك وإعدادات حسابك',
              trailing: _isLoggedIn && !_loading
                  ? IconButton(
                tooltip: 'تعديل',
                icon: const Icon(Icons.edit_rounded, color: Colors.white),
                onPressed: _openEditSheet,
              )
                  : null,
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(16), child: FxSkeletonList(count: 4));
    }
    if (!_isLoggedIn) {
      return FxEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'سجّل دخولك',
        message: 'برقم هاتفك فقط — نرسل لك رمز تحقق.',
        action: FxGradientButton(
          label: 'تسجيل الدخول',
          icon: Icons.login_rounded,
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Login())),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: FxColors.primary,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
        children: [
          _headerCard(),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text('لم تكتمل بيانات الحساب: $_error',
                style: const TextStyle(fontSize: 11.5, color: FxColors.danger)),
          ],
          const SizedBox(height: 20),
          _sectionLabel('البيانات الشخصية'),
          _detailsCard(),
          const SizedBox(height: 22),
          // _sectionLabel('خدماتي'),
          // _menuTile(Icons.inventory_2_rounded, 'شحناتي',
          //         () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyOrders()))),
          // _menuTile(Icons.history_rounded, 'السجل',
          //         () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyHistory()))),
          // _menuTile(Icons.local_offer_rounded, 'العروض',
          //         () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PromotionsPage()))),
          // _menuTile(Icons.notifications_rounded, 'الإشعارات',
          //         () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsPage()))),
          // _menuTile(Icons.shield_rounded, 'الأمان',
          //         () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SafetyCentrePage()))),
          // _menuTile(Icons.support_agent_rounded, 'المساعدة',
          //         () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpCentrePage()))),
          const SizedBox(height: 22),
          _menuTile(Icons.delete_outline_rounded, 'حذف الحساب', _requestAccountDeletion, danger: true),
          _menuTile(Icons.logout_rounded, 'تسجيل الخروج', _logout, danger: true),
        ],
      ),
    );
  }

  Widget _headerCard() {
    final name = _displayName();
    final since = _memberSince();
    final verified = _s('is_verified') == '1' || _s('phone_verified_at').isNotEmpty;
    final role = _s('role_name');

    return FxTapCard(
      onTap: _openEditSheet,
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: FxColors.grad),
            child: Center(
              child: Text(
                name.characters.first,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 22),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5, color: FxColors.ink)),
                    ),
                    if (verified) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.verified_rounded, size: 17, color: FxColors.success),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                if (_s('phone').isNotEmpty)
                  Text(_s('phone'),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 12.5, color: FxColors.muted)),
                if (role.isNotEmpty || since.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (role.isNotEmpty) _chip(role),
                      if (since.isNotEmpty) _chip('عضو منذ $since'),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.edit_rounded, size: 18, color: FxColors.primary),
        ],
      ),
    );
  }

  Widget _chip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: FxColors.tint, borderRadius: BorderRadius.circular(20)),
    child: Text(text,
        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: FxColors.primaryDark)),
  );

  Widget _sectionLabel(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 10, right: 4),
    child: Text(t, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: FxColors.muted)),
  );

  Widget _detailsCard() {
    final rows = <List<dynamic>>[
      [Icons.badge_outlined, 'الاسم الأول', _s('first_name')],
      [Icons.badge_outlined, 'اسم العائلة', _s('last_name')],
      [Icons.phone_iphone_rounded, 'رقم الهاتف', _s('phone')],
      [Icons.alternate_email_rounded, 'البريد الإلكتروني', _s('email')],
      [Icons.storefront_outlined, 'اسم النشاط', _s('company_name')],
      [Icons.location_city_rounded, 'المدينة', _s('city')],
      [Icons.home_outlined, 'العنوان', _s('address')],
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: FxColors.line),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            _detailRow(rows[i][0] as IconData, rows[i][1] as String, rows[i][2] as String,
                ltr: rows[i][1] == 'رقم الهاتف' || rows[i][1] == 'البريد الإلكتروني'),
            if (i != rows.length - 1) const Divider(height: 1, color: FxColors.line),
          ],
          const Divider(height: 1, color: FxColors.line),
          TextButton.icon(
            onPressed: _openEditSheet,
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('تعديل البيانات', style: TextStyle(fontWeight: FontWeight.w800)),
            style: TextButton.styleFrom(foregroundColor: FxColors.primary),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value, {bool ltr = false}) {
    final empty = value.isEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 19, color: FxColors.muted),
          const SizedBox(width: 11),
          Expanded(
            flex: 4,
            child: Text(label, style: const TextStyle(fontSize: 12.5, color: FxColors.muted)),
          ),
          Expanded(
            flex: 6,
            child: Text(
              empty ? 'غير مضاف' : value,
              textAlign: TextAlign.left,
              textDirection: ltr && !empty ? TextDirection.ltr : null,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: empty ? FontWeight.w500 : FontWeight.w700,
                color: empty ? FxColors.muted.withOpacity(.7) : FxColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _menuTile(IconData icon, String label, VoidCallback onTap, {bool danger = false}) {
    final color = danger ? FxColors.danger : FxColors.ink;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FxTapCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: danger ? FxColors.danger : FxColors.muted),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color))),
            Icon(Icons.chevron_left_rounded, color: FxColors.muted.withOpacity(.6)),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════
// Edit sheet — returns the updated user map on success, null on cancel.
// ═════════════════════════════════════════════════════════════════════════

class _EditProfileSheet extends StatefulWidget {
  final Map<String, dynamic> user;
  const _EditProfileSheet({required this.user});

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _first;
  late final TextEditingController _last;
  late final TextEditingController _email;
  late final TextEditingController _company;
  late final TextEditingController _city;
  late final TextEditingController _address;

  bool _saving = false;
  Map<String, String> _serverErrors = {};

  String _v(String k) {
    final v = widget.user[k];
    return v == null || v.toString() == 'null' ? '' : v.toString();
  }

  @override
  void initState() {
    super.initState();
    _first = TextEditingController(text: _v('first_name'));
    _last = TextEditingController(text: _v('last_name'));
    _email = TextEditingController(text: _v('email'));
    _company = TextEditingController(text: _v('company_name'));
    _city = TextEditingController(text: _v('city'));
    _address = TextEditingController(text: _v('address'));
  }

  @override
  void dispose() {
    for (final c in [_first, _last, _email, _company, _city, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _serverErrors = {});
    if (!(_form.currentState?.validate() ?? false)) return;

    setState(() => _saving = true);
    try {
      final res = await api.updateMe({
        'first_name': _first.text.trim(),
        'last_name': _last.text.trim(),
        'email': _email.text.trim(),
        'company_name': _company.text.trim(),
        'city': _city.text.trim(),
        'address': _address.text.trim(),
      });
      final u = res['user'];
      final updated = u is Map
          ? Map<String, dynamic>.from(u)
          : {
        ...widget.user,
        'first_name': _first.text.trim(),
        'last_name': _last.text.trim(),
        'email': _email.text.trim(),
        'company_name': _company.text.trim(),
        'city': _city.text.trim(),
        'address': _address.text.trim(),
      };
      if (mounted) Navigator.of(context).pop(updated);
    } on AggregatorException catch (e) {
      if (!mounted) return;
      final errs = <String, String>{};
      e.errors.forEach((k, v) {
        errs[k] = v is List && v.isNotEmpty ? v.first.toString() : v.toString();
      });
      setState(() {
        _saving = false;
        _serverErrors = errs;
      });
      if (errs.isEmpty) _snack(e.firstError);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('تعذر الحفظ: ${e.toString().replaceAll('Exception: ', '')}');
    }
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  String? _arabicServerError(String key) {
    final m = _serverErrors[key];
    if (m == null) return null;
    final l = m.toLowerCase();
    if (l.contains('already used')) return 'هذا البريد مستخدم في حساب آخر';
    if (l.contains('invalid email')) return 'صيغة البريد غير صحيحة';
    if (l.contains('required')) return 'هذا الحقل مطلوب';
    if (l.contains('max')) return 'النص أطول من المسموح';
    return m;
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(color: FxColors.line, borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text('تعديل بياناتي',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: FxColors.ink)),
                  const SizedBox(height: 4),
                  const Text('رقم الهاتف هو وسيلة الدخول ولا يمكن تغييره من هنا.',
                      style: TextStyle(fontSize: 11.5, color: FxColors.muted)),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _field(_first, 'الاسم الأول', Icons.badge_outlined, 'first_name',
                            validator: (v) => (v ?? '').trim().isEmpty ? 'الاسم الأول مطلوب' : null),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: _field(_last, 'اسم العائلة', Icons.badge_outlined, 'last_name')),
                    ],
                  ),
                  _readOnlyPhone(),
                  _field(_email, 'البريد الإلكتروني', Icons.alternate_email_rounded, 'email',
                      keyboard: TextInputType.emailAddress, ltr: true, validator: (v) {
                        final t = (v ?? '').trim();
                        if (t.isEmpty) return null;
                        return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'صيغة البريد غير صحيحة';
                      }),
                  _field(_company, 'اسم النشاط (اختياري)', Icons.storefront_outlined, 'company_name'),
                  _field(_city, 'المدينة', Icons.location_city_rounded, 'city'),
                  _field(_address, 'العنوان', Icons.home_outlined, 'address', maxLines: 2),
                  const SizedBox(height: 8),
                  FxGradientButton(
                    label: 'حفظ التغييرات',
                    icon: Icons.check_rounded,
                    busy: _saving,
                    onPressed: _saving ? null : _save,
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('إلغاء', style: TextStyle(color: FxColors.muted)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _readOnlyPhone() => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextFormField(
      initialValue: _v('phone'),
      enabled: false,
      textDirection: TextDirection.ltr,
      decoration: _decoration('رقم الهاتف', Icons.phone_iphone_rounded)
          .copyWith(suffixIcon: const Icon(Icons.lock_outline_rounded, size: 18)),
    ),
  );

  Widget _field(
      TextEditingController c,
      String label,
      IconData icon,
      String key, {
        String? Function(String?)? validator,
        TextInputType? keyboard,
        bool ltr = false,
        int maxLines = 1,
      }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        keyboardType: keyboard,
        maxLines: maxLines,
        textDirection: ltr ? TextDirection.ltr : null,
        validator: validator,
        decoration: _decoration(label, icon).copyWith(errorText: _arabicServerError(key)),
      ),
    );
  }

  InputDecoration _decoration(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, size: 20),
    filled: true,
    fillColor: FxColors.surface,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: FxColors.primary, width: 1.4),
    ),
  );
}