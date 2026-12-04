import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:rxdart/rxdart.dart';
// init() est marqué @internal : on l'appelle nous-mêmes car on affiche la vue
// web sans le widget YoutubePlayer du paquet (voir YoutubeEmbedView).
// ignore_for_file: invalid_use_of_internal_member
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

/// État simplifié du lecteur intégré, utilisé par MusicPlayerController.
enum EmbedState { loading, playing, paused, buffering, ended }

/// Lecteur YouTube officiel (IFrame Player API), utilisé sur le **Web
/// uniquement** : un navigateur ne peut pas lire le flux audio YouTube.
/// Windows et Android gardent l'extraction audio d'origine (à ne pas changer).
/// Conséquence sur le Web : pas d'accès au son, donc pas d'analyse d'accords.
///
/// Le contrôleur YouTube (et sa vue web) n'est créé qu'au premier usage :
/// les tests et les plateformes sans WebView ne le touchent jamais.
class YoutubeEmbedPlayer {
  YoutubePlayerController? _youtube;
  bool _initStarted = false;
  final List<StreamSubscription> _subscriptions = [];

  final _position = BehaviorSubject<Duration>.seeded(Duration.zero);
  final _state = BehaviorSubject<EmbedState>.seeded(EmbedState.loading);
  final _error = StreamController<YoutubeError>.broadcast();

  Duration? _duration;
  YoutubeError _lastError = YoutubeError.none;

  /// Position de lecture, mise à jour toutes les 100 ms pendant la lecture.
  Stream<Duration> get positionStream => _position.stream;
  Duration get position => _position.value;

  Stream<EmbedState> get stateStream => _state.stream;
  EmbedState get state => _state.value;

  /// Erreurs du lecteur (vidéo introuvable, intégration interdite…).
  Stream<YoutubeError> get errorStream => _error.stream;

  Duration? get duration => _duration;

  bool get isCreated => _youtube != null;

  /// Contrôleur du paquet, créé à la demande.
  YoutubePlayerController get youtube => _youtube ??= _create();

  YoutubePlayerController _create() {
    final controller = YoutubePlayerController(
      params: const YoutubePlayerParams(
        showControls: true,
        showFullscreenButton: false,
        enableCaption: false,
        strictRelatedVideos: true,
        interfaceLanguage: 'fr',
        // Synchronisation des paroles : position toutes les 100 ms.
        videoStateUpdateInterval: 100,
      ),
    );
    _subscriptions.add(controller.stream.listen((value) {
      final metaDuration = value.metaData.duration;
      if (metaDuration > Duration.zero) _duration = metaDuration;
      // Le paquet garde la dernière erreur dans chaque valeur : on ne
      // signale qu'un changement (remis à zéro à chaque chargement).
      if (value.error != _lastError) {
        _lastError = value.error;
        if (value.error != YoutubeError.none) _error.add(value.error);
      }
      final mapped = switch (value.playerState) {
        PlayerState.playing => EmbedState.playing,
        PlayerState.paused => EmbedState.paused,
        PlayerState.buffering => EmbedState.buffering,
        PlayerState.ended => EmbedState.ended,
        PlayerState.unknown ||
        PlayerState.unStarted ||
        PlayerState.cued =>
          EmbedState.loading,
      };
      if (mapped != _state.value) _state.add(mapped);
    }));
    _subscriptions.add(controller.videoStateStream.listen((videoState) {
      _position.add(videoState.position);
    }));
    return controller;
  }

  /// Charge la page du lecteur dans la vue web. Appelé par la vue quand elle
  /// est montée (certaines plateformes créent la vue web à ce moment-là).
  Future<void> attach() async {
    if (_initStarted) return;
    _initStarted = true;
    try {
      await youtube.init();
    } catch (e) {
      _initStarted = false;
      debugPrint('[YoutubeEmbedPlayer] init error: $e');
      rethrow;
    }
  }

  /// Charge et lance la vidéo [videoId].
  Future<void> load(String videoId, {Duration? knownDuration}) async {
    _duration = knownDuration;
    _position.add(Duration.zero);
    _state.add(EmbedState.loading);
    // Oublie l'erreur de la vidéo précédente.
    _lastError = YoutubeError.none;
    youtube.update(error: YoutubeError.none);
    await youtube.loadVideoById(videoId: videoId);
  }

  Future<void> play() => youtube.playVideo();

  Future<void> pause() async {
    if (_youtube == null) return;
    await youtube.pauseVideo();
  }

  /// Arrête la vidéo (passage à un fichier local, par exemple).
  Future<void> stop() async {
    if (_youtube == null || !_initStarted) return;
    try {
      await youtube.stopVideo();
    } catch (e) {
      debugPrint('[YoutubeEmbedPlayer] stop error: $e');
    }
    _position.add(Duration.zero);
    _state.add(EmbedState.loading);
  }

  Future<void> seek(Duration position) async {
    _position.add(position);
    final seconds = position.inMilliseconds / 1000;
    if (kIsWeb) {
      // Bug de youtube_player_iframe 6.0.2 sur Web : seekTo envoie
      // « player.seekTo(s, true) », que la page du lecteur rejette (elle ne
      // décode qu'un argument JSON). Avec un seul argument, ça passe.
      await youtube.webViewController.runJavaScript('player.seekTo($seconds)');
      return;
    }
    await youtube.seekTo(seconds: seconds, allowSeekAhead: true);
  }

  /// Volume de 0 à 1 (le lecteur YouTube attend 0 à 100).
  Future<void> setVolume(double volume) async {
    if (_youtube == null) return;
    await youtube.setVolume((volume.clamp(0.0, 1.0) * 100).round());
  }

  Future<void> setMuted(bool muted) async {
    if (_youtube == null) return;
    await (muted ? youtube.mute() : youtube.unMute());
  }

  /// Libère le lecteur (bouton « fermer » quand plus rien ne joue dessus).
  /// Le prochain usage en recrée un neuf.
  Future<void> reset() async {
    final controller = _youtube;
    if (controller == null) return;
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    _subscriptions.clear();
    _youtube = null;
    _initStarted = false;
    _duration = null;
    _lastError = YoutubeError.none;
    _position.add(Duration.zero);
    _state.add(EmbedState.loading);
    try {
      await controller.close();
    } catch (e) {
      debugPrint('[YoutubeEmbedPlayer] close error: $e');
    }
  }

  Future<void> dispose() async {
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    await _position.close();
    await _state.close();
    await _error.close();
    final controller = _youtube;
    if (controller != null) await controller.close();
  }
}

/// Message en français pour une erreur du lecteur YouTube.
String youtubeEmbedErrorMessage(YoutubeError error) => switch (error) {
      YoutubeError.videoNotFound || YoutubeError.cannotFindVideo =>
        'Vidéo introuvable ou privée.',
      YoutubeError.notEmbeddable ||
      YoutubeError.sameAsNotEmbeddable ||
      YoutubeError.sameAsNotEmbeddable2 =>
        "Le propriétaire de cette vidéo interdit sa lecture hors de YouTube. "
            'Essayez une autre version de la chanson.',
      YoutubeError.html5Error => 'Erreur du lecteur vidéo.',
      YoutubeError.invalidParam => 'Identifiant de vidéo invalide.',
      YoutubeError.none => '',
      YoutubeError.unknown => 'Erreur du lecteur YouTube.',
    };
