/// Reading QR codes. The browser uses the app's own reader (`web/scanner`),
/// phones use the one built into the system.
library;

export 'qr_reader_io.dart' if (dart.library.js_interop) 'qr_reader_web.dart';
