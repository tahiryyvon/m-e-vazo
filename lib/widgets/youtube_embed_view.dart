import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/youtube_embed_player.dart';

/// Surface du lecteur YouTube officiel.
///
/// Placée dans HomeScreen, hors de l'IndexedStack des onglets : elle reste
/// montée et visible pendant la lecture, quel que soit l'onglet. YouTube
/// impose un lecteur visible d'au moins 200 × 200 px (vidéo en 16:9 au centre).
/// On n'utilise pas le widget YoutubePlayer du paquet : sur mobile il dessine
/// la vidéo dans une couche superposée qui resterait au-dessus des autres
/// onglets.
class YoutubeEmbedView extends StatefulWidget {
  const YoutubeEmbedView({super.key, required this.embed});

  final YoutubeEmbedPlayer embed;

  /// Taille minimale exigée par YouTube pour un lecteur intégré.
  static const double minSide = 200;

  @override
  State<YoutubeEmbedView> createState() => _YoutubeEmbedViewState();
}

class _YoutubeEmbedViewState extends State<YoutubeEmbedView> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.embed.attach().catchError((Object e) {
      debugPrint('[YoutubeEmbedView] attach error: $e');
    }));
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: Colors.black,
        child: WebViewWidget(
          controller: widget.embed.youtube.webViewController,
        ),
      ),
    );
  }
}
