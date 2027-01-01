// ignore_for_file: prefer_const_constructors, use_build_context_synchronously

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/organization_identity.dart';
import '../models/billing_customer.dart';
import '../models/fila_venta.dart';
import 'diagnostic_logger.dart';
import 'customer_terms_repository.dart';
import 'payment_completion.dart';
import 'supabase_reportes_service.dart';
import 'web_download_stub.dart'
    if (dart.library.js_interop) 'web_download.dart';
import 'receipt_file_stub.dart' if (dart.library.io) 'receipt_file_io.dart';

const paymentReceiptLogoAsset = 'web/icons/Icon-192.png';

String _optional(String? value) => value?.trim() ?? '';

String _sanitizeFilePart(String value) {
  final sanitized = value
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return sanitized.isEmpty ? '000000000' : sanitized;
}

String _invoiceNumber(FilaVenta invoice) {
  final candidates = [invoice.numeroFactura, invoice.referencia]
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty);
  for (final candidate in candidates) {
    if (RegExp(r'^\d{3}-\d{3}-\d{9}$').hasMatch(candidate)) return candidate;
  }
  final sequential = invoice.numeroFactura.trim().isNotEmpty
      ? invoice.numeroFactura.trim()
      : invoice.referencia.trim();
  return RegExp(r'^\d+$').hasMatch(sequential)
      ? sequential.padLeft(9, '0')
      : sequential;
}

String _receiptFilePart(FilaVenta invoice) {
  final reference = invoice.referencia.trim();
  final number = _invoiceNumber(invoice);
  if (RegExp(r'^\d{3}-\d{3}-\d{9}$').hasMatch(number) &&
      reference == number.split('-').last) {
    return number;
  }
  if (RegExp(r'^\d+$').hasMatch(reference)) {
    return reference.padLeft(9, '0');
  }
  final sequential = number.split('-').last;
  return RegExp(r'^\d+$').hasMatch(sequential)
      ? sequential.padLeft(9, '0')
      : sequential;
}

class PaymentReceiptEligibility {
  const PaymentReceiptEligibility._();

  static bool canShare(FilaVenta invoice) {
    if (invoice.anulada || invoice.pendienteVerificacion) return false;
    final total = moneyCents(invoice.venta);
    final paid = invoice.abonos.fold<int>(
      0,
      (sum, payment) => sum + moneyCents(payment.valor),
    );
    return total > 0 && invoiceBalanceCents(invoice) == 0 && paid == total;
  }

  static bool canShareIndividual(FilaVenta invoice, int paymentIndex) {
    if (invoice.anulada || invoice.pendienteVerificacion) return false;
    if (paymentIndex < 0 || paymentIndex >= invoice.abonos.length) return false;
    final payment = invoice.abonos[paymentIndex];
    return payment.valor > 0 ||
        payment.numeroRecibo != null ||
        payment.comentario.trim().isNotEmpty;
  }
}

typedef PaymentReceiptInvoiceLoader = Future<InvoiceDetailSnapshot?> Function(
    String reference);
typedef PaymentReceiptCustomerLoader = Future<BillingCustomer?> Function(
    String customerId, String organizationId);
typedef PaymentReceiptOrganizationLoader = Future<String?> Function(
    String reference);
typedef PaymentReceiptFrameWaiter = Future<void> Function();

enum PaymentReceiptShareStatus { shared, dismissed, downloaded, failed }

class PaymentReceiptData {
  const PaymentReceiptData({
    required this.invoice,
    this.organization = const OrganizationIdentity(
      organizationId: '',
      displayName: OrganizationIdentity.noDisponible,
      legalName: OrganizationIdentity.noDisponible,
      taxId: OrganizationIdentity.noDisponible,
      address: OrganizationIdentity.noDisponible,
    ),
    this.customer,
    this.paymentIndex,
  });

  final FilaVenta invoice;
  final OrganizationIdentity organization;
  final BillingCustomer? customer;
  final int? paymentIndex;

  bool get isIndividual => paymentIndex != null;
  Abono? get selectedPayment => paymentIndex != null &&
          paymentIndex! >= 0 &&
          paymentIndex! < invoice.abonos.length
      ? invoice.abonos[paymentIndex!]
      : null;

