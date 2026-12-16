import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../data/mock_data.dart' show Json;
import 'game_channel.dart';

/// The game in an iframe of the same website.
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
  web.HTMLIFrameElement? _frame;
  late final JSFunction _hear = _onMessage.toJS;

  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', _hear);
    widget.channel.post = (text) => _frame?.contentWindow?.postMessage(
      text.toJS,
      web.window.location.origin.toJS,
    );
  }

  void _onMessage(web.MessageEvent e) {
    // Only our own game, on our own website.
    if (e.origin != web.window.location.origin) return;
    if (_frame == null || e.source != _frame!.contentWindow) return;
    final data = e.data;
    if (!data.isA<JSString>()) return;
    final m = GameChannel.read((data as JSString).toDart);
    if (m != null) widget.onMessage(m);
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _hear);
    widget.channel.post = null;
    _frame?.src = 'about:blank'; // stops sound and frees the graphics memory
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (element) {
      final f = element as web.HTMLIFrameElement;
      _frame = f;
      f
        ..title = 'Volunteer adventure'
        ..allow = 'autoplay; fullscreen'
        ..src =
            '${ui_web.assetManager.getAssetUrl('assets/game/index.html')}'
            '?game=${Uri.encodeQueryComponent(widget.game)}'
            '${gamePerf ? '&perf=1' : ''}';
      f.style
        ..border = '0'
        ..width = '100%'
        ..height = '100%';
      f.addEventListener('load', ((web.Event _) => f.focus()).toJS);
    },
  );
}
