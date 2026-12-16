import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../data/mock_data.dart' show Json;
import 'game_channel.dart';

/// Hands the bundled game files to the WebView on this phone only. Browsers
/// refuse WebAssembly, saved files and sound from plain `file:` pages.
class GameServer {
  GameServer._(this._server);

  final HttpServer _server;
  int get port => _server.port;

  /// Usually the same port, so that the game finds its settings again.
  static Future<GameServer> start() async {
    for (final port in const [38471, 38472, 38473, 0]) {
      try {
        final s = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
        final g = GameServer._(s);
        s.listen(g._answer, onError: (Object e) => debugPrint('Game file: $e'));
        return g;
      } on SocketException {
        if (port == 0) rethrow;
      }
    }
    throw const SocketException('No free port');
  }

  static const _types = {
    'html': 'text/html; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'css': 'text/css; charset=utf-8',
    'json': 'application/json; charset=utf-8',
    'wasm': 'application/wasm',
    'glb': 'model/gltf-binary',
    'webp': 'image/webp',
    'png': 'image/png',
    'mp3': 'audio/mpeg',
    'm4a': 'audio/mp4',
    'ttf': 'font/ttf',
    'woff2': 'font/woff2',
  };

  Future<void> _answer(HttpRequest q) async {
    final r = q.response;
    try {
      final path = q.uri.pathSegments.join('/');
      if (q.method != 'GET' || path.isEmpty || path.contains('..')) {
        r.statusCode = HttpStatus.notFound;
      } else {
        final b = await rootBundle.load('assets/game/$path');
        r.headers
          ..set(
            HttpHeaders.contentTypeHeader,
            _types[path.split('.').last.toLowerCase()] ??
                'application/octet-stream',
          )
          // Names in assets/ change with their content, so the WebView may keep
          // those files and what it has already prepared from them.
          ..set(
            HttpHeaders.cacheControlHeader,
            path.startsWith('assets/')
                ? 'public, max-age=31536000, immutable'
                : 'no-cache',
          )
          ..contentLength = b.lengthInBytes;
        r.add(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
      }
    } on FlutterError {
      r.statusCode = HttpStatus.notFound; // not part of the game
    } catch (e) {
      debugPrint('Game file failed: $e');
    }
    try {
      await r.close();
    } catch (e) {
      debugPrint('Game file was not taken: $e');
    }
  }

  Future<void> stop() => _server.close(force: true);
}

/// The game in the phone's WebView.
class GameView extends StatefulWidget {
  const GameView({
    super.key,
    required this.game,
    required this.channel,
    required this.onMessage,
    required this.onError,
  });

  final String game;
  final GameChannel channel;
  final ValueChanged<Json> onMessage;
  final ValueChanged<String> onError;

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> {
  GameServer? _server;
  WebViewController? _web;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    if (WebViewPlatform.instance == null) {
      // Desktop builds have no WebView.
      scheduleMicrotask(
        () => widget.onError(
          '3D adventures run on Android, iPhone and in the browser.',
        ),
      );
      return;
    }
    try {
      final server = await GameServer.start();
      if (!mounted) return unawaited(server.stop());
      _server = server;
      final home = 'http://127.0.0.1:${server.port}/';
      final apple = WebViewPlatform.instance is WebKitWebViewPlatform;
      final web = WebViewController.fromPlatformCreationParams(
        apple
            ? WebKitWebViewControllerCreationParams(
                allowsInlineMediaPlayback: true,
                mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
              )
            : const PlatformWebViewControllerCreationParams(),
      );
      final p = web.platform;
      if (p is AndroidWebViewController) {
        await p.setMediaPlaybackRequiresUserGesture(false);
      }
      await web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await web.setBackgroundColor(const Color(0xFF0B0A08));
      // The game's warnings (a sound that would not start, a file that failed) show in the
      // device log, so a problem on a phone can be read over USB.
      await web.setOnConsoleMessage(
        (m) => debugPrint('Game ${m.level.name}: ${m.message}'),
      );
      await web.addJavaScriptChannel(
        'MaatramApp',
        onMessageReceived: (m) {
          final msg = GameChannel.read(m.message);
          if (msg != null && mounted) widget.onMessage(msg);
        },
      );
      await web.setNavigationDelegate(
        NavigationDelegate(
          // The game never leaves its own pages.
          onNavigationRequest: (r) =>
              r.url.startsWith(home) || r.url == 'about:blank'
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (e) {
            if (e.isForMainFrame ?? false) {
              if (mounted) widget.onError('The adventure could not be opened.');
            }
            debugPrint('Game page: ${e.description}');
          },
        ),
      );
      widget.channel.post = (text) => web
          .runJavaScript(
            'window.maatramReceive && window.maatramReceive(${jsonEncode(text)})',
          )
          .catchError((Object e) => debugPrint('Message not delivered: $e'));
      await web.loadRequest(
        Uri.parse(
          '${home}index.html',
        ).replace(
          queryParameters: {
            'game': widget.game,
            'local': '1',
            if (gamePerf) 'perf': '1',
          },
        ),
      );
      if (mounted) setState(() => _web = web);
    } catch (e) {
      debugPrint('Game view: $e');
      if (mounted) widget.onError('The adventure could not be opened.');
    }
  }

  @override
  void dispose() {
    widget.channel.post = null;
    // Leaving the page stops the sound and frees the graphics memory at once.
    _web?.loadRequest(Uri.parse('about:blank')).ignore();
    _server?.stop().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _web == null
      ? const ColoredBox(color: Color(0xFF0B0A08), child: SizedBox.expand())
      : WebViewWidget(controller: _web!);
}
