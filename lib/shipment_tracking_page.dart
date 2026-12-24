import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'aggregator_api.dart';
import 'api_client.dart';
import 'help_centre_page.dart';
import 'invoice_page.dart';
import 'safety_centre_page.dart';
import 'ui/fx_ui.dart';


class ShipmentTrackingPage extends StatefulWidget {
  final String fxReference;
  const ShipmentTrackingPage({Key? key, required this.fxReference}) : super(key: key);

  @override
  State<ShipmentTrackingPage> createState() => _ShipmentTrackingPageState();
}

class _ShipmentTrackingPageState extends State<ShipmentTrackingPage> {
  bool _loading = true;
  bool _syncing = false;
  String? _error;
  Map<String, dynamic>? _shipment;
  List<dynamic> _history = [];
  Map<String, dynamic>? _rating;

  bool _resending = false;

  int _starsPicked = 0;
  final _commentCtl = TextEditingController();
  bool _submittingRating = false;

  // Lives as long as the page: the cancel dialog is still animating out after
  // it is popped, so a controller disposed right then crashed the screen.
  final _cancelReasonCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentCtl.dispose();
    _cancelReasonCtl.dispose();
    super.dispose();
  }

  String get _status => (_shipment?['fx_status'] ?? _shipment?['status'] ?? '').toString().toLowerCase();
  bool get _isDelivered => _status == 'delivered';
  bool get _isTerminalBad =>
      ['cancelled', 'returned', 'failed'].contains(_status) ||
          (_shipment?['cancelled_at'] ?? '').toString().isNotEmpty;
  bool get _isEarly => _status.isEmpty || _status == 'pending' || _status == 'saved';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await api.getShipment(widget.fxReference);
      final history = (s['tracking_history'] as List?) ?? const [];

      Map<String, dynamic>? rating;
      final status = (s['fx_status'] ?? s['status'] ?? '').toString().toLowerCase();
      if (status == 'delivered') {
        try {
          rating = await api.getRating(widget.fxReference);
        } catch (_) {
          // No rating yet, or the call failed — the stars just start empty.
        }
      }

      if (!mounted) return;
      setState(() {
        _shipment = s;
        _history = history;
        _rating = rating;
        // PHP/PDO sends numbers as strings ("4") — `as int?` threw here.
        _starsPicked = int.tryParse('${rating?['rating'] ?? ''}') ?? 0;
        _commentCtl.text = (rating?['comment'] ?? '').toString();
        _loading = false;
      });
    } on AggregatorException catch (e) {
      debugPrint('❌ [Tracking] load ${widget.fxReference} → HTTP ${e.statusCode}: ${e.message}');
      if (!mounted) return;
      setState(() {
        _error = e.statusCode == 403
            ? 'لا تملك صلاحية عرض هذه الشحنة.'
            : e.statusCode == 404
            ? 'لم نجد الشحنة ${widget.fxReference}.'
            : e.firstError;
        _loading = false;
      });
    } catch (e, st) {
      debugPrint('❌ [Tracking] load ${widget.fxReference} crashed: $e\n$st');
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _loading = false;
      });
    }
  }

  /// Pulls the latest tracking from the carrier (shipments/tracking), then
  /// reloads. [announce] shows how many new updates arrived.
  Future<void> _sync({bool announce = false}) async {
    setState(() => _syncing = true);
    String? note;
    try {
      final r = await api.trackShipment(widget.fxReference);
      final n = int.tryParse('${r['synced_events'] ?? 0}') ?? 0;
      note = n > 0 ? 'وصلت $n تحديثات جديدة من شركة التوصيل' : 'لا توجد تحديثات جديدة';
    } on AggregatorException catch (e) {
      debugPrint('❌ [Tracking] sync ${widget.fxReference} → HTTP ${e.statusCode}: ${e.message}');
      note = e.statusCode == 409
          ? 'الشحنة لم تصل لشركة التوصيل بعد، لا يوجد تتبع.'
          : 'تعذر جلب التتبع من شركة التوصيل: ${e.firstError}';
    } catch (e) {
      debugPrint('❌ [Tracking] sync ${widget.fxReference} crashed: $e');
      note = 'تعذر الاتصال بشركة التوصيل الآن';
    }
    await _load();
    if (!mounted) return;
    setState(() => _syncing = false);
    if (announce && note != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
    }
  }

  // ── Invoice (after delivery) ──────────────────────────────────────────────
  bool _openingInvoice = false;

  /// Opens the invoice inside the app (view, download PDF, print).
  void _viewInvoice() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => InvoicePage(fxReference: widget.fxReference)),
    );
  }

  /// Opens the carrier's invoice (services/invoice/{code}) in the browser.
  Future<void> _openInvoice() async {
    setState(() => _openingInvoice = true);
    try {
      final url = await api.invoiceUrl(widget.fxReference);
      if (!mounted) return;
      if (url == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الفاتورة غير متاحة بعد لهذه الشحنة.')),
        );
        return;
      }
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر فتح الفاتورة: $url')));
      }
    } on AggregatorException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر جلب الفاتورة: ${e.firstError}')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر جلب الفاتورة: $e')));
    } finally {
      if (mounted) setState(() => _openingInvoice = false);
    }
  }

  // ── Cancel ──────────────────────────────────────────────────────────────
  bool _cancelling = false;
  static const _cancelWindow = Duration(hours: 24);

  DateTime? get _createdAt =>
      DateTime.tryParse((_shipment?['created_at'] ?? '').toString().replaceFirst(' ', 'T'));

  /// Before pickup (carrier status 1 "Saved", or not yet with the carrier)
  /// and within 24 hours of booking — the carriers refuse anything later.
  bool get _canCancel {
    final s = _shipment;
    if (s == null || _isTerminalBad || _isDelivered) return false;
    final carrierStatus = int.tryParse('${s['carrier_status_id'] ?? ''}');
    final notPickedUp = (s['carrier_code'] ?? '').toString().isEmpty || carrierStatus == null || carrierStatus <= 1;
    final created = _createdAt;
    final inWindow = created == null || DateTime.now().difference(created) < _cancelWindow;
    return notPickedUp && inWindow;
  }

  String get _cancelHint {
    final created = _createdAt;
    if (created != null && DateTime.now().difference(created) >= _cancelWindow) {
      return 'انتهت مدة الإلغاء (24 ساعة من وقت الطلب).';
    }
    return 'الإلغاء متاح فقط قبل استلام شركة التوصيل للشحنة.';
  }

  Future<void> _cancel() async {
    final reasonCtl = _cancelReasonCtl..clear();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إلغاء الشحنة؟'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('سيتم إلغاء الطلب لدى شركة التوصيل أيضًا. لا يمكن التراجع عن ذلك.',
                    style: TextStyle(fontSize: 13, height: 1.5)),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtl,
                  decoration: const InputDecoration(
                    labelText: 'سبب الإلغاء (اختياري)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: FxColors.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إلغاء الشحنة'),
            ),
          ],
        ),
      ),
    );
    final reason = reasonCtl.text.trim();
    if (ok != true || !mounted) return;

    setState(() => _cancelling = true);
    try {
      await api.cancelShipment(widget.fxReference, reason: reason.isEmpty ? 'ألغاه العميل من التطبيق' : reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إلغاء الشحنة')));
      await _load();
    } on AggregatorException catch (e) {
      if (!mounted) return;
      final m = e.message.toLowerCase();
      final text = m.contains('24 hours') || m.contains('within')
          ? 'انتهت مدة الإلغاء (24 ساعة من وقت الطلب).'
          : m.contains('could not cancel') || m.contains('only saved')
          ? 'لا يمكن الإلغاء: شركة التوصيل استلمت الشحنة أو بدأت بتجهيزها.'
          : m.contains('already cancelled')
          ? 'الشحنة ملغاة مسبقًا.'
          : e.firstError;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الإلغاء: $e')));
    } finally {
      if (mounted) setState(() => _cancelling = false);
    }
  }

  /// «تحديث التتبع» and «إلغاء الشحنة».
  Widget _actionsCard() => FxTapCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _syncing ? null : () => _sync(announce: true),
                icon: _syncing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location_rounded, size: 18),
                label: const Text('تحديث التتبع'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: FxColors.primary,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            if (!_isTerminalBad && !_isDelivered) ...[
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: (_canCancel && !_cancelling) ? _cancel : null,
                  icon: _cancelling
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text('إلغاء الشحنة'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: FxColors.danger,
                    side: BorderSide(color: _canCancel ? FxColors.danger : FxColors.line),
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (!_isTerminalBad && !_isDelivered) ...[
          const SizedBox(height: 8),
          Text(
            _canCancel ? 'يمكنك الإلغاء خلال 24 ساعة من الطلب وقبل استلام الشحنة.' : _cancelHint,
            style: const TextStyle(fontSize: 11.5, color: FxColors.muted),
          ),
        ],
      ],
    ),
  );

  /// Saved in FictionX but not accepted by the carrier yet (no tracking code).
  bool get _notWithCarrier {
    final s = _shipment;
    if (s == null || _isTerminalBad || (s['cancelled_at'] ?? '').toString().isNotEmpty) return false;
    return (s['carrier_code'] ?? '').toString().trim().isEmpty;
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    try {
      await api.resendShipment(widget.fxReference);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم إرسال الشحنة لشركة التوصيل')));
      await _load();
    } on AggregatorException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.firstError)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Widget _pendingCarrierCard() => FxTapCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.schedule_send_rounded, color: FxColors.warning),
            SizedBox(width: 10),
            Expanded(
              child: Text('لم تُرسل لشركة التوصيل بعد',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'الطلب محفوظ لدينا، لكن شركة التوصيل لم تستلمه. يمكنك إعادة المحاولة الآن.',
          style: TextStyle(fontSize: 12.5, color: FxColors.muted, height: 1.5),
        ),
        const SizedBox(height: 12),
        FxGradientButton(
          label: 'إعادة الإرسال لشركة التوصيل',
          icon: Icons.send_rounded,
          busy: _resending,
          onPressed: _resending ? null : _resend,
        ),
      ],
    ),
  );

  Future<void> _submitRating() async {
    if (_starsPicked == 0) return;
    setState(() => _submittingRating = true);
    try {
      final r = await api.rateShipment(
        widget.fxReference,
        rating: _starsPicked,
        comment: _commentCtl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _rating = r;
        _submittingRating = false;
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('وصلنا تقييمك، شكرًا')));
    } catch (e) {
      if (!mounted) return;
      setState(() => _submittingRating = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('لم يُرسل التقييم: $e')));
    }
  }

  void _shareTrip() {
    final s = _shipment;
    if (s == null) return;
    final label = (s['status_ar'] ?? s['status_en'] ?? _status).toString();
    Share.share(
      'تابع شحنتي على Seer\n'
          'رقم الشحنة: ${widget.fxReference}\n'
          'الحالة: $label\n'
          'الناقل: ${s['carrier_name'] ?? ''}',
    );
  }

