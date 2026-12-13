import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Re-creates the Web Audio API effects of the React app by synthesising
/// PCM audio (same oscillators, frequencies and envelopes) and playing it.
class SoundService {
  SoundService._();
  static final SoundService I = SoundService._();
  static const int sampleRate = 22050;

  @visibleForTesting
  bool enabled = true;

  final _players = <AudioPlayer>[];
  final _rnd = math.Random();

  Future<void> _play(Float64List samples, {double volume = 1}) async {
    if (!enabled) return;
    try {
      while (_players.length >= 6) {
        final oldest = _players.removeAt(0);
        unawaited(oldest.dispose());
      }
      final player = AudioPlayer();
      _players.add(player);
      player.onPlayerComplete.listen((_) {
        _players.remove(player);
        player.dispose();
      });
      await player.setVolume(volume.clamp(0, 1).toDouble());
      await player.play(BytesSource(_wav(samples), mimeType: 'audio/wav'));
    } catch (e) {
      debugPrint('Sound playback unavailable: $e');
    }
  }

  /// Celebratory ascending chime: C5, E5, G5, C6 (DashboardBlastPopup).
  Future<void> celebratoryChime() {
    const notes = [523.25, 659.25, 783.99, 1046.5];
    final total = (0.09 * 3 + 0.6) * sampleRate;
    final out = Float64List(total.ceil());
    for (var n = 0; n < notes.length; n++) {
      final start = (n * 0.09 * sampleRate).round();
      final len = (0.6 * sampleRate).round();
      for (var i = 0; i < len && start + i < out.length; i++) {
        final t = i / sampleRate;
        final env = t < 0.02
            ? 0.0001 + (0.24 - 0.0001) * (t / 0.02)
            : 0.24 * math.pow(0.0001 / 0.24, (t - 0.02) / 0.53);
        out[start + i] +=
            math.sin(2 * math.pi * notes[n] * t) * (t > 0.55 ? 0 : env);
      }
    }
    return _play(out);
  }

  /// Typewriter key click (DashboardEntrance.playClickSound).
  Future<void> typeClick(String char) {
    final isSpace = char == ' ';
    final isPeriod = char == '.';
    final master = isPeriod
        ? 0.48
        : isSpace
        ? 0.38
        : 0.44;
    final len = (0.045 * sampleRate).round();
    final out = Float64List(len);
    final noiseLen = isSpace
        ? 0.022
        : isPeriod
        ? 0.02
        : 0.016;
    final noiseTau = isSpace
        ? 0.0055
        : isPeriod
        ? 0.004
        : 0.0035;
    final metalStart = isSpace
        ? 1200.0
        : 2300 + (_rnd.nextDouble() * 300 - 150);
    final metalEnd = isSpace ? 450.0 : 750.0;
    final thudStart =
        (isSpace
            ? 120
            : isPeriod
            ? 175
            : 155) +
        (_rnd.nextDouble() * 24 - 12);
    double metalPhase = 0, thudPhase = 0;
    // simple band-pass-ish colouring of the noise: differentiate white noise
    double prev = 0;
    for (var i = 0; i < len; i++) {
      final t = i / sampleRate;
      var s = 0.0;
      if (t < noiseLen) {
        final w = _rnd.nextDouble() * 2 - 1;
        final hp = w - prev;
        prev = w;
        s +=
            hp *
            0.5 *
            math.exp(-t / noiseTau) *
            0.65 *
            math.pow(0.001 / 0.65, t / noiseLen);
      }
      if (t < 0.026) {
        final f = metalStart * math.pow(metalEnd / metalStart, t / 0.026);
        metalPhase += 2 * math.pi * f / sampleRate;
        s +=
            math.sin(metalPhase) *
            (isSpace ? 0.22 : 0.36) *
            math.pow(0.0001 / 0.3, t / 0.026);
      }
      if (t < 0.042) {
        final f = thudStart * math.pow(36 / thudStart, t / 0.042);
        thudPhase += 2 * math.pi * f / sampleRate;
        final wave = isSpace
            ? math.sin(thudPhase)
            : (2 / math.pi) * math.asin(math.sin(thudPhase));
        s += wave * (isSpace ? 0.44 : 0.38) * math.pow(0.0001 / 0.4, t / 0.042);
      }
      out[i] = s * master;
    }
    return _play(out);
  }

  /// Carriage-return "ding" between typed lines.
  Future<void> carriageReturn() {
    final len = (0.075 * sampleRate).round();
    final out = Float64List(len);
    double phase = 0;
    for (var i = 0; i < len; i++) {
      final t = i / sampleRate;
      final f = t < 0.035
          ? 920 * math.pow(2, t / 0.035)
          : 1840 * math.pow(520 / 1840, (t - 0.035) / 0.04);
      phase += 2 * math.pi * f / sampleRate;
      out[i] = math.sin(phase) * 0.24 * math.pow(0.001 / 0.24, t / 0.075);
    }
    return _play(out);
  }

  /// Generic tone sequence: (frequency, start, duration, gain, type).
  Future<void> tones(
    List<({double f, double start, double dur, double gain, String type})> spec,
  ) {
    final end = spec.fold<double>(0, (m, s) => math.max(m, s.start + s.dur));
    final out = Float64List((end * sampleRate).ceil() + 1);
    for (final s in spec) {
      final st = (s.start * sampleRate).round();
      final n = (s.dur * sampleRate).round();
      for (var i = 0; i < n && st + i < out.length; i++) {
        final t = i / sampleRate;
        final ph = 2 * math.pi * s.f * t;
        final w = switch (s.type) {
          'square' => math.sin(ph) >= 0 ? 1.0 : -1.0,
          'sawtooth' => 2 * ((s.f * t) % 1) - 1,
          'triangle' => (2 / math.pi) * math.asin(math.sin(ph)),
          'noise' => _rnd.nextDouble() * 2 - 1,
          _ => math.sin(ph),
        };
        final env = math.pow(0.001 / 1, t / s.dur).toDouble();
        out[st + i] += w * s.gain * env;
      }
    }
    return _play(out);
  }

  static Uint8List _wav(Float64List samples) {
    final n = samples.length;
    final bytes = ByteData(44 + n * 2);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        bytes.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    bytes.setUint32(4, 36 + n * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    bytes.setUint32(16, 16, Endian.little);
    bytes.setUint16(20, 1, Endian.little);
    bytes.setUint16(22, 1, Endian.little);
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, sampleRate * 2, Endian.little);
    bytes.setUint16(32, 2, Endian.little);
    bytes.setUint16(34, 16, Endian.little);
    str(36, 'data');
    bytes.setUint32(40, n * 2, Endian.little);
    for (var i = 0; i < n; i++) {
      final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
      bytes.setInt16(44 + i * 2, v, Endian.little);
    }
    return bytes.buffer.asUint8List();
  }
}
