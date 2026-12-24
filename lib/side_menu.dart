
import 'package:flutter/material.dart';

import 'package:qased_app/my_history.dart';
import 'package:qased_app/my_orders.dart';
import 'package:qased_app/notifications_page.dart';
import 'package:qased_app/profile.dart';
import 'package:qased_app/promotions_page.dart';
import 'package:qased_app/safety_centre_page.dart';
import 'package:qased_app/help_centre_page.dart';

class SideMenu extends StatelessWidget {
  final bool isLoggedIn;
  final String? userName;
  final String? userPhone;

  final VoidCallback onLogout;
  final VoidCallback onLogin;
  final Function(String) onItemTap;

   SideMenu({
    super.key,
    required this.isLoggedIn,
    this.userName,
    this.userPhone,
    required this.onLogout,
    required this.onLogin,
    required this.onItemTap,
  });

  // Qased brand colors
  static const Color _primary = Color(0xFF02C484);
  static const Color _dark = Color(0xFF02754F);
  static const Color _mint = Color(0xFFBDF5E3);
  static const Color _background = Color(0xFFF1FBF6);
  static const Color _surface = Colors.white;
  static const Color _text = Color(0xFF183D30);
  static const Color _muted = Color(0xFF82958C);
  static const Color _line = Color(0xFFE3F2EA);

