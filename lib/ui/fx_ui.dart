import 'dart:math' as math;

import 'package:flutter/material.dart';

/// ════════════════════════════════════════════════════════════════════════
/// Seer design system.
///
/// One idea carries the brand: a parcel is something *on a route*. The only
/// loud element is the header's route line — a dashed track with an orange
/// dot moving along it, the same motif as the web portal's sign-in page.
/// Everything else stays quiet: flat white cards with a hairline border, one
/// solid primary button style, and orange reserved for things that are
/// actually moving.
///
/// Public class names and constructors are unchanged from the previous kit,
/// so every screen picks up the new look without edits.
/// ════════════════════════════════════════════════════════════════════════

class FxColors {
  /// Gulf teal — primary actions, links, selected states.
  static const primary = Color(0xFF02c484);
  static const primaryDark = Color(0xFF02754F);

  /// Light tint of [primary] for selected backgrounds and icon wells.
  static const tint = Color(0xFFE3F1F2);

  /// Signal orange — reserved for movement: live status, the route dot,
  /// the destination pin. Never for decoration.
  static const accent = Color(0xFFFF6A00);
  static const signal = accent;

  static const success = Color(0xFF1F9254);
  static const warning = Color(0xFFC77700);
  static const danger = Color(0xFFC81E3A);

  /// Ink — body text and the dark header.
  static const ink = Color(0xFF10182B);
  static const muted = Color(0xFF6B7480);
  static const line = Color(0xFFDCE1DD);

  /// App background — a cool mist, so white cards read as raised without shadows.
  static const surface = Color(0xFFF1F3F1);

  /// Kept for older call sites (avatars). A restrained ink → teal blend.
  static const grad = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [ink, primaryDark],
  );
}

/// Maps a platform shipment status to an icon, colour and Arabic label.
class FxStatus {
  final IconData icon;
  final Color color;
  final String label;

  /// Whether the parcel is still moving — the only case that animates.
  final bool live;

  const FxStatus(this.icon, this.color, this.label, {this.live = false});

  static FxStatus of(String? raw) {
    switch ((raw ?? '').toLowerCase()) {
      case 'delivered':
        return const FxStatus(Icons.check_circle_rounded, FxColors.success, 'تم التسليم');
      case 'in_transit':
      case 'in transit':
        return const FxStatus(Icons.local_shipping_rounded, FxColors.accent, 'في الطريق', live: true);
      case 'out_for_delivery':
        return const FxStatus(Icons.delivery_dining_rounded, FxColors.accent, 'مع المندوب', live: true);
      case 'picked_up':
        return const FxStatus(Icons.inventory_2_rounded, FxColors.accent, 'تم الاستلام', live: true);
      case 'pending':
      case 'saved':
        return const FxStatus(Icons.schedule_rounded, FxColors.warning, 'بانتظار التأكيد');
      case 'cancelled':
        return const FxStatus(Icons.cancel_rounded, FxColors.danger, 'ملغاة');
      case 'returned':
        return const FxStatus(Icons.undo_rounded, FxColors.danger, 'مُرتجعة');
      case 'failed':
        return const FxStatus(Icons.error_rounded, FxColors.danger, 'تعذّر التسليم');
      default:
        return const FxStatus(Icons.sync_rounded, FxColors.primary, 'قيد المعالجة', live: true);
    }
  }
}

bool _reduceMotion(BuildContext context) =>
    MediaQuery.maybeOf(context)?.disableAnimations ?? false;

/// A short, subtle entrance for list rows. Deliberately small (8px, 260ms)
/// so lists settle quickly instead of performing.
class FxFadeIn extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration duration;
  final double offsetY;

  const FxFadeIn({
    Key? key,
    required this.child,
    this.index = 0,
    this.duration = const Duration(milliseconds: 260),
    this.offsetY = 8,
  }) : super(key: key);

  @override
  State<FxFadeIn> createState() => _FxFadeInState();
}

class _FxFadeInState extends State<FxFadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    final delay = Duration(milliseconds: math.min(widget.index * 40, 240));
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion(context)) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(offset: Offset(0, widget.offsetY * (1 - _a.value)), child: child),
      ),
      child: widget.child,
    );
  }
}

/// A dot with a soft expanding halo — only for shipments still moving.
class FxPulseDot extends StatefulWidget {
  final Color color;
  final double size;

  const FxPulseDot({Key? key, required this.color, this.size = 8}) : super(key: key);

  @override
  State<FxPulseDot> createState() => _FxPulseDotState();
}

class _FxPulseDotState extends State<FxPulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color),
    );
    if (_reduceMotion(context)) {
      return SizedBox(width: widget.size * 3, height: widget.size * 3, child: Center(child: dot));
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) {
        final t = Curves.easeOut.transform(_c.value);
        return SizedBox(
          width: widget.size * 3,
          height: widget.size * 3,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: widget.size + widget.size * 2 * t,
                height: widget.size + widget.size * 2 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color.withOpacity((1 - t) * 0.3),
                ),
              ),
              dot,
            ],
          ),
        );
      },
    );
  }
}

/// Status pill: tinted background, coloured dot, short label.
class FxStatusChip extends StatelessWidget {
  final String? status;
  const FxStatusChip({Key? key, required this.status}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final s = FxStatus.of(status);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 11, 4),
      decoration: BoxDecoration(
        color: s.color.withOpacity(.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (s.live)
            FxPulseDot(color: s.color, size: 6)
          else
            Container(
              width: 6,
              height: 6,
              margin: const EdgeInsets.all(6),
              decoration: BoxDecoration(shape: BoxShape.circle, color: s.color),
            ),
          const SizedBox(width: 2),
          Text(
            s.label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: s.color, height: 1.2),
          ),
        ],
      ),
    );
  }
}

