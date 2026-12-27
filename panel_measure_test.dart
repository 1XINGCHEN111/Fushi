import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fushi/src/media/audiobook/audiobook_bridge.dart'
    show TtuTocEntry;
import 'package:fushi/src/media/audiobook/audiobook_controller.dart';
import 'package:fushi/src/reader/reader_panel_chrome_kit.dart';
import 'package:fushi/src/reader/reader_audiobook_panel.dart' as live;
import 'package:fushi/src/utils/cover_image.dart';
import 'package:fushi_audio/fushi_audio.dart';
import 'package:fushi/i18n/strings.g.dart';
import 'reader_audiobook_panel_before.dart' as base;

const bool compare = bool.fromEnvironment('COMPARE_PANELS');
const int count = 40;
const String outDir = '../.codex-test/audiobook6400';
const String cover = 'assets/browser_extension/icon-128.png';
final List<TtuTocEntry> toc = <TtuTocEntry>[
  for (int i = 0; i < 80; i++) TtuTocEntry(index: i, label: 'Chapter $i'),
];
final List<AudioCue> cues = <AudioCue>[
  for (int i = 0; i < 80; i++)
    AudioCue()
      ..bookKey = 'sample'
      ..chapterHref = 'part-$i.xhtml'
      ..sentenceIndex = i
      ..textFragmentId = SubtitleRematchCodec.encodeHit(
        sectionIndex: i,
        normCharStart: 0,
        normCharEnd: 20,
      )
      ..text = 'Playing chapter $i'
      ..startMs = i * 180000
      ..endMs = (i + 1) * 180000
      ..audioFileIndex = 0,
];

class _Control extends AudiobookPlayerController {
  int ms = 30000;
  bool playing = true;
  int timelineReads = 0;
  @override
  BestKnownPositionMs get globalPosition => BestKnownPositionMs(ms);
  @override
  AudioCue get currentCue => cues.first;
  @override
  bool get isPlaying => playing;
  @override
  double get selectedSpeed => 1.25;
  @override
  int globalMsOfCue(AudioCue cue) {
    timelineReads++;
    return super.globalMsOfCue(cue);
  }

  @override
  final List<File> audioFiles = <File>[
    File('sample-one.m4b'),
    File('sample-two.m4b'),
  ];
}

Widget _panel(_Control? c, bool old) => old
    ? base.ReaderAudiobookPanel(
        controller: c,
        toc: toc,
        currentSection: 0,
        onJumpSection: (_, __) async {},
        title: 'Sample',
        chapterLabel: 'Chapter 0',
        coverPath: cover,
        onPickAlignment: () {},
        onTranscribe: () {},
        onAudioImport: () {},
      )
    : live.ReaderAudiobookPanel(
        controller: c,
        toc: toc,
        currentSection: 0,
        onJumpSection: (_, __) async {},
        title: 'Sample',
        chapterLabel: 'Chapter 0',
        coverPath: cover,
        onPickAlignment: () {},
        onTranscribe: () {},
        onAudioImport: () {},
      );
Widget _host(Widget panel) => MaterialApp(
  builder: (BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: true),
    child: child!,
  ),
  home: Scaffold(body: panel),
);
Future<Map<String, Object>> _run(
  WidgetTester tester,
  String scenario,
  bool old,
  int round,
) async {
  final _Control? c = scenario == 'empty'
      ? null
      : (_Control()
          ..setAllBookCues(cues)
          ..playing = scenario == 'playing');
  await tester.pumpWidget(_host(_panel(c, old)));
  await tester.pump(const Duration(milliseconds: 500));
  Future<void> tick() async {
    if (c != null && c.playing) c.ms += 1000;
    await tester.pump(const Duration(seconds: 1));
  }

  for (int i = 0; i < 10; i++) {
    await tick();
  }
  if (c != null) {
    expect(
      find.byKey(const ValueKey<String>('fushi_audiobook_cover')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('fushi_audiobook_overview_card')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey<String>('fushi_audiobook_source_card')),
      findsOneWidget,
    );
  }
  expect(find.byType(ReaderPanelListItem), findsWidgets);
  final List<int> samples = [];
  final Stopwatch sw = Stopwatch();
  for (int i = 0; i < count; i++) {
    sw.reset();
    sw.start();
    await tick();
    sw.stop();
    samples.add(sw.elapsedMicroseconds);
  }
  final Map<String, int> builds = {};
  void bump(String name) =>
      builds.update(name, (int x) => x + 1, ifAbsent: () => 1);
  c?.timelineReads = 0;
  final prev = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (Element el, bool built) {
    final Widget w = el.widget;
    bump('all');
    if (w is base.ReaderAudiobookPanel || w is live.ReaderAudiobookPanel)
      bump('panel');
    if (w is ReaderPanelListItem) bump('row');
    if (w.key case ValueKey<String>(
      :final value,
    ) when value.startsWith('fushi_audiobook'))
      bump(value);
  };
  try {
    for (int i = 0; i < 10; i++) {
      await tick();
    }
  } finally {
    debugOnRebuildDirtyWidget = prev;
  }
  final int timelineReads = c?.timelineReads ?? 0;
  final String display = c == null
      ? '-'
      : tester
            .widget<ReaderStatNumber>(
              find.byKey(const ValueKey<String>('fushi_audiobook_time')),
            )
            .value;
  final List<int> sorted = [...samples]..sort();
  final Map<String, Object> result = <String, Object>{
    'ver': old ? 'base' : 'live',
    'round': round,
    'scenario': scenario,
    'p50_us': sorted[(count - 1) ~/ 2],
    'p90_us': sorted[(count * 0.9).ceil() - 1],
    'timelineReads': timelineReads,
    'display': display,
    'builds': builds,
    'samples': samples,
  };
  print(
    '$scenario ${old ? "BASE" : "LIVE"} #$round p50=${result["p50_us"]}us p90=${result["p90_us"]}us count=$builds reads=$timelineReads display=$display',
  );
  await tester.pumpWidget(const SizedBox.shrink());
  c?.dispose();
  await tester.pump();
  return result;
}

void main() {
  testWidgets(
    'ReaderAudiobookPanel 80 chapters real build counts and wall time',
    (WidgetTester tester) async {
      LocaleSettings.setLocale(AppLocale.en);
      tester.view.physicalSize = const Size(600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_host(const SizedBox()));
      final BuildContext context = tester.element(find.byType(Scaffold));
      await tester.runAsync(() async {
        await precacheImage(resizedFileImage(File(cover)), context);
      });
      await tester.pump();
      final List<Map<String, Object>> results = [];
      for (int r = 0; r < (compare ? 5 : 1); r++) {
        for (final String scenario in <String>['playing', 'paused', 'empty']) {
          for (final bool old
              in (compare
                  ? (r.isEven ? [true, false] : [false, true])
                  : [true])) {
            results.add(await _run(tester, scenario, old, r));
          }
        }
      }
      File(
        '$outDir/${compare ? "paired" : "baseline"}.json',
      ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(results));
    },
  );
}