  void _navigate(
      BuildContext context,
      Widget? page,
      String itemName,
      ) {
    final navigator = Navigator.of(context);

    // Close the drawer first.
    navigator.pop();

    if (page == null) {
      onItemTap(itemName);
      return;
    }

    // Navigate after the drawer animation starts.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => page,
        ),
      );

      onItemTap(itemName);
    });
  }

  @override
  Widget build(BuildContext context) {
    _drawerContext = context;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Drawer(
        width: MediaQuery.sizeOf(context).width * 0.86,
        backgroundColor: _background,
        elevation: 10,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.horizontal(
            left: Radius.circular(28),
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(context),

              const SizedBox(height: 18),

              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 17),
                  children: [
                    _sectionTitle(
                      'القائمة الرئيسية',
                      Icons.grid_view_rounded,
                    ),

                    _menuItem(
                      context: context,
                      icon: Icons.home_rounded,
                      title: 'الرئيسية',
                      subtitle: 'استكشف خدمات قاصد',
                      onTap: () => _navigate(
                        context,
                        null,
                        'home',
                      ),
                    ),

                    if (isLoggedIn) ...[
                      const SizedBox(height: 19),

                      _sectionTitle(
                        'حسابي وشحناتي',
                        Icons.person_outline_rounded,
                      ),

                      _menuItem(
                        context: context,
                        icon: Icons.person_outline_rounded,
                        title: 'حسابي',
                        subtitle: 'معلوماتك وإعدادات حسابك',
                        onTap: () => _navigate(
                          context,
                          const Profile(),
                          'profile',
                        ),
                      ),

                      _menuItem(
                        context: context,
                        icon: Icons.inventory_2_outlined,
                        title: 'شحناتي',
                        subtitle: 'تابع شحناتك وطلباتك',
                        onTap: () => _navigate(
                          context,
                          const MyOrders(),
                          'orders',
                        ),
                      ),

                      _menuItem(
                        context: context,
                        icon: Icons.history_rounded,
                        title: 'السجل',
                        subtitle: 'الشحنات والعمليات السابقة',
                        onTap: () => _navigate(
                          context,
                          const MyHistory(),
                          'history',
                        ),
                      ),

                      _menuItem(
                        context: context,
                        icon: Icons.local_offer_outlined,
                        title: 'العروض',
                        subtitle: 'عروض وخصومات قاصد',
                        iconColor: const Color(0xFFE69B35),
                        onTap: () => _navigate(
                          context,
                          const PromotionsPage(),
                          'promotions',
                        ),
                      ),

                      _menuItem(
                        context: context,
                        icon: Icons.notifications_none_rounded,
                        title: 'الإشعارات',
                        subtitle: 'تابع آخر التحديثات',
                        onTap: () => _navigate(
                          context,
                          const NotificationsPage(),
                          'notifications',
                        ),
                      ),

                      const SizedBox(height: 19),

                      _sectionTitle(
                        'الدعم والأمان',
                        Icons.shield_outlined,
                      ),

                      _menuItem(
                        context: context,
                        icon: Icons.shield_outlined,
                        title: 'مركز الأمان',
                        subtitle: 'سلامتك وخصوصيتك أولويتنا',
                        onTap: () => _navigate(
                          context,
                          const SafetyCentrePage(),
                          'safety',
                        ),
                      ),

                      _menuItem(
                        context: context,
                        icon: Icons.support_agent_rounded,
                        title: 'مركز المساعدة',
                        subtitle: 'نحن هنا لمساعدتك',
                        onTap: () => _navigate(
                          context,
                          const HelpCentrePage(),
                          'help',
                        ),
                      ),
                    ],

                    const SizedBox(height: 22),

                    if (isLoggedIn)
                      _buildLogoutButton()
                    else
                      _buildLoginButton(),

                    const SizedBox(height: 25),

                    _buildFooter(),

                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // Header
  // ------------------------------------------------------------

  Widget _buildHeader(BuildContext context) {
    final displayName = (userName ?? '').trim();
    final displayPhone = (userPhone ?? '').trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(21, 18, 21, 25),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _primary,
            _dark,
          ],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                child: const Icon(
                  Icons.local_shipping_rounded,
                  color: Colors.white,
                  size: 27,
                ),
              ),

              const SizedBox(width: 12),

              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'QASED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.5,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'قاصد .. نوصلك أينما كنت',
                      style: TextStyle(
                        color: Color(0xFFD8FFF0),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),

              IconButton(
                tooltip: 'إغلاق القائمة',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                ),
              ),
            ],
          ),

          const SizedBox(height: 26),

          Row(
            children: [
              Container(
                width: 57,
                height: 57,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(19),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.10),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Icon(
                  isLoggedIn
                      ? Icons.person_rounded
                      : Icons.person_outline_rounded,
                  color: _dark,
                  size: 32,
                ),
              ),

              const SizedBox(width: 13),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isLoggedIn
                          ? (displayName.isNotEmpty
                          ? displayName
                          : 'مرحباً بك')
                          : 'أهلاً بك في قاصد',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),

                    const SizedBox(height: 6),

                    Text(
                      isLoggedIn
                          ? (displayPhone.isNotEmpty
                          ? displayPhone
                          : 'حسابك الشخصي')
                          : 'سجّل الدخول وابدأ رحلتك',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFD8FFF0),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              if (isLoggedIn)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        color: Colors.white,
                        size: 14,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'نشط',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // Section title
  // ------------------------------------------------------------

  Widget _sectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(
        right: 5,
        bottom: 10,
      ),
      child: Row(
        children: [
          Icon(
            icon,
            color: _dark,
            size: 16,
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: _dark,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // Menu item
  // ------------------------------------------------------------

  Widget _menuItem({
    required BuildContext context,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    String? subtitle,
    Color iconColor = _dark,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: _surface,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(17),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: _line),
            ),
            child: Row(
              children: [
                Container(
                  width: 43,
                  height: 43,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    icon,
                    color: iconColor,
                    size: 22,
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: _text,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const Icon(
                  Icons.chevron_left_rounded,
                  color: Color(0xFFA5B7AD),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // Login / Logout
  // ------------------------------------------------------------

  Widget _buildLogoutButton() {
    return SizedBox(
      width: double.infinity,
      height: 53,
      child: OutlinedButton.icon(
        onPressed: onLogout,
        icon: const Icon(
          Icons.logout_rounded,
          size: 20,
        ),
        label: const Text(
          'تسجيل الخروج',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFD94A58),
          backgroundColor: const Color(0xFFFFF5F5),
          side: const BorderSide(
            color: Color(0xFFF1D1D4),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  Widget _buildLoginButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton.icon(
        onPressed: () {
          Navigator.of(_drawerContext).pop();
          onLogin();
        },
        icon: const Icon(
          Icons.login_rounded,
          size: 20,
        ),
        label: const Text(
          'تسجيل الدخول',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
        style: ElevatedButton.styleFrom(
          foregroundColor: Colors.white,
          backgroundColor: _primary,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  late BuildContext _drawerContext;

  // ------------------------------------------------------------
  // Footer
  // ------------------------------------------------------------

  Widget _buildFooter() {
    return Column(
      children: [
        Container(
          height: 1,
          color: _line,
        ),

        const SizedBox(height: 18),

        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.local_shipping_rounded,
              color: _primary,
              size: 17,
            ),
            SizedBox(width: 7),
            Text(
              'QASED',
              style: TextStyle(
                color: _dark,
                fontSize: 14,
                fontWeight: FontWeight.w900,
                letterSpacing: 2.5,
              ),
            ),
          ],
        ),

        const SizedBox(height: 6),

        const Text(
          'أسرع .. أسهل .. أقرب إليك',
          style: TextStyle(
            color: _muted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),

        const SizedBox(height: 8),

        const Text(
          'Version 1.0.0',
          style: TextStyle(
            color: Color(0xFFABBAB1),
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}
