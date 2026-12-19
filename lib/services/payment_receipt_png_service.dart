// ignore_for_file: prefer_const_constructors

import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../models/fila_venta.dart';
import 'diagnostic_logger.dart';
import 'web_download_stub.dart'
    if (dart.library.js_interop) 'web_download.dart';
import 'receipt_file_stub.dart' if (dart.library.io) 'receipt_file_io.dart';

const paymentReceiptLogoAsset = 'web/icons/Icon-192.png';

class PaymentReceiptEligibility {
  const PaymentReceiptEligibility._();

  static bool canShare(FilaVenta invoice) {
    final total = invoice.venta;
    final paid = invoice.totalAbonos;
    return total > 0 &&
        !invoice.anulada &&
        !invoice.pendienteVerificacion &&
        invoice.saldo.abs() <= .005 &&
        (paid - total).abs() <= .005;
  }
}

class PaymentReceiptData {
  const PaymentReceiptData({required this.invoice});

  final FilaVenta invoice;

  String get reference => _available(invoice.numeroFactura, invoice.referencia);
  String get receiptNumber => 'REC-$reference';
  String get fileName => 'comprobante_pago_$reference.png';

  String value(String value) => _available(value);
}

class PaymentReceiptPngService {
  PaymentReceiptPngService({
    void Function(Uint8List bytes, String fileName)? webDownload,
  }) : _webDownload = webDownload ?? descargarArchivoWeb;

  final void Function(Uint8List bytes, String fileName) _webDownload;