/// Flat white card with a hairline border. Pressing tightens the border to
/// the primary colour and scales a touch — feedback without shadows.
class FxTapCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  const FxTapCard({
    Key? key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  }) : super(key: key);

  @override
  State<FxTapCard> createState() => _FxTapCardState();
}

class _FxTapCardState extends State<FxTapCard> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => _set(true),
    onTapUp: (_) => _set(false),
    onTapCancel: () => _set(false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: _down ? 0.985 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: widget.padding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: _down ? FxColors.primary.withOpacity(.45) : FxColors.line,
          ),
        ),
        child: widget.child,
      ),
    ),
  );
}

/// The one primary button: solid teal, white label, with a busy state.
/// (Name kept from the previous kit for compatibility — it's no longer a gradient.)
class FxGradientButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;

  const FxGradientButton({
    Key? key,
    required this.label,
    this.icon,
    this.onPressed,
    this.busy = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          backgroundColor: FxColors.primary,
          disabledBackgroundColor: FxColors.primary.withOpacity(.35),
          foregroundColor: Colors.white,
          disabledForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            else if (icon != null)
              Icon(icon, size: 19),
            if (busy || icon != null) const SizedBox(width: 8),
            Text(busy ? 'لحظة…' : label),
          ],
        ),
      ),
    );
  }
}

/// Placeholder rows while content loads.
class FxSkeletonList extends StatefulWidget {
  final int count;
  const FxSkeletonList({Key? key, this.count = 4}) : super(key: key);

  @override
  State<FxSkeletonList> createState() => _FxSkeletonListState();
}

class _FxSkeletonListState extends State<FxSkeletonList> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  // Inside a scroll view (that never scrolls) so extra placeholder rows are
  // simply cut off on short screens instead of overflowing.
  Widget build(BuildContext context) => SingleChildScrollView(
    physics: const NeverScrollableScrollPhysics(),
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Column(
        children: List.generate(
          widget.count,
              (i) => Container(
            height: 76,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment(-1 + (_c.value * 2), 0),
                end: Alignment(1 + (_c.value * 2), 0),
                colors: const [Color(0xFFE6EAE7), Color(0xFFF7F8F7), Color(0xFFE6EAE7)],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Empty or error state: what's here (nothing yet), and what to do next.
class FxEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  const FxEmptyState({
    Key? key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: FxColors.tint),
            child: Icon(icon, size: 32, color: FxColors.primary),
          ),
          const SizedBox(height: 18),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: FxColors.ink)),
          const SizedBox(height: 6),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, height: 1.6, color: FxColors.muted)),
          if (action != null) ...[
            const SizedBox(height: 22),
            action!,
          ],
        ],
      ),
    ),
  );
}

/// Screen header: dark ink panel with the route line along its bottom edge.
/// (Name kept for compatibility — it's no longer a gradient.)
class FxGradientHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? trailing;

  const FxGradientHeader({
    Key? key,
    required this.title,
    this.subtitle,
    required this.icon,
    this.trailing,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Container(
      decoration: const BoxDecoration(
        color: FxColors.ink,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (canPop)
                    IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      tooltip: 'رجوع',
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(icon, color: Colors.white.withOpacity(.75), size: 22),
                    ),
                  const Spacer(),
                  if (trailing != null) trailing!,
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                child: Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                  child: Text(
                    subtitle!,
                    style: TextStyle(color: Colors.white.withOpacity(.66), fontSize: 14),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 18, 8, 20),
                child: FxRouteLine(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The brand motif: a dashed track with an orange dot travelling along it.
/// Static (dot parked at the end) when the system asks for reduced motion.
class FxRouteLine extends StatefulWidget {
  final Color trackColor;
  const FxRouteLine({Key? key, this.trackColor = const Color(0x40FFFFFF)}) : super(key: key);

  @override
  State<FxRouteLine> createState() => _FxRouteLineState();
}

class _FxRouteLineState extends State<FxRouteLine> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
  AnimationController(vsync: this, duration: const Duration(milliseconds: 3600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = _reduceMotion(context);
    return SizedBox(
      height: 10,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(
          painter: _RoutePainter(
            progress: reduce ? 1 : Curves.easeInOut.transform(_c.value),
            track: widget.trackColor,
            rtl: Directionality.of(context) == TextDirection.rtl,
          ),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  final double progress;
  final Color track;
  final bool rtl;
  _RoutePainter({required this.progress, required this.track, required this.rtl});

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final dash = Paint()
      ..color = track
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    const dashW = 6.0, gap = 6.0;
    for (double x = 0; x < size.width; x += dashW + gap) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + dashW, size.width), y), dash);
    }
    // origin + destination markers
    final end = Paint()..color = track;
    canvas.drawCircle(Offset(0, y), 3, end);
    canvas.drawCircle(Offset(size.width, y), 3, end);

    // travelling dot — moves in reading direction
    final t = rtl ? 1 - progress : progress;
    final dx = size.width * t;
    canvas.drawCircle(Offset(dx, y), 8, Paint()..color = FxColors.accent.withOpacity(.25));
    canvas.drawCircle(Offset(dx, y), 4.5, Paint()..color = FxColors.accent);
  }

  @override
  bool shouldRepaint(covariant _RoutePainter old) =>
      old.progress != progress || old.track != track || old.rtl != rtl;
}