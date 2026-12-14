# Handoff — M'e-Vazo (25 octobre 2026)

## 0. Tâche en cours

Aucune tâche en cours. Dernière mise à jour : 14 décembre 2026.

## État

- Branche `main`, arbre de travail propre. Derniers commits :
  - `7d406fc` feat(platforms) : version Web testée, fichiers locaux navigateur, plein écran, raccourcis clavier, barré sur les diagrammes.
  - `11b1b77` feat(lyrics) : repli web des paroles, lecture non bloquante, durcissement réseau Android.
- `flutter analyze` : aucun problème. `flutter test` : 51 tests verts.
- Artefacts release compilés depuis `7d406fc` :
  - Android : `build/app/outputs/flutter-apk/app-release.apk` (signé avec la clé debug).
  - Windows : `build/windows/x64/runner/Release/` (exe + `data/` + DLL media_kit).
  - Web : `build/web/` (servir en statique, par ex. `python -m http.server 8765 --directory build/web`).

## Ce qui a été vérifié

- Web dans un vrai navigateur : accueil, bibliothèque, lecture de la démo avec accords et paroles synchronisés, aucune erreur console. Le bouton « Plein écran » est en bas à droite.
- Repli web des paroles (hors Web) : LRCLIB puis Google → DuckDuckGo → Bing, première page pertinente, texte non synchronisé avec lien source. Google renvoie une page « JavaScript requis » aux clients non navigateur : DuckDuckGo et Bing prennent le relais.
- Troisième niveau (hors Web) : description puis commentaires de la vidéo YouTube (`YoutubeLyricsService` + `LyricsTextExtractor`). Pour un fichier local, la vidéo est d'abord cherchée sur YouTube. Facebook et les autres réseaux ne sont pas lisibles sans connexion ; non implémentés. Limite connue : certaines pages de commentaires font planter le parseur de `youtube_explode_dart` (FormatException sur le nombre de likes) ; l'app renvoie alors simplement « pas de paroles ».
- Les paroles ne bloquent plus le démarrage de la lecture ; un morceau démarre même sans accords.

## Ajouts du 26 octobre

- Onglet « Écoute micro » : capture PCM (plugin `record`), accord + note dominante en direct (`LiveChordDetector`, `MicListenerService`, `MicListenScreen`). Sur Windows, copie locale du plugin dans `third_party/record_windows` (CMake 3.20 de VS 2019).
- Mobile portrait : paroles sur 50 % de la hauteur du lecteur, diagrammes des doigts fixes sous les pastilles (jamais masqués), tonalité/capo dans une bande défilante, contrôles compacts.
- Android/iOS : le curseur de volume pilote le volume média du système (`volume_controller`) et suit les touches physiques.
- Paroles : troisième niveau via description et commentaires YouTube.

## Audit sécurité / performance du 28 octobre

- Proxy audio local : jeton secret aléatoire dans l'URL, GET/HEAD uniquement, identifiant vidéo validé, délais d'attente, cache des flux borné (64 entrées, 15 min).
- Pages web tierces (paroles) : client `createPublicWebClient` qui n'accepte que HTTPS sur le port 443 vers des adresses IP publiques, connexion directe à l'IP vérifiée (pas de rebinding DNS), TLS validé contre le nom d'hôte, redirections bornées à 3 et revérifiées à chaque saut, corps limité à 2 Mo lu en flux.
- Correctif critique : la première version de ce client ouvrait un socket non chiffré vers le port 443, ce qui cassait toutes les recherches web de paroles. Il ouvre désormais un `SecureSocket` (vérifié en réel : Genius, GitHub).
- Téléchargements d'analyse et fichiers WAV limités à 256 Mo ; écritures disque en flux.
- `YoutubeService` : identifiants vidéo validés (ils servent dans des noms de fichiers), URL de flux expirées après 2 h et limitées à 64, cinq fichiers temporaires au plus sur disque.
- Micro : un découpage du flux sur un nombre impair d'octets ne décale plus les échantillons.
- Import de dossier plafonné (5 000 titres, 50 000 entrées parcourues) ; dossiers illisibles ignorés.
- Bibliothèque : écritures sérialisées, liste rendue paresseusement (tient des milliers de titres).
- Optimisation tentée puis abandonnée : réécriture de la boucle FFT de l'analyse d'accords. Résultat identique mais 33 % plus lente en mesure ; code d'origine conservé.