  String get reference => _available(invoice.referencia, invoice.numeroFactura);
  String get invoiceNumber => _invoiceNumber(invoice);
  String get receiptNumber => selectedPayment?.numeroRecibo == null
      ? 'REC-$invoiceNumber'
      : 'REC-${selectedPayment!.numeroRecibo}';
  String get fileName =>
      '${isIndividual ? 'Comprobante-abono' : 'Comprobante-pago-total'}-'
      '${_sanitizeFilePart(_receiptFilePart(invoice))}'
      '${selectedPayment?.numeroRecibo == null ? '' : '-recibo-${selectedPayment!.numeroRecibo}'}'
      '.png';

  String value(String value) => _available(value);

  String get customerIdentification => _optional(customer?.buyerIdentification);
  String get customerEstablishment =>
      _optional(customer?.commercialName).isNotEmpty
          ? _optional(customer?.commercialName)
          : _optional(invoice.nombreComercial);
  // Kept as a data accessor for callers; the address is intentionally not
  // rendered on the payment receipt.
  String get customerAddress => _optional(customer?.address);
  String get customerPhone => _optional(customer?.phone);
  String get organizationContact {
    final phone = _optional(organization.phone);
    if (phone.isNotEmpty) return 'Teléfono / WhatsApp: $phone';
    final whatsapp = _optional(organization.whatsapp);
    return whatsapp.isEmpty ? '' : 'Teléfono / WhatsApp: $whatsapp';
  }
}

class PaymentReceiptPngService {
  PaymentReceiptPngService({
    void Function(Uint8List bytes, String fileName)? webDownload,
    PaymentReceiptInvoiceLoader? invoiceLoader,
    PaymentReceiptCustomerLoader? customerLoader,
    PaymentReceiptOrganizationLoader? organizationLoader,
    String? organizationId,
    PaymentReceiptFrameWaiter? frameWaiter,
  })  : _webDownload = webDownload ?? descargarArchivoWeb,
        _invoiceLoader = invoiceLoader ?? _loadCanonicalInvoice,
        _customerLoader = customerLoader ?? _loadCanonicalCustomer,
        _organizationLoader = organizationLoader ?? _loadCanonicalOrganization,
        _organizationId = organizationId ?? _currentOrganizationId(),
        _frameWaiter = frameWaiter ?? _waitForEndOfFrame,
        _customFrameWaiter = frameWaiter != null;

  final void Function(Uint8List bytes, String fileName) _webDownload;
  final PaymentReceiptInvoiceLoader _invoiceLoader;
  final PaymentReceiptCustomerLoader _customerLoader;
  final PaymentReceiptOrganizationLoader _organizationLoader;
  final String? _organizationId;
  final PaymentReceiptFrameWaiter _frameWaiter;
  final bool _customFrameWaiter;

  static Future<void> _waitForEndOfFrame() =>
      WidgetsBinding.instance.endOfFrame;

