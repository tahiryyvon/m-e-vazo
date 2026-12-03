import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_lyrics_player/controllers/music_player_controller.dart';
import 'package:guitar_lyrics_player/models/lyric_line.dart';
import 'package:guitar_lyrics_player/models/chord_event.dart';
import 'package:guitar_lyrics_player/widgets/synced_lyrics_chords_view.dart';

class PlainController extends ChangeNotifier implements MusicPlayerController {
  @override
  List<LyricLine> lyrics = List.generate(40, (i) => LyricLine(
    timestamp: Duration.zero, text: 'Invented line $i', isSynced: false,
    sourceUrl: Uri.parse('https://genius.com/test-lyrics'),
  ));
  @override
  Duration? currentDuration;
  @override
  PlaybackState state = PlaybackState.paused;
  @override
  int get currentLyricIndex => -1;
  @override
  ChordEvent? get currentChord => null;
  @override
  ChordEvent? get nextChord => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('plain lyrics scroll manually and cannot seek the song', (tester) async {
    final controller = PlainController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SyncedLyricsChordsView(
      controller: controller, currentPosition: Duration.zero, showChordsHeader: false,
    ))));
    expect(find.textContaining('durée audio en attente'), findsOneWidget);
    expect(find.text('Source : genius.com'), findsOneWidget);
    final line = find.ancestor(of: find.text('Invented line 0'), matching: find.byType(InkWell));
    expect(tester.widget<InkWell>(line).onTap, isNull);
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -350));
    await tester.pumpAndSettle();
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    final offset = scroll.position.pixels;
    expect(offset, greaterThan(0));
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, offset);
    expect(tester.takeException(), isNull);
  });

  testWidgets('estimated scroll follows audio, pause, seeking and late duration', (tester) async {
    final controller = PlainController()..state = PlaybackState.playing;
    addTearDown(controller.dispose);
    Future<void> show(int seconds) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: SyncedLyricsChordsView(
        controller: controller, currentPosition: Duration(seconds: seconds), showChordsHeader: false,
      ))));
      await tester.pump();
    }
    await show(50);
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
    expect(scroll.position.pixels, 0);
    controller.currentDuration = const Duration(seconds: 100);
    controller.notifyListeners();
    await tester.pumpAndSettle();
    expect(scroll.position.pixels, closeTo(scroll.position.maxScrollExtent * 0.5, 1));
    expect(find.textContaining('Défilement automatique estimé'), findsOneWidget);
    await show(51);
    await tester.pump(const Duration(milliseconds: 450));
    expect(scroll.position.pixels, greaterThan(scroll.position.maxScrollExtent * 0.5));
    controller.state = PlaybackState.paused;
    controller.notifyListeners();
    await tester.pumpAndSettle();
    final paused = scroll.position.pixels;
    await tester.pump(const Duration(seconds: 3));
    expect(scroll.position.pixels, paused);
    await show(100);
    expect(scroll.position.pixels, scroll.position.maxScrollExtent);
    await show(0);
    expect(scroll.position.pixels, 0);
    expect(tester.takeException(), isNull);
  });
}
