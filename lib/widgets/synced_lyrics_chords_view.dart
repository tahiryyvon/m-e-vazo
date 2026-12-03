import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/web_lyrics_service.dart';
import '../utils/title_parser.dart';
import '../controllers/music_player_controller.dart';
import '../models/chord_event.dart';
import 'chord_diagram.dart';
import 'harmonic_info_bar.dart';

/// Main split view: chord diagram on top, auto-scrolling synchronized lyrics below.
class SyncedLyricsChordsView extends StatefulWidget {
  final MusicPlayerController controller;
  final Duration currentPosition;
  final double lyricFontSize;
  final bool showChordsHeader;

  /// Fixed height for the lyrics area (mobile portrait: half the screen);
  /// the chords viewer then scrolls in whatever space is left. When null the
  /// lyrics take all the space not used by the chords viewer.
  final double? lyricsHeight;

  const SyncedLyricsChordsView({
    super.key,
    required this.controller,
    required this.currentPosition,
    this.lyricFontSize = 18,
    this.showChordsHeader = true,
    this.lyricsHeight,
  });

  @override
  State<SyncedLyricsChordsView> createState() => _SyncedLyricsChordsViewState();
}

class _SyncedLyricsChordsViewState extends State<SyncedLyricsChordsView> {
  final ScrollController _scrollController = ScrollController();
  int _lastScrolledIndex = -1;
  Object? _lastLyrics;
  Duration? _lastPlainPosition;
  Duration? _lastPlainDuration;
  double? _lastPlainExtent;
  PlaybackState? _lastPlainState;

  Duration? get _plainDuration {
    final duration = widget.controller.currentDuration;
    if (duration != null && duration > Duration.zero) return duration;
    return null;
  }

  void _scrollPlainLyrics() {
    final duration = _plainDuration;
    if (duration == null || !_scrollController.hasClients) return;
    final position = widget.currentPosition;
    final extent = _scrollController.position.maxScrollExtent;
    final state = widget.controller.state;
    if (_lastPlainPosition == position && _lastPlainDuration == duration &&
        _lastPlainExtent == extent && _lastPlainState == state) {
      return;
    }
    final previous = _lastPlainPosition;
    final seek = previous == null || position < previous ||
        (position - previous).inMilliseconds > 2000;
    final target = extent * (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
    _lastPlainPosition = position;
    _lastPlainDuration = duration;
    _lastPlainExtent = extent;
    _lastPlainState = state;
    if (seek || state != PlaybackState.playing || MediaQuery.of(context).disableAnimations) {
      _scrollController.jumpTo(target);
    } else {
      _scrollController.animateTo(target,
          duration: const Duration(milliseconds: 900), curve: Curves.linear);
    }
  }
  // One GlobalKey per lyric line — allows Scrollable.ensureVisible to find
  // the exact render position and scroll it precisely to the centre.
  final List<GlobalKey> _lyricKeys = [];

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SyncedLyricsChordsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeScrollToActive();
  }

  void _maybeScrollToActive() {
    if (!mounted) return;
    final lyrics = widget.controller.lyrics;
    if (!identical(lyrics, _lastLyrics)) {
      _lastLyrics = lyrics;
      _lastScrolledIndex = -1;
      _lastPlainPosition = null;
    }
    if (lyrics?.firstOrNull?.isSynced == false) {
      _scrollPlainLyrics();
      return;
    }
    final idx = widget.controller.currentLyricIndex;
    if (idx < 0 || idx == _lastScrolledIndex) return;
    if (!_scrollController.hasClients) return;
    if (idx >= _lyricKeys.length) return;

    _lastScrolledIndex = idx;

    final key = _lyricKeys[idx];
    final ctx = key.currentContext;
    if (ctx == null) return;

    // alignment: 0.5 places the active line at the vertical centre of the viewport
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _maybeScrollToActive());
        final currentChord = widget.controller.currentChord;
        final nextChord = widget.controller.nextChord;
        final allLyrics = widget.controller.lyrics;
        final currentLyricIndex = widget.controller.currentLyricIndex;

