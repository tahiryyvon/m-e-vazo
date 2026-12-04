import 'dart:typed_data';

import '../models/chord_event.dart';
import 'audio_chord_detector_service.dart';
import 'tempo_estimator.dart';

/// Analyse d'accords des fichiers importés sur le **Web uniquement**.
///
/// Même algorithme que sur Android (`analyzePcm` + `TempoEstimator`), mais le
/// navigateur rééchantillonne le son à 22 050 Hz : deux fois moins de calcul,
/// car il n'y a pas d'isolate sur le Web et l'analyse bloque l'interface
/// pendant qu'elle tourne. Fenêtre et pas sont divisés par deux : la
/// résolution en fréquence (5,4 Hz) et en temps (46 ms) reste celle
/// d'Android, et le chroma n'utilise que 70–2000 Hz.
class WebChordAnalysis {
  static const int sampleRate = 22050;

  /// [pcm] : son mono à [sampleRate] Hz. Retourne null si trop court.
  static SongChordsResult? analyze(Float32List pcm) {
    if (pcm.length < sampleRate) return null;
    final result = AudioChordDetectorService.analyzePcm(
      pcm,
      sampleRate,
      frameSize: 4096,
      hop: 1024,
    );
    final tempo = TempoEstimator.estimate(pcm, sampleRate);
    return result.withTempo(tempo?.bpm, tempo?.firstBeat);
  }
}
