/// Finds a block of lyrics inside free text such as a YouTube video
/// description or a comment: the longest run of consecutive short lines,
/// ignoring links, hashtags, credits and timestamps.
class LyricsTextExtractor {
  static final _url = RegExp(r'(https?://|www\.)', caseSensitive: false);
  static final _timestamp = RegExp(r'^\(?\d{1,2}:\d{2}');
  static final _hashtagOnly = RegExp(r'^[#@][\w#@ ]*$');
  static final _credit = RegExp(
    r'^(prod|mix|master|real|réal|realisation|réalisation|directed|produced|'
    r'written|composed|arrang|beat|instru|label|follow|suivez|subscribe|abonne|'
    r'stream|écoute|ecoute|listen|download|télécharg|telecharg|available|disponible|'
    r'instagram|facebook|tiktok|twitter|snapchat|spotify|deezer|apple music|itunes|'
    r'booking|contact|merch|©|℗|\(c\)|all rights|tous droits)',
    caseSensitive: false,
  );
  static final _header = RegExp(
    r'^[\[(]?\s*(paroles?|lyrics?|letra|tononkira|texte)\s*(de la chanson|du morceau)?\s*[:\-–)\]]*\s*$',
    caseSensitive: false,
  );
  static final _letters = RegExp(r'[\p{L}]', unicode: true);
  static final _siteNoise = RegExp(
    r'^(home|accueil|menu|sign in|log in|login|sign up|register|connexion|inscription|'
    r'privacy policy|terms of (use|service)|cookie(s| policy| settings)?|'
    r'politique de confidentialit[eé]|accepter les cookies|accept all cookies|'
    r'read more|lire la suite|related (songs|articles)|recommended|'
    r'leave a (reply|comment)|post a comment|add a comment|laisser un commentaire|'
    r'lyrics (not available|unavailable|coming soon)|paroles (indisponibles|introuvables))\b',
    caseSensitive: false,
  );
  static final _commentNoise = RegExp(
    r'\b(who.s (listening|here)|anyone (listening|here)|this (song|video) (is|was)|'
    r'love this (song|video)|thanks for (sharing|uploading)|like if you|'
    r'cette chanson (est|me)|merci pour (le partage|cette vid[eé]o))\b',
    caseSensitive: false,
  );

  /// Conservative structural check, not proof of authenticity. Keep repeats
  /// (choruses) but reject menus, promotions and blocks of user reactions.
  static bool isPlausibleBlock(List<String> lines, {int minLines = 8}) {
    final filled = lines.where((line) => line.trim().isNotEmpty &&
        !RegExp(r'^\[.{1,60}\]$').hasMatch(line.trim())).toList();
    if (filled.length < minLines || filled.length > 1500) return false;
    if (filled.where(isLyricLine).length < filled.length * 0.85) return false;
    if (filled.where((line) => _siteNoise.hasMatch(line) || _commentNoise.hasMatch(line)).length >=
        (filled.length * 0.15).ceil()) {
      return false;
    }
    final words = filled.join(' ').split(RegExp(r'\s+'));
    return words.length >= filled.length * 2 &&
        filled.toSet().length >= (minLines > 2 ? 3 : 2);
  }

  /// Returns the lyric lines (blank lines kept as stanza separators) or null
  /// when no block of at least [minLines] plausible lines exists.
  static List<String>? extract(String text, {int minLines = 8}) {
    final raw = text.split('\n').map((l) => l.replaceAll(RegExp(r'[ \t ]+'), ' ').trim()).toList();

    // Best run of lyric lines; a single blank line does not break a run,
    // anything else (link, credit, long prose, timestamp) does.
    List<String>? best;
    var bestCount = 0;
    var run = <String>[];
    var runCount = 0;
    var blankStreak = 0;
    void close() {
      if (runCount > bestCount) {
        best = List.of(run);
        bestCount = runCount;
      }
      run = [];
      runCount = 0;
      blankStreak = 0;
    }

    for (final line in raw) {
      if (line.isEmpty) {
        blankStreak++;
        if (blankStreak > 1) {
          close();
        } else if (run.isNotEmpty) {
          run.add('');
        }
        continue;
      }
      blankStreak = 0;
      if (_header.hasMatch(line)) {
        continue; // "Paroles :" above the text, keep the run going
      }
      if (isLyricLine(line)) {
        run.add(line);
        runCount++;
      } else {
        close();
      }
    }
    close();

    if (best == null || bestCount < minLines) return null;
    final lines = best!;
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    if (!isPlausibleBlock(lines, minLines: minLines)) return null;
    return lines;
  }

  static bool isLyricLine(String line) {
    // Long sung lines exist ("Take my hand, stop, put Van the Man on the
    // jukebox…"); only real paragraphs are rejected on length.
    if (line.length < 2 || line.length > 200) return false;
    if (_url.hasMatch(line) || _timestamp.hasMatch(line)) return false;
    if (_hashtagOnly.hasMatch(line) || _credit.hasMatch(line)) return false;
    if (_siteNoise.hasMatch(line)) return false;
    final letters = _letters.allMatches(line).length;
    return letters >= line.length * 0.5;
  }
}