        return Column(
          children: [
            if (allLyrics != null && allLyrics.isNotEmpty && !allLyrics.first.isSynced)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(_plainDuration == null
                        ? 'Paroles non synchronisées · durée audio en attente'
                        : 'Défilement automatique estimé · paroles non synchronisées',
                        style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    if (allLyrics.first.sourceUrl != null)
                      TextButton(
                        onPressed: () => _openSource(allLyrics.first.sourceUrl!),
                        child: Text('Source : ${allLyrics.first.sourceUrl!.host}'),
                      ),
                  ],
                ),
              ),
            // ── Lyrics Section ─────────────────────────────────────
            if (widget.lyricsHeight != null)
              SizedBox(
                height: widget.lyricsHeight,
                child: allLyrics != null && allLyrics.isNotEmpty
                    ? _buildLyricsList(allLyrics, currentLyricIndex)
                    : _buildLyricsPlaceholder(),
              )
            else
              Expanded(
                child: allLyrics != null && allLyrics.isNotEmpty
                    ? _buildLyricsList(allLyrics, currentLyricIndex)
                    : _buildLyricsPlaceholder(),
              ),

            // ── Bottom Chords Viewer (Only when showChordsHeader is enabled, e.g. mobile) ────
            // Mobile portrait: chips and finger-position diagrams are fixed
            // (always visible); only key/capo/palette scroll in the leftover.
            if (widget.showChordsHeader && widget.lyricsHeight != null) ...[
              _buildBottomChordsViewer(currentChord, nextChord, allLyrics, currentLyricIndex,
                  includeHarmonicBar: false),
              Expanded(
                child: Container(
                  width: double.infinity,
                  color: const Color(0xFF141418).withValues(alpha: 0.95),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                    child: HarmonicInfoBar(controller: widget.controller),
                  ),
                ),
              ),
            ] else if (widget.showChordsHeader)
              _buildBottomChordsViewer(currentChord, nextChord, allLyrics, currentLyricIndex),
          ],
        );
      },
    );
  }

  Widget _buildBottomChordsViewer(
    ChordEvent? currentChord,
    ChordEvent? nextChord,
    List<dynamic>? allLyrics,
    int currentLyricIndex, {
    bool includeHarmonicBar = true,
  }) {
    // Audio time is authoritative; lyric lines must not select active chords.
    final displayChords = <ChordEvent>[
      if (currentChord != null) currentChord,
      if (nextChord != null && nextChord.chordName != currentChord?.chordName) nextChord,
    ];

    final hasChords = displayChords.isNotEmpty || currentChord != null;
    if (!hasChords && !widget.showChordsHeader) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF141418).withValues(alpha: 0.95),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(
          top: BorderSide(
            color: const Color(0xFFFF8C00).withValues(alpha: 0.3),
            width: 1.2,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      padding: EdgeInsets.symmetric(
        horizontal: 14,
        vertical: widget.showChordsHeader ? 4 : 10,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Row with Line Chords / Active chords
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFF8C00).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.music_note_rounded, size: 14, color: Color(0xFFFF8C00)),
                    const SizedBox(width: 4),
                    Text(
                      'ACCORDS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: const Color(0xFFFF8C00).withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: displayChords.map((c) {
                      final isActive = c.chordName == currentChord?.chordName;
                      return _buildChordPill(c, isActive);
                    }).toList(),
                  ),
                ),
              ),
              if (!widget.showChordsHeader && widget.controller.musicalKey != null) ...[
                const SizedBox(width: 6),
                HarmonicInfoBar(controller: widget.controller),
              ],
            ],
          ),

          // Mobile: the finger-position diagram comes first, right under the
          // chips, so it is always visible; key/capo/palette follow below.
          if (widget.showChordsHeader && currentChord != null) ...[
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ChordDiagram(chord: currentChord, size: 66),
                if (nextChord != null) ...[
                  const SizedBox(width: 20),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'SUIVANT',
                        style: TextStyle(
                          fontSize: 8,
                          color: Colors.white.withValues(alpha: 0.3),
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Opacity(
                        opacity: 0.45,
                        child: ChordDiagram(chord: nextChord, size: 46),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ],
          if (widget.showChordsHeader && includeHarmonicBar) ...[
            const SizedBox(height: 6),
            HarmonicInfoBar(controller: widget.controller),
          ],
        ],
      ),
    );
  }

  Widget _buildChordPill(ChordEvent chord, bool isActive) {
    return GestureDetector(
      onTap: () => widget.controller.seek(chord.timestamp),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        decoration: BoxDecoration(
          color: isActive
              ? const Color(0xFFFF8C00)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isActive
                ? const Color(0xFFFFB03B)
                : Colors.white.withValues(alpha: 0.15),
            width: isActive ? 1.5 : 1,
          ),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: const Color(0xFFFF8C00).withValues(alpha: 0.4),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          chord.chordName,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: isActive ? Colors.black : const Color(0xFFFFB03B),
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildLyricsList(List<dynamic> lyrics, int currentIndex) {
    if (lyrics.isNotEmpty && !lyrics.first.isSynced) {
      // Lay out the complete plain text so wrapping, stanza gaps and font
      // scaling determine an exact scroll distance (no lazy extent estimate).
      return SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final lyric in lyrics)
            InkWell(onTap: null, child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Text(lyric.text, textAlign: TextAlign.center,
                style: TextStyle(fontSize: widget.lyricFontSize,
                    color: Colors.white70, height: 1.5)),
            )),
        ]),
      );
    }
    // Rebuild key list when lyrics change size
    if (_lyricKeys.length != lyrics.length) {
      _lyricKeys.clear();
      for (int i = 0; i < lyrics.length; i++) {
        _lyricKeys.add(GlobalKey());
      }
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      itemCount: lyrics.length,
      itemBuilder: (context, index) {
        final lyric = lyrics[index];
        final isCurrent = index == currentIndex;
        final isPast = index < currentIndex;

        return InkWell(
          key: _lyricKeys[index],
          onTap: lyric.isSynced ? () => widget.controller.seek(lyric.timestamp) : null,
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: isCurrent
                  ? const Color(0xFFFF8C00).withValues(alpha: 0.12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: isCurrent
                  ? Border.all(color: const Color(0xFFFF8C00).withValues(alpha: 0.25), width: 1)
                  : null,
            ),
            child: Center(
              child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 250),
                style: TextStyle(
                  fontSize: isCurrent
                      ? widget.lyricFontSize
                      : widget.lyricFontSize * 0.84,
                  fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
                  color: isCurrent
                      ? const Color(0xFFFFAA33)
                      : isPast
                          ? Colors.white.withValues(alpha: 0.22)
                          : Colors.white.withValues(alpha: 0.55),
                  height: 1.4,
                ),
                child: Text(
                  lyric.text.isEmpty && lyric.isSynced ? '♫' : lyric.text,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openSource(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Show an actionable failure without disturbing playback.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Impossible d’ouvrir le navigateur.')),
      );
    }
  }

  Widget _buildLyricsPlaceholder() {
    final isLoading = widget.controller.isLoadingLyrics;
    final hasSong = widget.controller.currentSong != null;

    if (isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: const Color(0xFFFF8C00).withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Recherche des paroles…',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.35), fontSize: 14),
            ),
            const SizedBox(height: 6),
            Text(
              'LRCLIB puis recherche web · la lecture continue',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.2), fontSize: 11),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.lyrics_rounded, size: 48, color: Colors.white.withValues(alpha: 0.1)),
          const SizedBox(height: 12),
          Text(
            hasSong ? 'Paroles introuvables' : 'Lance un morceau pour voir les paroles',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.3), fontSize: 14),
          ),
          if (hasSong)
            TextButton.icon(
              icon: const Icon(Icons.open_in_new),
              label: const Text('Rechercher les paroles sur le Web'),
              onPressed: () {
                final song = widget.controller.currentSong!;
                final parsed = TitleParser.extractArtistAndTitle(song.title, song.artist);
                _openSource(WebLyricsService.searchUrl(parsed.title, parsed.artist));
              },
            ),
        ],
      ),
    );
  }
}
