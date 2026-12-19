import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'diagnostic_logger.dart';

Future<ShareResultStatus> shareReceiptWithTemporaryFile(
  Uint8List bytes,
  String fileName,
  String reference,
) async {
  final directory = await getTemporaryDirectory();
  final file = File('${directory.path}${Platform.pathSeparator}$fileName');
  await file.writeAsBytes(bytes, flush: true);
  try {
    final result = await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, name: fileName, mimeType: 'image/png')],
      subject: 'Comprobante de pago $reference',
    ));
    return result.status;
  } finally {
    try {
      if (await file.exists()) await file.delete();
    } catch (error, stackTrace) {
      await DiagnosticLogger.instance.warning(
        'Comprobante PNG',
        'No se pudo eliminar el archivo temporal del comprobante',
        code: 'receipt_temp_cleanup_failed',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }
}