## Paroles des fichiers locaux (28 octobre)

- LRCLIB reste la première source pour tous les morceaux. Pour un fichier local, la recherche échouait toujours (artiste « Unknown Artist », pas de durée) et l'app passait directement aux sites web.
- Les tags ID3 (titre, artiste, durée) des MP3 sont lus avant la recherche (`AudioTagReader`). Les noms de fichiers sont nettoyés (numéros de piste, tirets bas, tirets longs).
- Sans artiste, LRCLIB cherche par titre seul et retient l'artiste majoritaire ; une durée connue filtre à ±5 s.
- Durée réelle transmise à LRCLIB (`LocalTrackMetadata`) : lue dans l'en-tête du fichier via `audio_decoder.getAudioInfo` sur Android/Windows, ou en relisant l'URL blob du morceau joué sur Web. Elle prime sur la durée déclarée dans les tags. Échec ou délai dépassé (8 s) : simple « durée inconnue ».
- Limite : la durée réduit l'ambiguïté mais ne la supprime pas toujours (versions de durées proches). Les tags M4A/FLAC ne sont pas encore lus.
- Prochaine étape prévue : empreinte audio AcoustID, dès que la clé API sera fournie.

## Métronome et muet chanson (28 octobre)

- Tempo détecté avec les accords, sur le même audio décodé (`TempoEstimator` : attaques, autocorrélation 50–220 BPM, recherche conjointe tempo + premier temps). Mesuré sur signaux de test : tempo à 0,05 BPM près, premier temps à moins de 10 ms.
- `Metronome` : désactivé par défaut, cale ses clics sur la position de lecture de la chanson (suit pause, retour, avance), accent sur le premier temps de chaque mesure de 4. Sons via `audioplayers` en mode basse latence, sans prendre le focus audio. Réglages : ÷2, −1, +1, ×2, retour au tempo détecté, volume propre. Touche T.
- Le bouton haut-parleur (et la touche M) coupe seulement la chanson (gain du lecteur à 0) : métronome, paroles et accords continuent. Sur mobile, le curseur reste le volume de l'appareil (chanson et métronome).
- Web : pas d'analyse audio, donc tempo manuel (120 BPM par défaut, réglable).
- Diagrammes d'accords à hauteur fixe : un accord barré (ligne « Barré · case N ») ne change plus la taille du panneau.
- À vérifier sur appareil : latence réelle des clics (pas de compensation de latence de sortie), en particulier sur Windows et Web.
- Erreur préexistante sur Web : au démarrage, un plugin appelle un canal natif absent (« No implementation found »), déjà présent avant le métronome. Non bloquant, à identifier.

## Déploiement Vercel (3 décembre 2026)