  static Future<ui.Image> loadLogoImage() async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      final asset = await rootBundle.load(paymentReceiptLogoAsset);
      codec = await ui.instantiateImageCodec(
        asset.buffer.asUint8List(asset.offsetInBytes, asset.lengthInBytes),
        targetWidth: 192,
        targetHeight: 192,
      );
      final frame = await codec.getNextFrame();
      image = frame.image;
      if (image.width <= 0 || image.height <= 0) {
        throw StateError(
            'El logo del comprobante no tiene dimensiones válidas.');
      }
      return image;
    } catch (_) {
      image?.dispose();
      rethrow;
    } finally {
      codec?.dispose();
    }
  }

  static Future<Map<String, String>> loadBankImages(
      Iterable<String> bankIds) async {
    return {
      for (final id in bankIds.toSet())
        if (bancoEmisorChequePorId(id) case final bank?) id: bank.asset,
    };
  }

  static Future<InvoiceDetailSnapshot?> _loadCanonicalInvoice(
          String reference) =>
      SupabaseReportesService().obtenerDetalleFactura(reference);

  static Future<BillingCustomer?> _loadCanonicalCustomer(
          String customerId, String organizationId) =>
      CustomerTermsRepository()
          .findCustomerById(customerId, organizationId: organizationId);

  static Future<String?> _loadCanonicalOrganization(String reference) async {
    final row = await Supabase.instance.client
        .from('facturas_maestras')
        .select('organization_id')
        .eq('ref_fact', reference)
        .maybeSingle();
    return row?['organization_id']?.toString();
  }

  static String? _currentOrganizationId() {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      return user?.userMetadata?['organization_id']?.toString() ??
          user?.appMetadata['organization_id']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<PaymentReceiptData> hydrate(FilaVenta invoice) async {
    final reference = invoice.referencia.trim().isEmpty
        ? invoice.numeroFactura.trim()
        : invoice.referencia.trim();
    final snapshot = reference.isEmpty ? null : await _invoiceLoader(reference);
    final canonicalInvoice = snapshot?.invoice ?? invoice;
    final snapshotOrganization = snapshot?.organizationId?.trim() ?? '';
    String? organizationId =
        snapshotOrganization.isNotEmpty ? snapshotOrganization : null;
    if (organizationId == null &&
        _organizationId == null &&
        reference.isNotEmpty) {
      try {
        organizationId = await _organizationLoader(reference);
      } catch (_) {
        organizationId = null;
      }
    }
    final resolvedOrganizationId = organizationId?.trim().isNotEmpty == true
        ? organizationId
        : (_organizationId?.trim().isNotEmpty == true
            ? _organizationId
            : OrganizationIdentity.cosmeticosHgId);
    BillingCustomer? customer;
    final customerId = canonicalInvoice.customerId?.trim() ?? '';
    if (customerId.isNotEmpty) {
      customer =
          await _customerLoader(customerId, resolvedOrganizationId ?? '');
    }
    return PaymentReceiptData(
      invoice: canonicalInvoice,
      organization:
          OrganizationIdentity.forOrganization(resolvedOrganizationId),
      customer: customer,
    );
  }

  Future<Uint8List> render(FilaVenta invoice, BuildContext context,
      {PaymentReceiptData? data}) async {
    final eligible = data?.isIndividual == true
        ? PaymentReceiptEligibility.canShareIndividual(
            invoice, data!.paymentIndex!)
        : PaymentReceiptEligibility.canShare(invoice);
    if (!eligible) {
      throw StateError('La factura no cumple las condiciones del comprobante.');
    }
    if (!context.mounted) {
      throw StateError('La pantalla del comprobante ya no está disponible.');
    }
    if (_customFrameWaiter) {
      throw StateError('El frame de prueba no confirmó un renderizado.');
    }
    final boundaryKey = GlobalKey();
    OverlayEntry? entry;
    RenderRepaintBoundary? boundary;
    ui.Image? image;
    ui.Image? logoImage;
    Map<String, String> bankImages = const {};
    var inserted = false;
    try {
      logoImage = await loadLogoImage().timeout(
        const Duration(seconds: 5),
        onTimeout: () => throw TimeoutException(
          'El comprobante no pudo cargar el logotipo.',
        ),
      );
      final paymentSource = data?.invoice ?? invoice;
      bankImages = await loadBankImages(paymentSource.abonos
          .where(esAbonoCanonico)
          .map((payment) => payment.bancoEmisorCheque)
          .whereType<String>());
      entry = OverlayEntry(
        builder: (_) => Positioned(
          // Keep the boundary inside the viewport. Some Android GPU paths do
          // not paint a boundary positioned fully off-screen.
          left: 0,
          top: 0,
          child: IgnorePointer(
            child: Opacity(
              opacity: .01,
              child: Theme(
                data: ThemeData.light(useMaterial3: true),
                child: Material(
                  color: const Color(0xFFF4EFF2),
                  child: RepaintBoundary(
                    key: boundaryKey,
                    child: PaymentReceiptWidget(
                      data: data ?? PaymentReceiptData(invoice: invoice),
                      logoImage: logoImage!,
                      bankImages: bankImages,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final overlay = Overlay.maybeOf(context, rootOverlay: true);
      if (overlay == null) {
        throw StateError(
            'No se encontró una capa para generar el comprobante.');
      }
      overlay.insert(entry);
      inserted = true;
      for (var attempt = 0; attempt < 3; attempt++) {
        await _frameWaiter().timeout(
          const Duration(seconds: 5),
          onTimeout: () =>
              throw TimeoutException('El comprobante no obtuvo un frame.'),
        );
        if (!context.mounted) {
          throw StateError(
              'La pantalla del comprobante ya no está disponible.');
        }
        final renderObject = boundaryKey.currentContext?.findRenderObject();
        if (renderObject is RenderRepaintBoundary &&
            renderObject.attached &&
            renderObject.hasSize &&
            renderObject.size.width > 0 &&
            renderObject.size.height > 0) {
          boundary = renderObject;
          break;
        }
      }
      final captureBoundary = boundary;
      if (captureBoundary == null || !captureBoundary.attached) {
        throw StateError('No se pudo preparar el comprobante.');
      }
      image = await captureBoundary
          .toImage(pixelRatio: 2.0)
          .timeout(const Duration(seconds: 10));
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null || bytes.lengthInBytes == 0) {
        throw StateError('El PNG generado está vacío.');
      }
      final png = bytes.buffer.asUint8List();
      final decoded = await ui.instantiateImageCodec(png).timeout(
            const Duration(seconds: 5),
            onTimeout: () =>
                throw TimeoutException('El PNG no pudo validarse.'),
          );
      try {
        final frame = await decoded.getNextFrame();
        if (frame.image.width < 100 || frame.image.height < 100) {
          throw StateError('El PNG generado tiene dimensiones inválidas.');
        }
        frame.image.dispose();
      } finally {
        decoded.dispose();
      }
      return png;
    } finally {
      image?.dispose();
      if (inserted) entry?.remove();
      logoImage?.dispose();
    }
  }

  Future<PaymentReceiptShareStatus> share(
      FilaVenta invoice, BuildContext context) async {
    return _share(invoice, context);
  }

  Future<PaymentReceiptShareStatus> shareIndividual(
      FilaVenta invoice, int paymentIndex, BuildContext context) async {
    if (!PaymentReceiptEligibility.canShareIndividual(invoice, paymentIndex)) {
      return PaymentReceiptShareStatus.failed;
    }
    return _share(invoice, context, paymentIndex: paymentIndex);
  }

  Future<PaymentReceiptShareStatus> _share(
      FilaVenta invoice, BuildContext context,
      {int? paymentIndex}) async {
    final fallback = PaymentReceiptData(invoice: invoice);
    try {
      final hydrated = await hydrate(invoice);
      int? resolvedIndex = paymentIndex;
      if (paymentIndex != null) {
        final original =
            paymentIndex >= 0 && paymentIndex < invoice.abonos.length
                ? invoice.abonos[paymentIndex]
                : null;
        resolvedIndex = _resolvePaymentIndex(hydrated.invoice, original);
        if (resolvedIndex == null) {
          throw StateError('El abono cambió mientras se recargaba la factura.');
        }
      }
      final data = paymentIndex == null
          ? hydrated
          : PaymentReceiptData(
              invoice: hydrated.invoice,
              organization: hydrated.organization,
              customer: hydrated.customer,
              paymentIndex: resolvedIndex,
            );
      final bytes = await render(data.invoice, context, data: data).timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw TimeoutException(
          'El comprobante excedió el tiempo de generación.',
        ),
      );
      if (kIsWeb) {
        try {
          final result = await SharePlus.instance.share(ShareParams(
            files: [
              XFile.fromData(bytes, name: data.fileName, mimeType: 'image/png')
            ],
            subject: 'Comprobante de pago ${data.reference}',
          ));
          if (result.status == ShareResultStatus.dismissed) {
            await DiagnosticLogger.instance.warning(
              'Comprobante PNG',
              'El selector de compartir fue cancelado',
              code: 'receipt_share_cancelled',
              context: {'reference': data.reference},
            );
          }
          return result.status == ShareResultStatus.dismissed
              ? PaymentReceiptShareStatus.dismissed
              : PaymentReceiptShareStatus.shared;
        } on Object {
          _webDownload(bytes, data.fileName);
          return PaymentReceiptShareStatus.downloaded;
        }
      }
      final status = await shareReceiptWithTemporaryFile(
        bytes,
        data.fileName,
        data.reference,
      );
      if (status == ShareResultStatus.dismissed) {
        await DiagnosticLogger.instance.warning(
          'Comprobante PNG',
          'El selector de compartir fue cancelado',
          code: 'receipt_share_cancelled',
          context: {'reference': data.reference},
        );
      }
      return status == ShareResultStatus.dismissed
          ? PaymentReceiptShareStatus.dismissed
          : PaymentReceiptShareStatus.shared;
    } catch (error, stackTrace) {
      // Diagnostic persistence is auxiliary to the user-facing failure. A
      // storage/plugin Future must never keep share() pending indefinitely,
      // especially while an overlay is being torn down in a widget test.
      try {
        await DiagnosticLogger.instance
            .error(
              'Comprobante PNG',
              'No se pudo generar o compartir el comprobante',
              code: 'receipt_share_failed',
              context: {'reference': fallback.reference},
              error: error,
              stackTrace: stackTrace,
            )
            .timeout(const Duration(seconds: 2));
      } catch (_) {
        // El resultado funcional sigue siendo fallo controlado.
      }
      return PaymentReceiptShareStatus.failed;
    }
  }
}

int? _resolvePaymentIndex(FilaVenta invoice, Abono? target) {
  if (target == null) return null;
  final candidates = <int>[];
  for (var i = 0; i < invoice.abonos.length; i++) {
    final item = invoice.abonos[i];
    if (item.valor == target.valor &&
        item.numeroRecibo == target.numeroRecibo &&
        item.comentario.trim() == target.comentario.trim() &&
        item.metodoPago == target.metodoPago &&
        item.numeroCheque == target.numeroCheque &&
        item.fecha == target.fecha) {
      candidates.add(i);
    }
  }
  return candidates.length == 1 ? candidates.single : null;
}

class PaymentReceiptWidget extends StatelessWidget {
  const PaymentReceiptWidget(
      {required this.data,
      this.logoImage,
      this.bankImages = const {},
      super.key});

  final PaymentReceiptData data;
  final ui.Image? logoImage;
  final Map<String, String> bankImages;
  static const _wine = Color(0xFF68163F);
  static const _wineDark = Color(0xFF4B1230);
  static const _gold = Color(0xFFB87B21);
  static const _green = Color(0xFF16724D);
  static const _line = Color(0xFFE7DCE2);

  @override
  Widget build(BuildContext context) {
    final invoice = data.invoice;
    final payments =
        invoice.abonos.where(esAbonoCanonico).toList(growable: false);
    final selected = data.selectedPayment;
    final invoiceCents = moneyCents(invoice.venta);
    final totalPaidCents = invoice.abonos
        .fold<int>(0, (sum, payment) => sum + moneyCents(payment.valor));
    final currentBalanceCents = invoice.anulada
        ? 0
        : (invoiceCents - totalPaidCents).clamp(0, invoiceCents);
    return SizedBox(
      width: 920,
      child: DecoratedBox(
        decoration: BoxDecoration(
            color: const Color(0xFFFFFDFD),
            border: Border.all(color: const Color(0xFFEADDE4)),
            borderRadius: BorderRadius.circular(24)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
              height: 10,
              decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      colors: [_wine, Color(0xFFB02D68), _gold]))),
          Padding(
              padding: const EdgeInsets.fromLTRB(35, 30, 35, 25),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: Row(children: [
                  ClipOval(
                      child: RawImage(
                          image: logoImage,
                          width: 78,
                          height: 78,
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.high)),
                  const SizedBox(width: 16),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(data.organization.displayName,
                            style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: _wineDark)),
                        if (data.organization.commercialName
                                .trim()
                                .toUpperCase() ==
                            'PERFECT NAILS') ...[
                          SizedBox(height: 5),
                          Text(data.organization.commercialName,
                              style: TextStyle(
                                  fontSize: 12,
                                  letterSpacing: 3,
                                  fontWeight: FontWeight.w800,
                                  color: _gold)),
                        ],
                        SizedBox(height: 10),
                        Text(data.organization.legalName,
                            style: TextStyle(
                                color: Color(0xFF6F636A), fontSize: 13)),
                        SizedBox(height: 3),
                        Text('RUC: ${data.organization.taxId}',
                            style: TextStyle(
                                color: Color(0xFF6F636A), fontSize: 12)),
                        SizedBox(height: 3),
                        Text(data.organization.address,
                            style: TextStyle(
                                color: Color(0xFF6F636A), fontSize: 12)),
                        if (data.organizationContact.isNotEmpty) ...[
                          SizedBox(height: 3),
                          Text(data.organizationContact,
                              style: TextStyle(
                                  color: Color(0xFF6F636A), fontSize: 12)),
                        ],
                      ])),
                ])),
                SizedBox(
                  width: 290,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('COMPROBANTE INTERNO',
                            style: TextStyle(
                                color: Color(0xFFA4245D),
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.5)),
                        const SizedBox(height: 5),
                        Text(
                            data.isIndividual
                                ? 'Comprobante de abono'
                                : 'Comprobante de pago total',
                            style: TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF2B0B1B))),
                        const SizedBox(height: 5),
                        Text('N.º ${data.invoiceNumber}',
                            style: const TextStyle(color: Color(0xFF6F636A))),
                        const SizedBox(height: 10),
                        _Badge(individual: data.isIndividual),
                      ]),
                ),
              ])),
          Container(height: 1, color: _line),
          Padding(
              padding: const EdgeInsets.fromLTRB(35, 24, 35, 30),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Notice(data.isIndividual
                        ? 'Copia informativa del abono ${data.paymentIndex! + 1} de la factura ${data.invoiceNumber}.'
                        : 'Pago total recibido de la factura ${data.invoiceNumber}.'),
                    const SizedBox(height: 18),
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: _Card('Datos del cliente', [
                            _Field('Cliente', invoice.cliente),
                            _Field(
                                'Establecimiento', data.customerEstablishment),
                            _Field(
                                'Identificación', data.customerIdentification),
                            _Field('Teléfono', data.customerPhone),
                          ])),
                          const SizedBox(width: 16),
                          Expanded(
                              child: _Card('Factura relacionada', [
                            _Field('N.º factura', data.invoiceNumber),
                            _Field('Fecha de emisión',
                                _invoiceDate(invoice.fecha)),
                            if (!data.isIndividual)
                              _Field('Fecha de pago total',
                                  _fullPaymentDate(invoice, payments)),
                          ])),
                        ]),
                    const SizedBox(height: 18),
                    Row(children: [
                      Expanded(
                          child: _Metric('Total de la factura',
                              _moneyCents(invoiceCents))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _Metric(
                              data.isIndividual
                                  ? 'Abono individual'
                                  : 'Total abonado',
                              _moneyCents(data.isIndividual
                                  ? moneyCents(selected?.valor ?? 0)
                                  : totalPaidCents))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _Metric(
                              data.isIndividual
                                  ? 'Saldo actual'
                                  : 'Saldo pendiente',
                              data.isIndividual
                                  ? _moneyCents(currentBalanceCents)
                                  : _moneyCents(invoice.saldoExigible <= 0
                                      ? 0
                                      : moneyCents(invoice.saldoExigible)),
                              success: !data.isIndividual)),
                    ]),
                    const SizedBox(height: 22),
                    Text(
                        data.isIndividual
                            ? 'Detalle del abono'
                            : 'Detalle de abonos',
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: _wineDark)),
                    const SizedBox(height: 9),
                    Container(
                        decoration: BoxDecoration(
                            border: Border.all(color: _line),
                            borderRadius: BorderRadius.circular(16)),
                        child: Column(children: [
                          if (data.isIndividual && selected != null)
                            _PaymentLine(
                              index: (data.paymentIndex ?? 0) + 1,
                              payment: selected,
                              bankAsset: bankImages[selected.bancoEmisorCheque],
                              last: true,
                            )
                          else
                            for (var i = 0; i < payments.length; i++)
                              _PaymentLine(
                                  index: i + 1,
                                  payment: payments[i],
                                  bankAsset:
                                      bankImages[payments[i].bancoEmisorCheque],
                                  last: i == payments.length - 1),
                        ])),
                    const SizedBox(height: 12),
                    _ReceiptBar(
                      label: data.isIndividual
                          ? 'Total recibido en este abono'
                          : 'Total recibido en ${_paymentCountLabel(payments.length)}',
                      value: _moneyCents(data.isIndividual
                          ? moneyCents(selected?.valor ?? 0)
                          : totalPaidCents),
                      color: _wineDark,
                    ),
                    const SizedBox(height: 10),
                    _ReceiptBar(
                      label: data.isIndividual
                          ? (currentBalanceCents > 0
                              ? 'Saldo pendiente de la factura'
                              : 'Sin saldo pendiente')
                          : 'Factura totalmente pagada',
                      value: _moneyCents(
                          data.isIndividual ? currentBalanceCents : 0),
                      color: data.isIndividual && currentBalanceCents > 0
                          ? const Color(0xFFB02D68)
                          : _green,
                    ),
                    if (data.isIndividual) ...[
                      const SizedBox(height: 5),
                      Text('Saldo actual a la fecha de generación',
                          style: const TextStyle(
                              color: Color(0xFF6F636A), fontSize: 11)),
                    ],
                    const SizedBox(height: 20),
                    _Notice(
                        'Este comprobante interno de pago no reemplaza la factura electrónica autorizada por el SRI.',
                        gold: true),
                  ])),
          Container(
              padding: const EdgeInsets.all(18),
              color: const Color(0xFFFBF7F9),
              child: Center(
                  child: Text('¡Gracias por tu compra!',
                      style:
                          TextStyle(color: Color(0xFF6F636A), fontSize: 12)))),
        ]),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.individual});
  final bool individual;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: const Color(0xFFE4F5EC),
          border: Border.all(color: PaymentReceiptWidget._green),
          borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(individual ? Icons.receipt_long : Icons.check_circle,
            size: 16,
            color: individual
                ? PaymentReceiptWidget._wine
                : PaymentReceiptWidget._green),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
              individual ? 'ABONO REGISTRADO' : 'PAGADA EN SU TOTALIDAD',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: individual
                      ? PaymentReceiptWidget._wine
                      : PaymentReceiptWidget._green,
                  fontWeight: FontWeight.w800,
                  fontSize: 11)),
        ),
      ]));
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.gold = false});
  final String text;
  final bool gold;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: gold ? const Color(0xFFFBF1DD) : const Color(0xFFFDF7FA),
          border: Border.all(
              color: gold ? const Color(0xFFE8D2A5) : const Color(0xFFEFD4E1)),
          borderRadius: BorderRadius.circular(13)),
      child: Text(text,
          style: TextStyle(
              color: gold ? const Color(0xFF735D3C) : const Color(0xFF59213D),
              height: 1.4)));
}

