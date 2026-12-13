/// Captured/picked media that works on Android, iOS and the web.
/// On mobile a "path" is a temp file; in the browser it is a `blob:` URL.
library;

export 'local_media_io.dart'
    if (dart.library.js_interop) 'local_media_web.dart';
