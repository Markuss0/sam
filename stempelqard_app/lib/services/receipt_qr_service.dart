import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';

import '../models/receipt.dart';

class ReceiptQrService {
  const ReceiptQrService();

  Future<ReceiptQrCode?> scanImage(String imagePath) async {
    final scanner = BarcodeScanner(
      formats: [
        BarcodeFormat.qrCode,
        BarcodeFormat.dataMatrix,
        BarcodeFormat.pdf417,
        BarcodeFormat.aztec,
      ],
    );

    try {
      final image = InputImage.fromFilePath(imagePath);
      final barcodes = await scanner.processImage(image);
      for (final barcode in barcodes) {
        final payload = barcode.rawValue?.trim();
        if (payload == null || payload.isEmpty) {
          continue;
        }
        return ReceiptQrCode(
          payload: payload,
          format: _formatName(barcode.format),
        );
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      await scanner.close();
    }
  }

  String? _formatName(BarcodeFormat format) {
    return switch (format) {
      BarcodeFormat.qrCode => 'qr_code',
      BarcodeFormat.dataMatrix => 'data_matrix',
      BarcodeFormat.pdf417 => 'pdf417',
      BarcodeFormat.aztec => 'aztec',
      _ => null,
    };
  }
}