class _Card extends StatelessWidget {
  const _Card(this.title, this.fields);
  final String title;
  final List<Widget> fields;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
          border: Border.all(color: PaymentReceiptWidget._line),
          borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: PaymentReceiptWidget._wineDark)),
        const SizedBox(height: 12),
        ...fields
      ]));
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 148,
              child: Text(label,
                  style: const TextStyle(
                      color: Color(0xFF6F636A),
                      fontSize: 12,
                      fontWeight: FontWeight.w700),
                  softWrap: true)),
          const SizedBox(width: 14),
          Expanded(
              child: Text(_available(value),
                  softWrap: true,
                  overflow: TextOverflow.visible,
                  style: const TextStyle(fontWeight: FontWeight.w700)))
        ]));
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, {this.success = false});
  final String label, value;
  final bool success;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
          color: success ? const Color(0xFFE4F5EC) : Colors.white,
          border: Border.all(color: PaymentReceiptWidget._line),
          borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(
                color: Color(0xFF6F636A),
                fontSize: 12,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(value,
            style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: success
                    ? PaymentReceiptWidget._green
                    : PaymentReceiptWidget._wineDark))
      ]));
}

class _PaymentLine extends StatelessWidget {
  const _PaymentLine(
      {required this.index,
      required this.payment,
      this.bankAsset,
      required this.last});
  final int index;
  final Abono payment;
  final String? bankAsset;
  final bool last;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          border: last
              ? null
              : const Border(
                  bottom: BorderSide(color: PaymentReceiptWidget._line))),
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 610;
        final methodValue = payment.metodoPago == 'cheque' &&
                payment.numeroCheque?.trim().isNotEmpty == true
            ? 'Cheque · N.º ${payment.numeroCheque!.trim()}'
            : etiquetaMetodoPago(payment.metodoPago);
        final List<Widget> fields = [
          _PaymentValue(
              'Fecha', payment.fecha == null ? '—' : _date(payment.fecha!)),
          _PaymentValue(
              'N.º de recibo', payment.numeroRecibo?.toString() ?? '—'),
          _PaymentValue('Método de pago', methodValue),
        ];
        if (payment.metodoPago == 'cheque') {
          fields.add(_PaymentValue(
              'Banco emisor',
              bancoEmisorChequePorId(payment.bancoEmisorCheque)
                      ?.nombreCompleto ??
                  'Sin registrar'));
          fields.add(_PaymentValue('Fecha del cheque',
              payment.fechaCheque == null ? '—' : _date(payment.fechaCheque!)));
        }
        final content = compact
            ? Wrap(spacing: 18, runSpacing: 12, children: fields)
            : Row(
                children:
                    fields.map((field) => Expanded(child: field)).toList());
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: const Color(0xFFF7E7EF),
                  borderRadius: BorderRadius.circular(11)),
              child: Text('$index',
                  style: const TextStyle(
                      color: PaymentReceiptWidget._wine,
                      fontWeight: FontWeight.w800))),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                content,
                if (bankAsset != null) ...[
                  const SizedBox(height: 10),
                  _BankLogo(
                    asset: bankAsset!,
                    name: bancoEmisorChequePorId(payment.bancoEmisorCheque)!
                        .nombreCompleto,
                  ),
                ],
                if (payment.comentario.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _PaymentValue('Comentario', payment.comentario.trim()),
                ],
              ])),
          const SizedBox(width: 12),
          Text(_money(payment.valor),
              style: const TextStyle(
                  color: PaymentReceiptWidget._green,
                  fontWeight: FontWeight.w900))
        ]);
      }));
}