  Future<Uint8List> render(FilaVenta invoice, BuildContext context) async {
    if (!PaymentReceiptEligibility.canShare(invoice)) {
      throw StateError('La factura no cumple las condiciones del comprobante.');
    }
    final boundaryKey = GlobalKey();
    final entry = OverlayEntry(
      builder: (_) => Positioned(
        left: -1200,
        top: 0,
        child: Theme(
          data: ThemeData.light(useMaterial3: true),
          child: Material(
            color: const Color(0xFFF4EFF2),
            child: RepaintBoundary(
              key: boundaryKey,
              child: PaymentReceiptWidget(
                  data: PaymentReceiptData(invoice: invoice)),
            ),
          ),
        ),
      ),
    );
    final overlay = Overlay.of(context, rootOverlay: true);
    overlay.insert(entry);
    try {
      await WidgetsBinding.instance.endOfFrame.timeout(
        const Duration(seconds: 5),
        onTimeout: () =>
            throw TimeoutException('El comprobante no obtuvo un frame.'),
      );
      await Future<void>.delayed(Duration.zero);
      final boundary = boundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null || boundary.debugNeedsPaint) {
        throw StateError('No se pudo preparar el comprobante.');
      }
      final image = await boundary
          .toImage(pixelRatio: 2.0)
          .timeout(const Duration(seconds: 10));
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (bytes == null || bytes.lengthInBytes == 0) {
        throw StateError('El PNG generado está vacío.');
      }
      return bytes.buffer.asUint8List();
    } finally {
      entry.remove();
    }
  }

  Future<void> share(FilaVenta invoice, BuildContext context) async {
    final data = PaymentReceiptData(invoice: invoice);
    try {
      final bytes = await render(invoice, context);
      if (kIsWeb) {
        try {
          await SharePlus.instance.share(ShareParams(
            files: [
              XFile.fromData(bytes, name: data.fileName, mimeType: 'image/png')
            ],
            subject: 'Comprobante de pago ${data.reference}',
          ));
        } on Object {
          _webDownload(bytes, data.fileName);
        }
        return;
      }
      await shareReceiptWithTemporaryFile(bytes, data.fileName, data.reference);
    } catch (error, stackTrace) {
      await DiagnosticLogger.instance.error(
        'Comprobante PNG',
        'No se pudo generar o compartir el comprobante',
        code: 'receipt_share_failed',
        context: {'reference': data.reference},
        error: error,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }
}

class PaymentReceiptWidget extends StatelessWidget {
  const PaymentReceiptWidget({required this.data, super.key});

  final PaymentReceiptData data;
  static const _wine = Color(0xFF68163F);
  static const _wineDark = Color(0xFF4B1230);
  static const _gold = Color(0xFFB87B21);
  static const _green = Color(0xFF16724D);
  static const _line = Color(0xFFE7DCE2);

  @override
  Widget build(BuildContext context) {
    final invoice = data.invoice;
    final payments = invoice.abonos
        .where((p) =>
            p.valor != 0 ||
            p.numeroRecibo != null ||
            p.comentario.trim().isNotEmpty)
        .toList();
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
                      child: Image.asset(paymentReceiptLogoAsset,
                          width: 78, height: 78, fit: BoxFit.cover)),
                  const SizedBox(width: 16),
                  const Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('Cosméticos HG',
                            style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: _wineDark)),
                        SizedBox(height: 5),
                        Text('PERFECT NAILS',
                            style: TextStyle(
                                fontSize: 12,
                                letterSpacing: 3,
                                fontWeight: FontWeight.w800,
                                color: _gold)),
                        SizedBox(height: 10),
                        Text('No disponible',
                            style: TextStyle(
                                color: Color(0xFF6F636A), fontSize: 13)),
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
                        const Text('Recibo de pago',
                            style: TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF2B0B1B))),
                        const SizedBox(height: 5),
                        Text('N.º ${data.receiptNumber}',
                            style: const TextStyle(color: Color(0xFF6F636A))),
                        const SizedBox(height: 10),
                        const _Badge(),
                      ]),
                ),
              ])),
          Container(height: 1, color: _line),
          Padding(
              padding: const EdgeInsets.fromLTRB(35, 24, 35, 30),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Notice(
                        'Confirmamos la recepción de los pagos detallados a continuación, correspondientes a la cancelación total de la factura ${data.value(invoice.numeroFactura.isEmpty ? invoice.referencia : invoice.numeroFactura)}.'),
                    const SizedBox(height: 18),
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: _Card('Datos del cliente', [
                            _Field('Cliente', invoice.cliente),
                            const _Field('Identificación', ''),
                            const _Field('Dirección', ''),
                            const _Field('Teléfono', ''),
                          ])),
                          const SizedBox(width: 16),
                          Expanded(
                              child: _Card('Factura relacionada', [
                            _Field(
                                'N.º factura',
                                invoice.numeroFactura.isEmpty
                                    ? invoice.referencia
                                    : invoice.numeroFactura),
                            _Field('Fecha de emisión', invoice.fecha),
                            _Field('Fecha de cancelación',
                                _lastPaymentDate(payments)),
                            _Field('Moneda', 'USD — Dólar estadounidense'),
                          ])),
                        ]),
                    const SizedBox(height: 18),
                    Row(children: [
                      Expanded(
                          child: _Metric(
                              'Total de la factura', _money(invoice.venta))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _Metric(
                              'Total pagado', _money(invoice.totalAbonos))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: _Metric('Saldo pendiente', '\$0,00',
                              success: true))
                    ]),
                    const SizedBox(height: 22),
                    const Text('Historial de abonos',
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
                          for (var i = 0; i < payments.length; i++)
                            _PaymentLine(
                                index: i + 1,
                                payment: payments[i],
                                last: i == payments.length - 1),
                        ])),
                    const SizedBox(height: 12),
                    Container(
                        padding: const EdgeInsets.all(17),
                        decoration: BoxDecoration(
                            color: _wineDark,
                            borderRadius: BorderRadius.circular(14)),
                        child: Row(children: [
                          Expanded(
                            child: Text(
                                'Total recibido en ${payments.length} abonos',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700)),
                          ),
                          const SizedBox(width: 12),
                          Text(_money(invoice.totalAbonos),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900))
                        ])),
                    const SizedBox(height: 20),
                    _Notice(
                        'Código determinístico: ${data.receiptNumber}. Este documento es un comprobante interno de pago; no reemplaza la factura electrónica autorizada por el SRI.',
                        gold: true),
                  ])),
          Container(
              padding: const EdgeInsets.all(18),
              color: const Color(0xFFFBF7F9),
              child: const Center(
                  child: Text(
                      'Comprobante generado localmente bajo demanda · Cosméticos HG',
                      style:
                          TextStyle(color: Color(0xFF6F636A), fontSize: 12)))),
        ]),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge();
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: const Color(0xFFE4F5EC),
          border: Border.all(color: PaymentReceiptWidget._green),
          borderRadius: BorderRadius.circular(99)),
      child: const Text('✓ PAGADA EN SU TOTALIDAD',
          style: TextStyle(
              color: PaymentReceiptWidget._green,
              fontWeight: FontWeight.w800,
              fontSize: 12)));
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
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
            width: 125,
            child: Text(label,
                style: const TextStyle(
                    color: Color(0xFF6F636A),
                    fontSize: 12,
                    fontWeight: FontWeight.w700))),
        Expanded(
            child: Text(_available(value),
                style: const TextStyle(fontWeight: FontWeight.w700)))
      ]));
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
      {required this.index, required this.payment, required this.last});
  final int index;
  final Abono payment;
  final bool last;
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          border: last
              ? null
              : const Border(
                  bottom: BorderSide(color: PaymentReceiptWidget._line))),
      child: Row(children: [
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
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              'Fecha: ${payment.fecha == null ? 'No disponible' : _date(payment.fecha!)}',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          Text('Recibo: ${payment.numeroRecibo?.toString() ?? 'No disponible'}',
              style: const TextStyle(color: Color(0xFF6F636A), fontSize: 12)),
          Text('Comentario: ${_available(payment.comentario)}',
              style: const TextStyle(color: Color(0xFF6F636A), fontSize: 12))
        ])),
        Text(_money(payment.valor),
            style: const TextStyle(
                color: PaymentReceiptWidget._green,
                fontWeight: FontWeight.w900))
      ]));
}

String _available(String value, [String fallback = 'No disponible']) {
  final result = value.trim();
  return result.isEmpty ? fallback : result;
}

String _money(double value) =>
    '\$${value.toStringAsFixed(2).replaceAll('.', ',')}';
String _date(DateTime value) =>
    '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
String _lastPaymentDate(List<Abono> payments) {
  for (final payment in payments.reversed) {
    if (payment.fecha != null) return _date(payment.fecha!);
  }
  return 'No disponible';
}
