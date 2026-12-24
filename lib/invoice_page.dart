import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import 'aggregator_api.dart';
import 'api_client.dart';
import 'ui/fx_ui.dart';

/// The carrier's invoice for a delivered shipment, inside the app.
///
/// The server fetches `services/invoice/{code}` from the carrier
/// (GET /api/shipments/{ref}/invoice). Carriers send HTML, which is turned
/// into an A4 PDF on the phone; if a carrier sends a PDF it's used as is.
/// From here the user can save the PDF (Files / Drive / WhatsApp…) or print.
class InvoicePage extends StatefulWidget {
  final String fxReference;
  const InvoicePage({Key? key, required this.fxReference}) : super(key: key);

  @override
  State<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends State<InvoicePage> {
  late Future<_Invoice> _future = _load();

  Future<_Invoice> _load() async {
    final d = await api.invoice(widget.fxReference);
    final name = (d['file_name'] ?? 'invoice-${widget.fxReference}.pdf').toString();
    final url = d['url']?.toString();

    Uint8List bytes;
    if (d['format'] == 'pdf' && d['pdf_base64'] != null) {
      bytes = base64Decode(d['pdf_base64'].toString());
    } else {
      final html = (d['html'] ?? '').toString();
      if (html.trim().isEmpty) throw AggregatorException('الفاتورة فارغة');
      bytes = await Printing.convertHtml(format: PdfPageFormat.a4, html: html);
    }
    return _Invoice(bytes: bytes, fileName: name, url: url);
  }

  Future<void> _save(_Invoice inv) async {
    // Opens the share sheet: "Save to Files", Drive, WhatsApp, email…
    await Printing.sharePdf(bytes: inv.bytes, filename: inv.fileName);
  }

  Future<void> _print(_Invoice inv) async {
    await Printing.layoutPdf(onLayout: (_) async => inv.bytes, name: inv.fileName);
  }

  Future<void> _openInBrowser(_Invoice inv) async {
    if (inv.url == null) return;
    await launchUrl(Uri.parse(inv.url!), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: FutureBuilder<_Invoice>(
        future: _future,
        builder: (context, snap) {
          final inv = snap.data;
          return Scaffold(
            backgroundColor: FxColors.surface,
            appBar: AppBar(
              backgroundColor: Colors.white,
              foregroundColor: FxColors.ink,
              elevation: 0,
              scrolledUnderElevation: 0,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('الفاتورة', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                  Text(widget.fxReference, style: const TextStyle(fontSize: 12, color: FxColors.muted)),
                ],
              ),
              actions: [
                if (inv != null) ...[
                  IconButton(
                    tooltip: 'طباعة',
                    icon: const Icon(Icons.print_rounded),
                    onPressed: () => _print(inv),
                  ),
                  if (inv.url != null)
                    IconButton(
                      tooltip: 'فتح في المتصفح',
                      icon: const Icon(Icons.open_in_new_rounded),
                      onPressed: () => _openInBrowser(inv),
                    ),
                ],
              ],
            ),
            body: _body(snap),
            bottomNavigationBar: inv == null
                ? null
                : SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: FxGradientButton(
                        label: 'تنزيل PDF',
                        icon: Icons.download_rounded,
                        onPressed: () => _save(inv),
                      ),
                    ),
                  ),
          );
        },
      ),
    );
  }

  Widget _body(AsyncSnapshot<_Invoice> snap) {
    if (snap.connectionState != ConnectionState.done) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: FxColors.primary),
            SizedBox(height: 14),
            Text('نجهّز الفاتورة…', style: TextStyle(color: FxColors.muted)),
          ],
        ),
      );
    }
    if (snap.hasError) {
      final e = snap.error;
      final msg = e is AggregatorException ? e.firstError : e.toString();
      return FxEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'تعذر عرض الفاتورة',
        message: msg,
        action: FxGradientButton(
          label: 'حاول مجددًا',
          icon: Icons.refresh_rounded,
          onPressed: () => setState(() => _future = _load()),
        ),
      );
    }
    final inv = snap.data!;
    return PdfPreview(
      build: (_) async => inv.bytes,
      pdfFileName: inv.fileName,
      useActions: false, // our own buttons (download / print / browser)
      canChangeOrientation: false,
      canChangePageFormat: false,
      canDebug: false,
      scrollViewDecoration: const BoxDecoration(color: FxColors.surface),
    );
  }
}

class _Invoice {
  final Uint8List bytes;
  final String fileName;
  final String? url;
  const _Invoice({required this.bytes, required this.fileName, this.url});
}
