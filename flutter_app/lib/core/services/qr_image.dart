import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';

/// Reads the QR code in a photo, or returns null if none can be found.
/// Works the same on phones and in the browser.
Future<String?> readQrFromImage(Uint8List bytes) => compute(_read, bytes);

String? _read(Uint8List bytes) {
  var photo = img.decodeImage(bytes);
  if (photo == null) return null;
  photo = img.bakeOrientation(photo);
  // A code can be too fine at one size and readable at another.
  for (final size in const [0, 1200, 700, 400]) {
    final longest = photo.width > photo.height ? photo.width : photo.height;
    if (size != 0 && longest <= size) continue;
    if (size == 0 && longest > 2400) continue;
    final p =
        (size == 0
                ? photo
                : photo.width >= photo.height
                ? img.copyResize(photo, width: size)
                : img.copyResize(photo, height: size))
            .convert(numChannels: 4);
    final source = RGBLuminanceSource(
      p.width,
      p.height,
      p.getBytes(order: img.ChannelOrder.abgr).buffer.asInt32List(),
    );
    for (final binarizer in [
      HybridBinarizer(source),
      GlobalHistogramBinarizer(source),
    ]) {
      try {
        return QRCodeReader()
            .decode(
              BinaryBitmap(binarizer),
              hints: DecodeHints()..put(DecodeHintType.tryHarder),
            )
            .text;
      } on ReaderException {
        continue; // no code at this size; try the next
      }
    }
  }
  return null;
}