class _BankLogo extends StatelessWidget {
  const _BankLogo({required this.asset, required this.name});
  final String asset;
  final String name;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: 220,
      child: Row(children: [
        SizedBox(
            width: 34,
            height: 24,
            child: Image(image: AssetImage(asset), fit: BoxFit.contain)),
        const SizedBox(width: 8),
        Expanded(
            child: Text(name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800)))
      ]));
}

class _ReceiptBar extends StatelessWidget {
  const _ReceiptBar(
      {required this.label, required this.value, required this.color});
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(17),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Expanded(
            child: Text(label,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700))),
        const SizedBox(width: 12),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w900)),
      ]));
}

class _PaymentValue extends StatelessWidget {
  const _PaymentValue(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(
                  color: Color(0xFF8A7B83),
                  fontSize: 10,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
}

String _available(String value, [String fallback = 'No disponible']) {
  final result = value.trim();
  return result.isEmpty ? fallback : result;
}

String _money(double value) =>
    '\$${value.toStringAsFixed(2).replaceAll('.', ',')}';
String _moneyCents(int value) =>
    '\$${(value / 100).toStringAsFixed(2).replaceAll('.', ',')}';
String _date(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
String _invoiceDate(String value) {
  final parsed = parseInvoiceDate(value);
  return parsed == null ? _available(value) : _date(parsed);
}

String _paymentCountLabel(int count) =>
    '$count ${count == 1 ? 'abono' : 'abonos'}';

String _fullPaymentDate(FilaVenta invoice, List<Abono> payments) {
  var paid = 0.0;
  for (final payment in payments) {
    paid += payment.valor;
    if (paid + .005 >= invoice.venta) {
      return payment.fecha == null ? '—' : _date(payment.fecha!);
    }
  }
  return '—';
}