// Replace the existing build() method with this version.
// It removes the header's back button and adds a Home button that returns
// to the first/root route in your app.

  // Soft entrance motion used by the content sections.
  Widget _enter(Widget child, int index) {
    return TweenAnimationBuilder<double>(
      key: ValueKey('tracking-entry-$index'),
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 460 + (index * 45).clamp(0, 260)),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final statusLabel = _shipment == null
        ? 'لحظة…'
        : (_shipment!['status_ar'] ??
        _shipment!['status_en'] ??
        'تتبع الشحنة')
        .toString();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: FxColors.surface,
        body: SafeArea(
          top: false,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (context, value, child) => Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, 12 * (1 - value)),
                child: child,
              ),
            ),
            child: Column(
              children: [
                // Redesigned custom header: no back button.
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(
                    20,
                    MediaQuery.of(context).padding.top + 18,
                    20,
                    22,
                  ),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color(0xFF102A43),
                        Color(0xFF145C72),
                        Color(0xFF19A7A0),
                      ],
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(32),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x26085E6E),
                        blurRadius: 18,
                        offset: Offset(0, 7),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(.16),
                              borderRadius: BorderRadius.circular(15),
                              border: Border.all(
                                color: Colors.white.withOpacity(.22),
                              ),
                            ),
                            child: const Icon(
                              Icons.local_shipping_rounded,
                              color: Colors.white,
                              size: 25,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'تتبع الشحنة',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  widget.fxReference,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Home button replaces the back button.
                          Material(
                            color: Colors.white.withOpacity(.16),
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                // Returns to the app's root/home route.
                                Navigator.of(context).popUntil(
                                      (route) => route.isFirst,
                                );
                              },
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 13,
                                  vertical: 11,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.home_rounded,
                                      color: Colors.white,
                                      size: 19,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'الرئيسية',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(.13),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.radar_rounded,
                              size: 17,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                statusLabel,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_syncing)
                              const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            else
                              IconButton(
                                tooltip: 'تحديث حالة الشحنة',
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                                onPressed: _syncing ? null : () => _sync(announce: true),
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  color: Colors.white,
                                  size: 21,
                                ),
                              ),
                            IconButton(
                              tooltip: 'مشاركة تفاصيل الشحنة',
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              onPressed: _shipment == null ? null : _shareTrip,
                              icon: const Icon(
                                Icons.ios_share_rounded,
                                color: Colors.white,
                                size: 19,
                              ),
                            ),
                            if (!_isEarly &&
                                !_isDelivered &&
                                !_isTerminalBad)
                              IconButton(
                                tooltip: 'مركز السلامة',
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => SafetyCentrePage(
                                      fxReference: widget.fxReference,
                                      carrierName:
                                      _shipment?['carrier_name']?.toString(),
                                    ),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.shield_rounded,
                                  color: Colors.white,
                                  size: 19,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _body()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(16), child: FxSkeletonList(count: 4));
    }
    if (_error != null) {
      return FxEmptyState(
        icon: Icons.cloud_off_rounded,
        title: 'لم نتمكن من جلب الشحنة',
        message: _error!,
        action: FxGradientButton(
          label: 'حاول مجددًا',
          icon: Icons.refresh_rounded,
          onPressed: _load,
        ),
      );
    }

    final s = _shipment!;
    return RefreshIndicator(
      onRefresh: _sync,
      color: FxColors.primary,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (_notWithCarrier) ...[_enter(_pendingCarrierCard(), 0), const SizedBox(height: 14)],
          if (_isEarly) _enter(_findingCourierCard(s), 1),
          if (!_isEarly && !_isDelivered && !_isTerminalBad) _enter(_liveTrackingCard(s), 1),
          if (_isDelivered) _enter(_receiptAndRatingCard(s), 1),
          if (_isTerminalBad) _enter(_terminalStatusCard(s), 1),
          const SizedBox(height: 16),
          _enter(_actionsCard(), 2),
          const SizedBox(height: 16),
          _enter(_routeCard(s), 3),
          const SizedBox(height: 16),
          _enter(_timelineCard(), 4),
          const SizedBox(height: 16),
          _enter(_supportLink(), 5),
        ],
      ),
    );
  }

  // ── SCR-012 — Finding a courier ────────────────────────────────────────
  Widget _findingCourierCard(Map<String, dynamic> s) => FxTapCard(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const FxPulseDot(color: FxColors.primary, size: 9),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('نؤكد شحنتك مع شركة الشحن',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'تم إنشاء شحنتك وهي قيد التأكيد مع ${s['carrier_name'] ?? 'شركة الشحن'}. '
              'ستتغير الحالة هنا فور تأكيدها.',
          style: const TextStyle(fontSize: 12.5, height: 1.5, color: FxColors.muted),
        ),
      ],
    ),
  );

  // ── SCR-013 / SCR-014 — assigned + live tracking ───────────────────────
  Widget _liveTrackingCard(Map<String, dynamic> s) {
    final fx = FxStatus.of(_status);
    return FxTapCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: .82, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeInOut,
                builder: (context, scale, child) => Transform.scale(
                  scale: scale,
                  child: child,
                ),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: fx.color.withOpacity(.12),
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: fx.color.withOpacity(.10),
                        blurRadius: 16,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                  child: Icon(fx.icon, color: fx.color, size: 24),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text((s['carrier_name'] ?? 'الناقل').toString(),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    Text(
                      // The carrier's code (NL… / G…), not its internal row id.
                      (s['carrier_code'] ?? '').toString().isNotEmpty
                          ? 'رقم التتبع: ${s['carrier_code']}'
                          : 'رقم التتبع قيد الإصدار',
                      style: const TextStyle(fontSize: 12, color: FxColors.muted),
                    ),
                  ],
                ),
              ),
              FxStatusChip(status: _status),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'تتحدّث هذه الصفحة مع كل خطوة من شركة الشحن. '
                'اسحب للأسفل لآخر تحديث.',
            style: const TextStyle(fontSize: 12.5, height: 1.5, color: FxColors.muted),
          ),
        ],
      ),
    );
  }

  // ── SCR-016 — Trip Completed → Receipt + Rating ────────────────────────
  Widget _receiptAndRatingCard(Map<String, dynamic> s) {
    final shippingCost = _money(s['shipping_cost']);
    final cod = _money(s['amount_to_be_collected']);
    final currency = (s['currency_code'] ?? 'OMR').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FxTapCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(Icons.check_circle_rounded, color: FxColors.success, size: 26),
                  SizedBox(width: 10),
                  Text('وصلت الشحنة',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5)),
                ],
              ),
              const Divider(height: 26),
              _receiptRow('رسوم الشحن', shippingCost.isEmpty ? '—' : '$shippingCost $currency'),
              _receiptRow(
                (s['payment_type'] == 1 || s['payment_type'] == '1') ? 'المحصّل عند الاستلام' : 'طريقة الدفع',
                cod.isEmpty ? 'مدفوع مسبقًا' : '$cod $currency',
              ),
              _receiptRow('المستلم', (s['receiver_name'] ?? '-').toString()),
              _receiptRow('تاريخ الشحن', (s['shipping_date'] ?? '-').toString()),
              if ((s['carrier_code'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 14),
                FxGradientButton(
                  label: 'عرض الفاتورة وتنزيل PDF',
                  icon: Icons.receipt_long_rounded,
                  onPressed: _viewInvoice,
                ),
                const SizedBox(height: 4),
                Center(
                  child: TextButton.icon(
                    onPressed: _openingInvoice ? null : _openInvoice,
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('فتح في المتصفح', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        FxTapCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('كيف كانت التوصيلة؟',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (i) {
                  final filled = i < _starsPicked;
                  return IconButton(
                    onPressed: () => setState(() => _starsPicked = i + 1),
                    icon: Icon(
                      filled ? Icons.star_rounded : Icons.star_border_rounded,
                      color: FxColors.warning,
                      size: 32,
                    ),
                  );
                }),
              ),
              TextField(
                controller: _commentCtl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'أضف ملاحظة (اختياري)',
                  filled: true,
                  fillColor: FxColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FxGradientButton(
                label: _rating == null ? 'إرسال التقييم' : 'تعديل التقييم',
                icon: Icons.send_rounded,
                busy: _submittingRating,
                onPressed: _starsPicked == 0 ? null : _submitRating,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _receiptRow(String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        Expanded(
            child: Text(k, style: const TextStyle(fontSize: 13, color: FxColors.muted))),
        Text(v,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: FxColors.ink)),
      ],
    ),
  );

  // ── Cancelled / returned / failed ──────────────────────────────────────
  Widget _terminalStatusCard(Map<String, dynamic> s) {
    final fx = FxStatus.of(_status);
    return FxTapCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(fx.icon, color: fx.color, size: 24),
              const SizedBox(width: 10),
              Text(fx.label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: fx.color)),
            ],
          ),
          if ((s['cancelled_reason'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(s['cancelled_reason'].toString(),
                style: const TextStyle(fontSize: 13, height: 1.5, color: FxColors.muted)),
          ],
        ],
      ),
    );
  }

  Widget _routeCard(Map<String, dynamic> s) => FxTapCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('المسار', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
        const SizedBox(height: 12),
        _leg(Icons.trip_origin_rounded, FxColors.primary,
            (s['sender_address'] ?? s['sender_name'] ?? '-').toString()),
        Padding(
          padding: const EdgeInsets.only(right: 7, top: 2, bottom: 2),
          child: Container(width: 2, height: 14, color: FxColors.line),
        ),
        _leg(Icons.location_on_rounded, FxColors.accent,
            '${s['receiver_name'] ?? ''} — ${s['receiver_address'] ?? '-'}'),
      ],
    ),
  );

  Widget _leg(IconData icon, Color color, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 16, color: color),
      const SizedBox(width: 8),
      Expanded(
        child: Text(text, style: const TextStyle(fontSize: 13, height: 1.4, color: FxColors.ink)),
      ),
    ],
  );

  Widget _timelineCard() {
    if (_history.isEmpty) {
      return FxTapCard(
        child: const Text('لا تحديثات بعد.',
            style: TextStyle(fontSize: 12.5, color: FxColors.muted)),
      );
    }
    return FxTapCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('التحديثات', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
          const SizedBox(height: 14),
          for (int i = 0; i < _history.length; i++)
            if (_history[i] is Map)
              _enter(_historyRow(_history[i] as Map, isFirst: i == 0, isLast: i == _history.length - 1), 6 + i),
        ],
      ),
    );
  }

  Widget _historyRow(Map h, {required bool isFirst, required bool isLast}) {
    final label = (h['label_ar'] ?? h['label_en'] ?? h['status_label'] ?? '').toString();
    final when = (h['occurred_at'] ?? h['created_at'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: .65, end: 1),
                duration: const Duration(milliseconds: 520),
                curve: Curves.elasticOut,
                builder: (context, scale, child) => Transform.scale(
                  scale: scale,
                  child: child,
                ),
                child: Container(
                  width: isFirst ? 12 : 10,
                  height: isFirst ? 12 : 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isFirst ? FxColors.primary : FxColors.line,
                    boxShadow: isFirst
                        ? [BoxShadow(color: FxColors.primary.withOpacity(.22), blurRadius: 9, spreadRadius: 2)]
                        : null,
                  ),
                ),
              ),
              if (!isLast) Container(width: 2, height: 30, color: FxColors.line),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label.isEmpty ? '—' : label,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: isFirst ? FontWeight.w800 : FontWeight.w600,
                        color: isFirst ? FxColors.ink : FxColors.muted)),
                if (when.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(when, style: const TextStyle(fontSize: 11, color: FxColors.muted)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _supportLink() => Center(
    child: TextButton.icon(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const HelpCentrePage()),
      ),
      icon: const Icon(Icons.support_agent_rounded, size: 18, color: FxColors.muted),
      label: const Text('مشكلة في هذه الشحنة؟',
          style: TextStyle(color: FxColors.muted, fontSize: 12.5)),
    ),
  );

  String _money(dynamic v) {
    final d = v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '');
    return (d == null || d == 0) ? '' : d.toStringAsFixed(3);
  }
}