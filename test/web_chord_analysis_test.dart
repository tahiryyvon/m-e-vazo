// L'analyse Web (22 050 Hz, fenêtre 4096, pas 1024) doit trouver les mêmes
// accords, aux mêmes instants, que l'analyse Android (44 100 Hz).
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_lyrics_player/services/audio_chord_detector_service.dart';
import 'package:guitar_lyrics_player/services/web_chord_analysis.dart';

const int _sr = 44100;
const List<double> _stringOpen = [82.41, 110.00, 146.83, 196.00, 246.94, 329.63];
const Map<String, List<int>> _shapes = {
  'G': [3, 2, 0, 0, 0, 3],
  'Em': [0, 2, 2, 0, 0, 0],
  'C': [-1, 3, 2, 0, 1, 0],
  'D': [-1, -1, 0, 2, 3, 2],
  'Am': [-1, 0, 2, 2, 1, 0],
};

Float32List _synth(List<MapEntry<String, double>> seq) {
  final total = seq.fold<int>(0, (a, e) => a + (e.value * _sr).round());
  final out = Float32List(total);
  final rng = math.Random(7);
  var offset = 0;
  for (final e in seq) {
    final n = (e.value * _sr).round();
    final shape = _shapes[e.key]!;
    for (var s = 0; s < 6; s++) {
      if (shape[s] < 0) continue;
      final f = _stringOpen[s] * math.pow(2, shape[s] / 12);
      for (var i = 0; i < n; i++) {
        final t = i / _sr;
        var v = 0.0;
        for (var h = 1; h <= 4; h++) {
          v += math.sin(2 * math.pi * f * h * t) / h;
        }
        out[offset + i] += 0.12 * v * math.exp(-t * 1.5);
      }
    }
    for (var i = 0; i < n; i++) {
      out[offset + i] += (rng.nextDouble() - 0.5) * 0.01;
    }
    offset += n;
  }
  return out;
}

/// Rééchantillonnage simple 44 100 → 22 050 Hz (le navigateur fait mieux).
Float32List _half(Float32List pcm) {
  final out = Float32List(pcm.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = (pcm[2 * i] + pcm[2 * i + 1]) / 2;
  }
  return out;
}

void main() {
  test('mêmes accords et mêmes instants qu\'Android', () {
    final pcm = _synth(const [
      MapEntry('G', 2.0), MapEntry('Em', 2.0), MapEntry('C', 2.0),
      MapEntry('D', 2.0), MapEntry('Am', 2.0), MapEntry('G', 2.0),
    ]);
    final android = AudioChordDetectorService.analyzePcm(pcm, _sr).chords;
    final web = WebChordAnalysis.analyze(_half(pcm))!.chords;
    expect(web.map((c) => c.chordName).toList(),
        android.map((c) => c.chordName).toList());
    for (var i = 0; i < web.length; i++) {
      expect(
          (web[i].timestamp - android[i].timestamp).inMilliseconds.abs(),
          lessThan(100),
          reason: web[i].chordName);
    }
    expect(web.map((c) => c.chordName),
        containsAllInOrder(['G', 'Em', 'C', 'D', 'Am', 'G']));
  });

  test('tempo trouvé à 22 050 Hz', () {
    const sr = WebChordAnalysis.sampleRate;
    final pcm = _half(_synth(const [MapEntry('C', 20.0)]));
    final rng = math.Random(3);
    // Coups percussifs à 100 BPM, premier temps à 0,25 s.
    for (var beat = 0.25; beat < 19.5; beat += 0.6) {
      final start = (beat * sr).round();
      for (var n = 0; n < (0.03 * sr).round(); n++) {
        pcm[start + n] += (rng.nextDouble() * 2 - 1) * 0.8 * math.exp(-n / 100);
      }
    }
    final result = WebChordAnalysis.analyze(pcm)!;
    expect(result.bpm, isNotNull);
    expect((result.bpm! - 100).abs(), lessThan(1.5));
    final phase = result.firstBeat!.inMilliseconds % 600;
    expect(math.min((phase - 250).abs(), 600 - (phase - 250).abs()), lessThan(40));
  });

  test('trop court : pas d\'analyse', () {
    expect(WebChordAnalysis.analyze(Float32List(1000)), isNull);
  });

  test('durée de calcul pour 4 minutes (indicatif)', () {
    final pcm = _half(_synth([
      for (var i = 0; i < 30; i++) ...const [
        MapEntry('G', 2.0), MapEntry('Em', 2.0), MapEntry('C', 2.0), MapEntry('D', 2.0),
      ],
    ]));
    final sw = Stopwatch()..start();
    final result = WebChordAnalysis.analyze(pcm);
    // ignore: avoid_print
    print('Analyse Web de 240 s : ${sw.elapsedMilliseconds} ms (VM Dart), '
        '${result!.chords.length} accords, tempo ${result.bpm}');
  });
}
