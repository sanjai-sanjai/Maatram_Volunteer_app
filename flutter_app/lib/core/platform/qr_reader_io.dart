import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/qr_image.dart';

/// Loads the camera's reader ahead of time. Nothing to load on phones.
void prepareQrReader() {}

/// Whether the camera's reader could not be loaded.
bool get qrReaderFailed => false;

/// Whether a QR code is in view but too blurry to read. Phones don't say.
bool get qrTooBlurry => false;

/// The text of the QR code in [photo], or null if none can be read.
Future<String?> readQrFromPhoto(XFile photo) async {
  try {
    final found = await MobileScannerPlatform.instance.analyzeImage(
      photo.path,
      formats: const [BarcodeFormat.qrCode],
    );
    for (final code in found?.barcodes ?? const <Barcode>[]) {
      if (code.rawValue != null) return code.rawValue;
    }
  } on Exception catch (e) {
    debugPrint('The system could not scan the photo: $e');
  }
  // Second opinion, which also works where the system has no reader.
  return readQrFromImage(await photo.readAsBytes());
}
