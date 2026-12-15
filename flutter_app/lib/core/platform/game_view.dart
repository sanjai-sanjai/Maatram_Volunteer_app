/// Shows the 3D game module (assets/game) inside the app: a WebView with a
/// small local server on phones, an iframe in the browser. Only these two
/// files know which one it is.
library;

export 'game_view_io.dart' if (dart.library.js_interop) 'game_view_web.dart';
