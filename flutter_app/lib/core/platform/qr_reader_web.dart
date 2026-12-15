import 'dart:js_interop';

import 'package:image_picker/image_picker.dart' show XFile;
import 'package:mobile_scanner/mobile_scanner.dart';

/// Defined by `web/scanner/scanner.js`.
@JS('maatramQr')
external _Reader? get _reader;

extension type _Reader._(JSObject _) implements JSObject {
  external bool get failed;
  external bool get blurry;
  external void prepare();
  external JSPromise<JSString?> readPhoto(JSUint8Array bytes);
}

/// Loads the camera's reader ahead of time. Every browser uses the app's own
/// one, also those with a reader built in, so that all behave the same.
void prepareQrReader() {
  MobileScannerPlatform.instance.setWebBarcodeReader(
    WebBarcodeReader.zxingWasm,
  );
  _reader?.prepare();
}

/// Whether the camera's reader could not be loaded.
bool get qrReaderFailed => _reader?.failed ?? true;

/// Whether a QR code is in view but too blurry to read.
bool get qrTooBlurry => _reader?.blurry ?? false;

/// The text of the QR code in [photo], or null if none can be read.
Future<String?> readQrFromPhoto(XFile photo) async {
  final reader = _reader;
  if (reader == null) {
    throw const FormatException(
      "The QR reader couldn't be loaded. Reload the page and try again.",
    );
  }
  final bytes = await photo.readAsBytes();
  return (await reader.readPhoto(bytes.toJS).toDart)?.toDart;
}
