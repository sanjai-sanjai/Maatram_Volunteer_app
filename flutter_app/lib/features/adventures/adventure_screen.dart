import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/backend/adventure_store.dart';
import '../../core/backend/auth_store.dart';
import '../../core/backend/live.dart';
import '../../core/data/mock_data.dart' show Json;
import '../../core/platform/game_channel.dart';
import '../../core/platform/game_view.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/tokens.dart';
import '../../shared/widgets/mq.dart';
import 'adventures.dart';

/// Runs one 3D adventure: full screen, sideways, with saving and the Priority
/// Pass handled here and not in the game.
class AdventureScreen extends StatefulWidget {
  const AdventureScreen({super.key, required this.adventure});

  final Adventure adventure;

  @override
  State<AdventureScreen> createState() => AdventureScreenState();
}

class AdventureScreenState extends State<AdventureScreen>
    with WidgetsBindingObserver {
  final channel = GameChannel();
  String? _error;
  bool _running = false, _restarting = false, _left = false;
  int _attempt = 0;

  String get _id => widget.adventure.id;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    channel.send('dispose');
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// A phone call, another app or a locked screen pauses the adventure.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      channel.send('resume');
      unawaited(AdventureStore.I.sync());
    } else if (state != AppLifecycleState.detached) {
      channel.send('pause');
    }
  }

  Json? get _pass {
    final store = AdventureStore.I;
    if (store.passWaiting(_id)) return {'status': 'pending'};
    final p = store.pass(_id);
    return p.isEmpty ? null : AdventureStore.passMessage(p);
  }

  Future<void> _hello() async {
    // Saved progress should not keep anyone waiting on a slow connection.
    try {
      await AdventureStore.I.load().timeout(const Duration(seconds: 6));
    } on TimeoutException {
      debugPrint('Starting with the progress on this device.');
    }
    if (!mounted) return;
    final user = AuthStore.I.user?.id;
    channel.send('profile', {
      'profile': {
        'name': playerName,
        // Only tells two accounts on one device apart; it is not the real ID.
        'key': Live.on && user != null
            ? 'u${user.hashCode.toUnsigned(32)}'
            : 'guest',
        'signedIn': Live.on,
        'save': _restarting ? null : AdventureStore.I.saved(_id),
        'pass': _pass,
      },
    });
  }

  @visibleForTesting
  void onMessage(Json m) {
    switch (m['type']) {
      case 'ready':
        unawaited(_hello());
      case 'initialized':
        // From now on the back button belongs to the game (see PopScope).
        setState(() => _running = true);
        debugPrint('Adventure started in ${m['ms']} ms, ${m['bytes']} bytes.');
      case 'restart':
        _restarting = true;
      case 'checkpoint' || 'completed':
        final save = m['save'];
        if (save is Map) {
          unawaited(
            AdventureStore.I.save(
              _id,
              save.cast<String, dynamic>(),
              score: (m['score'] as num?)?.toInt() ?? 0,
              restart: _restarting,
            ),
          );
          _restarting = false;
        }
      case 'pass':
        if (m['consent'] == true) unawaited(_requestPass());
      case 'exit':
        _leave();
      case 'error':
        debugPrint('Adventure: ${m['message']}');
    }
  }

  Future<void> _requestPass() async {
    final r = await AdventureStore.I.requestPass(_id);
    if (mounted) channel.send('pass', {'pass': r});
  }

  void _leave() {
    if (_left || !mounted) return;
    _left = true;
    if (Navigator.of(context).canPop()) {
      navBack(context);
    } else {
      navReplace(context, '/dashboard');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // The back button first closes what is open inside the game.
      canPop: !_running || _error != null || _left,
      onPopInvokedWithResult: (done, _) {
        if (!done) channel.send('back');
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0A08),
        body: _error != null
            ? _Problem(
                text: _error!,
                onRetry: () => setState(() {
                  _error = null;
                  _running = false;
                  _attempt++;
                }),
                onLeave: _leave,
              )
            : GameView(
                key: ValueKey(_attempt),
                game: _id,
                channel: channel,
                onMessage: onMessage,
                onError: (e) {
                  if (mounted) setState(() => _error = e);
                },
              ),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({
    required this.text,
    required this.onRetry,
    required this.onLeave,
  });

  final String text;
  final VoidCallback onRetry, onLeave;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'The adventure could not start',
                textAlign: TextAlign.center,
                style: mqText(
                  size: 20,
                  weight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                text,
                textAlign: TextAlign.center,
                style: mqText(
                  size: 14,
                  height: 1.5,
                  color: const Color(0xFFD9CDB1),
                ),
              ),
              const SizedBox(height: 20),
              PrimaryButton(
                label: 'Try again',
                showArrow: false,
                onPressed: onRetry,
              ),
              TextButton(
                onPressed: onLeave,
                child: Text(
                  'Back to Dashboard',
                  style: mqText(size: 14, color: MqColors.yellow),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
