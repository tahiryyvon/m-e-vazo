import 'dart:js_interop';
import 'dart:typed_data';
import 'package:web/web.dart' as web;

// URLs remain valid for this document, including a track removed while playing.
// The browser releases them on document unload; never persist them to storage.
String createAudioUrl(Uint8List bytes) =>
    web.URL.createObjectURL(web.Blob([bytes.toJS].toJS));

/// Bytes behind a blob URL created for an imported file (same document).
/// Used once per played song to measure its real duration.
Future<Uint8List?> readBlobUrl(String url) async {
  if (!url.startsWith('blob:')) return null;
  try {
    final response = await web.window.fetch(url.toJS).toDart;
    if (!response.ok) return null;
    final buffer = await response.arrayBuffer().toDart;
    return buffer.toDart.asUint8List();
  } catch (_) {
    return null;
  }
}

/// Décode un fichier audio (MP3, M4A, OGG, WAV, FLAC… selon le navigateur)
/// en son mono à [sampleRate] Hz, pour l'analyse d'accords sur le Web.
/// Le navigateur décode et rééchantillonne hors du fil principal.
/// Retourne null si le format n'est pas pris en charge.
Future<Float32List?> decodeAudioMono(Uint8List bytes, int sampleRate) async {
  if (bytes.length > 256 * 1024 * 1024) return null;
  try {
    final context = web.OfflineAudioContext(
        web.OfflineAudioContextOptions(length: 1, sampleRate: sampleRate));
    // decodeAudioData détache le tampon reçu : on lui en donne une copie.
    final copy = Uint8List.fromList(bytes);
    final buffer = await context.decodeAudioData(copy.buffer.toJS).toDart;
    final channels = buffer.numberOfChannels;
    if (channels == 1) {
      return Float32List.fromList(buffer.getChannelData(0).toDart);
    }
    final mono = Float32List(buffer.length);
    for (var c = 0; c < channels; c++) {
      final data = buffer.getChannelData(c).toDart;
      for (var i = 0; i < mono.length; i++) {
        mono[i] += data[i] / channels;
      }
    }
    return mono;
  } catch (_) {
    return null;
  }
}