- `vercel.json` : pas de framework, `buildCommand` = `bash tools/vercel_build.sh`, sortie `build/web`. `index.html`, `flutter_bootstrap.js`, le service worker, le manifeste et `version.json` sont servis en `no-cache` (sinon les visiteurs gardent l'ancienne version).
- `tools/vercel_build.sh` : clone Flutter 3.41.9 (même version qu'en local), `pub get`, `flutter build web --release`. `.gitattributes` force LF sur les `.sh`.
- Build web local de contrôle OK (23 min sur ce PC). Page testée : accueil affiché ; seule erreur console = l'erreur de plugin déjà connue, non bloquante.
- À faire côté utilisateur : importer le dépôt GitHub `tahiryyvon/m-e-vazo` dans Vercel ; les réglages viennent de `vercel.json`.
- Relais CORS `api/relay.js` (fonction Node Vercel, `/api/relay?url=…`, 60 s max) :
  - même origine exigée (`sec-fetch-site` ou Origin/Referer) ;
  - hôtes API YouTube (liste fermée) en GET/POST ; `*.googlevideo.com` en GET/HEAD avec Range ; autres sites en GET, HTTPS 443, IP publiques, 2 Mo ; redirections manuelles (3) revérifiées ;
  - `set-cookie` YouTube renvoyé en `x-relay-set-cookie` (le navigateur masque `set-cookie`, youtube_explode en a besoin pour la page vidéo) ;
  - `content-length` retiré quand l'amont était compressé (fetch décompresse ; sinon le navigateur tronquait la réponse).
- Côté Dart : `lib/services/web_relay.dart` (`createRelayedClient()`, `relayMediaUrl()`), qui sur Web envoie tout au relais et ailleurs ne change rien. Branché dans `YoutubeService`, `LocalAudioProxy` web, `createPublicWebClient` (web) et le contrôleur (3e niveau de paroles désormais actif aussi sur Web). Relais configurable au build : `--dart-define=RELAY_URL=…`.
- Vérifié dans le navigateur (serveur Node local imitant Vercel) : recherche YouTube (20 résultats), extraction du flux (MP4/AAC 128 kbps), repli web des paroles (paroles2chansons via DuckDuckGo). `flutter analyze` propre, `flutter test` : 110 verts.
- **Bloquant hors relais (constaté le 3 décembre 2026)** : googlevideo renvoie 403 sur l'audio YouTube, aussi en natif depuis ce PC (script Dart : client par défaut et android → 403 ; tv/androidVr « unplayable » ; ios « unavailable »). Seul le premier Mo passe (plages bornées). youtube_explode_dart 3.1.0 est la dernière version. Pistes : attendre une mise à jour de la bibliothèque, jeton PO, ou autre source audio.
- **Vérifié en production le 3 décembre 2026 sur https://me-vazo.vercel.app/** :
  - site chargé, relais actif ; refus corrects (origine étrangère 403, IP privée 169.254.169.254 → 403) ;
  - recherche YouTube : 20 résultats dans l'app ; paroles LRCLIB synchronisées (Imagine, 32 lignes) ; démo lue avec accords et paroles ;
  - Bing et les sites de paroles passent par le relais ; DuckDuckGo bloque les IP Vercel (403 « error-lite »), Bing prend le relais ;
  - audio YouTube : impossible. Depuis Vercel, YouTube répond « Video … is unavailable » à l'extraction (blocage des IP de datacenter), avant même le 403 googlevideo vu depuis ce PC.
- **YouTube masqué sur le site (3 décembre 2026)** : sur Web, `_playYouTubeSong` ne tente plus la lecture et affiche `MusicPlayerController.youtubeAudioUnavailableOnWeb` ; les paroles se chargent quand même. Bandeau orange au-dessus des résultats de recherche (Web). Le bandeau d'erreur du lecteur est ajouté à la mise en page mobile paysage **sur Web seulement** (`kIsWeb`), pour ne rien changer sur Android. Windows/Android : aucun changement de comportement (consigne de l'utilisateur : ne pas casser ce qui marchait).
- **Vercel** : projet unique `me-vazo` (équipe `tahiry-yvon-rabarisoas-projects`), redéployé à chaque push sur `main`. Le doublon `m-e-vazo` (même dépôt) a été supprimé à la demande de l'utilisateur. CLI Vercel 68.5.0 installée et connectée (`tahiryyvon`), plugin Vercel et MCP `https://mcp.vercel.com` ajoutés à Claude Code.
- **Pourquoi aucune chanson YouTube ne se lit (diagnostic du 3 décembre 2026, toutes plateformes)** : YouTube exige désormais qu'un « défi JavaScript » (paramètre `n` des URL googlevideo) soit résolu avant de livrer l'audio ; sans cela, seul le premier Mo passe puis 403. youtube_explode_dart 3.1.0 ne le fait qu'avec un moteur JS externe (`DenoEJSSolver`, Deno requis), que l'app ne fournit pas. **Décision : ne pas implémenter ce contournement** (c'est une protection anti-robots de YouTube ; un essai de résolveur via Node a été refusé par le garde-fou de l'assistant). Ce qui marche : démo, fichiers locaux, paroles, recherche. Piste légitime à décider avec l'utilisateur : lecteur YouTube officiel intégré (IFrame Player API / WebView), sans accès à l'audio donc sans analyse d'accords.
- Modifications paroles de l'utilisateur commitées le 3 décembre 2026 (`62b24b4`).
- **Enquête « certaines chansons marchent, d'autres non » (4 décembre 2026, Windows natif)** :
  - Le proxy (`local_audio_proxy_io.dart`) prend d'abord le flux **mixte MP4 360p (itag 18, `ratebypass=yes`)**, puis l'audio seul. Le diagnostic du 3 décembre (« tout est bloqué ») testait l'audio seul : il était faux pour l'app.
  - `getManifest` sans client précisé = client `androidSdkless`, puis repli `tv`. Quand ça marche, le flux mixte se télécharge en entier (206, ~2,9 Mo).
  - 1er passage sur 19 vidéos variées : 7 OK, 12 en échec dès le manifeste (« unplayable », « unavailable », « No host specified in URI » = URL chiffrée sans résolveur JS). Le proxy n'a alors aucun flux → « Failed to open http://127.0.0.1:… » dans l'app.
  - 2e passage, client par client sur 8 vidéos : YouTube répond `playabilityStatus = OK` à toutes, mais la bibliothèque échoue de façon **variable d'un appel à l'autre** : la même vidéo passe puis échoue (Ts0XSyWpMnU : OK avec le client par défaut au 1er passage, « unavailable » au 2e, OK avec `android`) ; erreurs « Connection closed before full header » de googlevideo (limitation de débit), 403, flux absents.
  - Conclusion : ce n'est pas une liste fixe de chansons. YouTube décide à chaque requête (expérimentations anti-robots, jetons PO, limitation de débit par IP) s'il donne des flux utilisables au client que la bibliothèque imite. Les nombreux tests de l'assistant ont pu accentuer la limitation sur l'IP de l'utilisateur pendant un moment.
  - **Théorie de l'utilisateur confirmée** (vidéos sans format 360p) : « Me at the zoo » (`jNQXAC9IVRw`, source 144p) n'a **aucun flux mixte**, seulement vidéo seule 144p et audio seul (itags 139/140/249/251). YouTube ne fabrique le flux mixte (itag 18, 360p, `ratebypass=yes`) que si la source atteint 360p. Le proxy prend n'importe quel mixte MP4 (pas spécifiquement 360p), sinon l'audio seul ; or l'audio seul est coupé par YouTube après ~1 Mo (403, même par plages bornées). Donc toute vidéo d'origine < 360p échoue, quel que soit le client.
  - **Fait (4 décembre 2026)** : `LocalAudioProxy._fetchManifest` essaie le client par défaut puis `android`, et refait un tour après 1 s si tout a échoué (timeout 15 s par appel). Le reste du chemin natif est inchangé. Analyse propre, 110 tests verts, compilation Windows OK ; test de lecture par l'utilisateur.
  - **Décision de l'utilisateur** : pas de lecteur YouTube officiel dans les apps Windows/Android, car la détection des accords et des notes n'y fonctionne pas (pas d'accès au son). Le secours par lecteur officiel, commencé puis retiré, n'est pas à refaire. Les vidéos < 360p restent donc illisibles dans les apps.
  - Piste sans contournement (utiliser les clients déjà fournis par la bibliothèque) : dans le proxy, essayer aussi le client `android` et refaire une tentative avant d'abandonner. Modifie le code natif : attendre l'accord de l'utilisateur.
- **Coupures pendant le manifeste (4 décembre 2026, chanson « Hell's Aza Kivikivy », `03yv2XdyDLY`)** : le flux 360p existe et se télécharge (206). Mais pendant `getManifest`, youtube_explode_dart envoie une requête HEAD par flux pour connaître sa taille ; googlevideo coupe parfois la connexion (« Connection closed before full header ») et une seule coupure fait échouer tout le manifeste, d'où « Failed to open 127.0.0.1 ». Le client par défaut répondait aussi « unplayable ». **Correctif** : le `YoutubeExplode` du proxy utilise un `RetryClient` (`package:http/retry.dart`) qui refait une requête coupée (`ClientException`, 2 fois max). Testé par script : les 2 vidéos en échec passent avec le client par défaut (1 et 2 requêtes refaites). Analyse propre, 110 tests verts. Compilation Windows release OK (4 décembre 2026, 2 min 5 s). **Confirmé par l’utilisateur le 4 décembre 2026 : la lecture marche dans l’app Windows.** APK Android recompilé avec ce correctif (4 décembre 2026, 59,1 Mo, `build/app/outputs/flutter-apk/app-release.apk`) ; lecture sur Android non vérifiée (aucun appareil branché).
- **Correctif natif sur le Web ? Non (vérifié le 4 décembre 2026)** : demande de l'utilisateur « Apporte tous ça directement sur le Web ». Testé avec youtube_explode_dart + reprise des requêtes coupées, passé par le relais de production `https://me-vazo.vercel.app/api/relay` : `03yv2XdyDLY` → « Video is unavailable » avec le client par défaut et `android` (la même vidéo passe depuis le PC). YouTube refuse les IP de datacenter de Vercel dès l'extraction ; le navigateur ne peut pas appeler YouTube lui-même (CORS). Le site garde donc le lecteur officiel intégré (sans analyse d'accords). Rien modifié dans le code.
- **Accords des fichiers importés sur le Web (4 décembre 2026)** : demande « Analyse fichiers importés ». Le navigateur décode le fichier (`decodeAudioMono` dans `browser_audio_file_web.dart` : `OfflineAudioContext.decodeAudioData`, mono, 22 050 Hz), puis `WebChordAnalysis` (`lib/services/web_chord_analysis.dart`) applique l'analyse d'Android (`analyzePcm` + `TempoEstimator`) avec fenêtre 4096 et pas 1024 (même résolution qu'Android à 44 100 Hz, moitié du calcul). Branché dans `_loadChords` sous `kIsWeb && localPath` (`_analyzeImportedFileOnWeb`), avant la lecture ; branches natives inchangées. Texte d'aide de la bibliothèque Web mis à jour. Tests : `test/web_chord_analysis_test.dart` (mêmes accords qu'Android à < 100 ms, tempo), 114 tests verts. **Vérifié dans le navigateur intégré** (build web local) : WAV de test G-Em-C-D-Am-G → accords justes au bon moment, tonalité G ; vrai MP3 de 5 Mo → accords, tonalité et tempo (125) affichés ; l'interface se fige ~2,4 s avant le début de la lecture (pas d'isolate sur le Web). Non vérifié : justesse sur de vraies chansons comparée à Android ; téléphones (calcul plus lent) ; formats selon navigateur (Safari et FLAC/OGG). YouTube sur le site : toujours sans accords.
- **YouTube retiré du site (9 décembre 2026)** : demande « désactive tout ce qui ne marche pas sur le web ». Inventaire sur le site en ligne : micro OK (accord C et note C3 justes, son de synthèse injecté), démo, fichiers importés avec accords et paroles OK ; YouTube jouait la vidéo sans accords, tonalité, capo ni tempo. L'utilisateur a refusé la question de choix et demandé de continuer : l'assistant a retiré l'onglet de recherche YouTube sur le Web seulement (`HomeScreen._youtubeSearch = !kIsWeb`). Le site s'ouvre sur la bibliothèque, et la barre du bas sur téléphone est décalée d'un cran. Le code YouTube Web (lecteur intégré) reste en place mais n'est plus accessible. Windows/Android : inchangés. Vérifié sur un build web local (grand écran et téléphone) : pas d'onglet Discover, onglets Micro/Library/Player OK, démo avec accords. Analyse propre, 114 tests verts. Pour revenir en arrière : remettre `_youtubeSearch` à `true`. Contrôle natif (9 décembre 2026) : depuis `9c87785` (lecture confirmée sur Windows), le code partagé ne change que dans des branches `kIsWeb` (sur Windows/Android, `_youtubeSearch` vaut `true` : même interface qu'avant) ; aucun fichier android/, windows/ ni pubspec modifié. Compilations release OK : Windows (1 min 36 s) et APK (3 min 52 s). Apps non lancées.
- **Échecs YouTube plus fréquents (14 décembre 2026)** : demande « L'erreur devient trop fréquent qu'avant ». Code natif inchangé depuis `9c87785` (lecture confirmée le 4 décembre). Script reproduisant `LocalAudioProxy` (même client avec reprise, défaut puis android, 2 tours) : **1 vidéo sur 8 passe** (dQw4w9WgXcQ, téléchargement complet 206). Les deux vidéos qui passaient le 4 décembre (`03yv2XdyDLY`, `ZRiU7G4RUXU`) échouent. Erreurs : « No host specified in URI » (URL chiffrée, défi JavaScript), « unavailable », « unplayable », et avec le client `android` « returned 403 » (la bibliothèque teste le premier flux par HEAD, `stream_client.dart:108`, et abandonne tout le manifeste s'il répond 403). Les 10 clients fournis par youtube_explode_dart 3.1.0 testés un par un sur 3 vidéos : aucun ne donne de flux téléchargeable. 3.1.0 reste la dernière version (mai 2026). Conclusion : YouTube a durci ses protections anti-robots (défi JavaScript, jetons PO) ; rien à corriger dans l'app sans contournement (refusé). Les nombreux tests ont pu aggraver une limitation temporaire sur l'IP : refaire la mesure plus tard. Aucun code modifié.
- **Preuve du 4 décembre 2026** : la version d'avant tout le travail Web (commit `504acbf`, compilée à part) échoue elle aussi sur Windows avec « Failed to open http://127.0.0.1:…/audio_….m4a » (constaté par l'utilisateur). Le proxy et le lecteur Windows sont inchangés depuis ; googlevideo répond 403 à la requête exacte du proxy. Cause : changement côté YouTube (défi JavaScript), pas le code. Décision en attente de l'utilisateur : lecteur officiel intégré sur Windows/Android (à corriger pour Windows : page hébergée avec origine valide et messages vers la vue web) ou statu quo. Reste à supprimer : `build/version_avant_504acbf` (fichiers verrouillés tant que cette ancienne app est ouverte).
- **CORRECTION du 4 décembre 2026 — lecteur intégré limité au Web.** Sur Windows, le lecteur intégré échouait (« YouTube player failed to initialize within 30 seconds ») : la page du paquet ne renvoie pas ses messages sur Windows, et la vue web Windows ignore l'origine (baseUrl). L'utilisateur affirme que la lecture YouTube native marchait parfaitement avant : **Windows et Android ont retrouvé exactement l'ancien chemin** (extraction audio, proxy local, analyse d'accords), contrôleur reconstruit depuis `4df32cf` avec le lecteur intégré seulement sous `kIsWeb`. `webview_win_floating` retiré (fichiers générés Windows identiques à avant). Le diagnostic « YouTube bloque aussi le natif » (script Dart du 3 décembre) est contredit par l'usage réel de l'utilisateur : ne pas s'y fier. Règle : ne jamais modifier le comportement Windows/Android pour une demande Web.
- **Lecteur YouTube officiel intégré (Web uniquement)** : sur le site, les chansons YouTube se lisent dans le lecteur officiel (IFrame Player API). Les détails ci-dessous restent valables pour le Web ; les mentions « toutes plateformes », Windows et Android sont caduques.
  - Paquets : `youtube_player_iframe` 6.0.2 (6.0.4 exige Dart 3.13), `webview_flutter`, `webview_win_floating` 3.0.3 (Windows/Linux, vue web native posée par-dessus la fenêtre : rien ne s'affiche au-dessus).
  - `lib/services/youtube_embed_player.dart` : contrôleur créé paresseusement, position toutes les 100 ms, état, erreurs (dédoublonnées, remises à zéro à chaque chargement), `reset()` pour fermer. Contournement d'un bug du paquet sur Web : `seekTo` à deux arguments ignoré → `player.seekTo(s)` à un argument.
  - `MusicPlayerController` : mode `_embedActive` (position, pause, reprise, sauts, volume, muet → vidéo). Fichiers locaux et démo : chemin just_audio / media_kit inchangé. Pas d'analyse d'accords pour YouTube (message dédié). Ancienne extraction (LocalAudioProxy, StreamChordAnalyzer, YoutubeService) n'est plus appelée par le contrôleur ; fichiers conservés.
  - `lib/widgets/youtube_embed_view.dart` + `HomeScreen` : vidéo hors de l'IndexedStack (reste visible et joue sur tous les onglets), ≥ 200 × 200 px (règle YouTube) : bas de la barre latérale (bureau), colonne droite (paysage compact), au-dessus de la navigation (portrait, où le panneau d'accords vide est masqué). Reste affichée après la lecture (la retirer recharge le lecteur sur Web) ; croix pour fermer quand rien n'y joue. Bandeau Web « le son n'est pas lu » retiré.
  - Vérifié dans le navigateur intégré sur un aperçu Vercel : lecture, pause/reprise, ±10 s (aussi en pause), saut par la barre, paroles synchronisées qui suivent la vidéo, erreur « intégration interdite » puis vidéo suivante sans erreur résiduelle, passage à la démo (vidéo arrêtée), fermeture, affichage téléphone.
  - Compilations du 4 décembre 2026 : `flutter build windows --release` OK (2 min 9 s) et `flutter build apk --release` OK (58,7 Mo). L'app Windows démarre sans erreur avec les nouveaux plugins (journal : media_kit chargé, 401 titres locaux chargés), fermée aussitôt.
  - **Non vérifié** : lecture YouTube dans l'app Windows (l'utilisateur a refusé le pilotage de l'app par l'assistant) et Android sur appareil (aucun appareil branché). L'utilisateur ne veut pas de compilation ni de lancement sur son PC pendant qu'il travaille (l'app Windows s'ouvre en plein écran).
  - Beaucoup de vidéos officielles de maisons de disques interdisent l'intégration (erreur 150/152) : l'app le dit ; il faut choisir une autre version.
  - Paroles : les titres comme « Imagine - 1971 » ou avec emoji ne sont pas nettoyés avant la recherche (pas de résultat) ; piste d'amélioration de `TitleParser`.
- Défilement horizontal signalé par l'utilisateur sur la « version PC » quand on réduit la fenêtre : non reproduit sur le site (1100/1000/900 px). Question posée : site ou app Windows, et quel écran.
- À surveiller : le relais n'a pas de limite de débit (seulement la règle de même origine) ; Genius bloque les robots (403) ; le 3e niveau de paroles sur Web a échoué une fois (« Null check » dans `YoutubeLyricsService`), non investigué.

## Limites connues

- **Web** : recherche YouTube et paroles passent par le relais Vercel (`api/relay.js`) ; sans ce relais (ex. `python -m http.server`), elles échouent comme avant. Pas d'analyse d'accords audio sur Web. Fichiers importés valables uniquement pour la session (URL blob).
- **Windows** : l'application se lance en plein écran (canal `me_vazo/window`, méthodes `toggleFullscreen` / `exitFullscreen`).
- **Android** : barres système masquées (immersif), trafic HTTP en clair limité à `127.0.0.1` (proxy audio local). APK signé en debug : ajouter une vraie clé pour une publication.
- Les moteurs de recherche limitent le débit après de nombreuses requêtes rapprochées (observé pendant les tests).

## Pistes suivantes

1. Sur Web : passer la recherche YouTube par une API acceptant CORS (ex. instance Piped) ou un petit proxy maison.
2. Signer l'APK release et renseigner `applicationId` définitif.
3. Décider si le plein écran forcé au lancement sur Windows doit rester ou devenir un réglage.
4. Chords sur Web : porter l'analyse chroma en isolate web (Web Worker) si besoin.
