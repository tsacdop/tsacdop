import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsacdop/episodes/episode_download.dart';
import 'package:tsacdop/generated/l10n.dart';
import 'package:tsacdop/home/home.dart';
import 'package:tsacdop/local_storage/key_value_storage.dart';
import 'package:tsacdop/local_storage/sqflite_localpodcast.dart';
import 'package:tsacdop/state/audio_state.dart';
import 'package:tsacdop/state/download_state.dart';
import 'package:tsacdop/state/setting_state.dart';
import 'package:tsacdop/type/episode_task.dart';
import 'package:tsacdop/type/episodebrief.dart';
import 'package:tsacdop/type/playlist.dart';
import 'package:tsacdop/type/podcastlocal.dart';
import 'package:tsacdop/widgets/custom_widget.dart';
import 'package:tsacdop/widgets/image_cache_helper.dart';
import 'package:tsacdop/widgets/muiliselect_bar.dart';

const _episodeA = EpisodeBrief(
  'Episode A',
  'https://example.com/a.mp3',
  1000000,
  1700000000000,
  'Podcast A',
  null,
  600,
  0,
  '',
  0,
);

const _episodeB = EpisodeBrief(
  'Episode B',
  'https://example.com/b.mp3',
  2000000,
  1700000001000,
  'Podcast B',
  null,
  900,
  0,
  '',
  0,
);

const _podcastA = PodcastLocal(
  'Podcast A',
  '',
  'https://example.com/rss',
  null,
  'Author',
  'pod-a',
  '',
  '',
  '',
  [],
);

class _FakeAudio extends ChangeNotifier implements AudioPlayerNotifier {
  int _position = 0;
  EpisodeBrief? _episode = _episodeA;
  bool _running = true;
  bool _epState = false;
  int _volGain = 2000;
  final Playlist _queue = Playlist('Queue', episodes: [_episodeA]);
  int updateMediaItemCalls = 0;

  @override
  int get backgroundAudioPosition => _position;

  @override
  EpisodeBrief? get episode => _episode;

  @override
  bool get playerRunning => _running;

  @override
  bool get episodeState => _epState;

  @override
  int get volumeGain => _volGain;

  @override
  set setVolumeGain(int value) {
    _volGain = value;
    notifyListeners();
  }

  @override
  List<Playlist> get playlists => [_queue];

  @override
  Playlist get queue => _queue;

  @override
  PlayerHeight? get playerHeight => PlayerHeight.short;

  @override
  Future<void> updateMediaItem(EpisodeBrief episode) async {
    updateMediaItemCalls++;
  }

  void tickPosition(int ms) {
    _position = ms;
    notifyListeners();
  }

  void toggleEpisodeState() {
    _epState = !_epState;
    notifyListeners();
  }

  void setCurrent(EpisodeBrief? ep, bool running) {
    _episode = ep;
    _running = running;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingDownloadsDB extends DBHelper {
  int downloadedQueryCount = 0;

  @override
  Future<List<EpisodeBrief>> getDownloadedEpisode(
    int? mode, {
    bool hideListened = false,
  }) async {
    downloadedQueryCount++;
    return [];
  }
}

class _FakeDownloadState extends ChangeNotifier implements DownloadState {
  final List<EpisodeTask> _tasks = [];

  @override
  List<EpisodeTask> get episodeTasks => _tasks;

  @override
  EpisodeTask episodeToTask(EpisodeBrief? episode) {
    for (final task in _tasks) {
      if (task.episode?.enclosureUrl == episode?.enclosureUrl) {
        return task;
      }
    }
    return EpisodeTask(episode, '');
  }

  void setTask(EpisodeTask task) {
    _tasks.removeWhere(
      (t) => t.episode?.enclosureUrl == task.episode?.enclosureUrl,
    );
    _tasks.add(task);
    notifyListeners();
  }

  void updateProgress(String url, int progress, DownloadTaskStatus status) {
    for (final t in _tasks) {
      if (t.episode?.enclosureUrl == url) {
        t.progress = progress;
        t.status = status;
      }
    }
    notifyListeners();
  }

  void removeTaskUrl(String url) {
    _tasks.removeWhere((t) => t.episode?.enclosureUrl == url);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _wrapApp(Widget child, {List<ChangeNotifierProvider>? providers}) {
  final app = MaterialApp(
    locale: const Locale('en'),
    supportedLocales: S.delegate.supportedLocales,
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  );
  if (providers == null || providers.isEmpty) return app;
  return MultiProvider(providers: providers, child: app);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const downloaderChannel = MethodChannel('vn.hunghd/downloader');

  setUpAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(downloaderChannel, (_) async => null);
    await FlutterDownloader.initialize();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({autoDeleteKey: -1});
  });

  testWidgets(
    'DownloadsTab skips DB re-queries during download progress ticks and reloads on completion/deletion',
    (tester) async {
      final db = _CountingDownloadsDB();
      final downloads = _FakeDownloadState();
      addTearDown(downloads.dispose);

      downloads.setTask(
        EpisodeTask(
          _episodeA,
          'task-a',
          progress: 10,
          status: DownloadTaskStatus.running,
        ),
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<DownloadState>.value(
          value: downloads,
          child: _wrapApp(DownloadsTab(dbHelper: db)),
        ),
      );
      await tester.pumpAndSettle();
      expect(db.downloadedQueryCount, 1);

      // Simulate 25 progress ticks from 15% to 99%.
      for (var p = 15; p <= 99; p += 4) {
        downloads.updateProgress(
          _episodeA.enclosureUrl,
          p,
          DownloadTaskStatus.running,
        );
        await tester.pump();
      }
      expect(db.downloadedQueryCount, 1);

      // Completing the task must refresh the downloaded episodes query once.
      downloads.updateProgress(
        _episodeA.enclosureUrl,
        100,
        DownloadTaskStatus.complete,
      );
      await tester.pumpAndSettle();
      expect(db.downloadedQueryCount, 2);

      // Deleting the completed task must also refresh once.
      downloads.removeTaskUrl(_episodeA.enclosureUrl);
      await tester.pumpAndSettle();
      expect(db.downloadedQueryCount, 3);
    },
  );

  testWidgets(
    'DownloadButton ignores unrelated task progress and invokes updateMediaItem once on completion',
    (tester) async {
      final downloads = _FakeDownloadState();
      final audio = _FakeAudio();
      addTearDown(downloads.dispose);
      addTearDown(audio.dispose);

      downloads.setTask(
        EpisodeTask(
          _episodeB,
          'task-b',
          progress: 5,
          status: DownloadTaskStatus.running,
        ),
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<DownloadState>.value(value: downloads),
            ChangeNotifierProvider<AudioPlayerNotifier>.value(value: audio),
          ],
          child: _wrapApp(const DownloadButton(episode: _episodeA)),
        ),
      );
      await tester.pumpAndSettle();
      expect(audio.updateMediaItemCalls, 0);

      // Progress on episode B should not affect episode A's DownloadButton.
      for (var p = 10; p <= 90; p += 20) {
        downloads.updateProgress(
          _episodeB.enclosureUrl,
          p,
          DownloadTaskStatus.running,
        );
        await tester.pump();
      }
      expect(audio.updateMediaItemCalls, 0);

      // Complete episode A: updateMediaItem runs once via post-frame callback.
      downloads.setTask(
        EpisodeTask(
          _episodeA,
          'task-a',
          progress: 100,
          status: DownloadTaskStatus.complete,
        ),
      );
      await tester.pumpAndSettle();
      expect(audio.updateMediaItemCalls, 1);

      // Subsequent notifications while already complete do not re-trigger it.
      downloads.updateProgress(
        _episodeB.enclosureUrl,
        95,
        DownloadTaskStatus.running,
      );
      await tester.pumpAndSettle();
      expect(audio.updateMediaItemCalls, 1);
    },
  );

  testWidgets(
    'MultiSelectMenuBar does not rebuild on AudioPlayerNotifier position ticks',
    (tester) async {
      final audio = _FakeAudio();
      final downloads = _FakeDownloadState();
      addTearDown(audio.dispose);
      addTearDown(downloads.dispose);

      var builds = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AudioPlayerNotifier>.value(value: audio),
            ChangeNotifierProvider<DownloadState>.value(value: downloads),
          ],
          child: _wrapApp(
            Builder(
              builder: (context) {
                builds++;
                return MultiSelectMenuBar(
                  selectedList: const [_episodeA],
                  onClose: (_) {},
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final initialBuilds = builds;

      // Capture MultiSelectMenuBar element dirty state across 20 audio ticks.
      final element = tester.element(find.byType(MultiSelectMenuBar));
      for (var i = 1; i <= 20; i++) {
        audio.tickPosition(i * 200);
        expect(element.dirty, isFalse);
        await tester.pump();
      }
      expect(builds, initialBuilds);
    },
  );

  testWidgets(
    'WaveLoader and HideListened isolate repaints and do not dirty widget tree per frame',
    (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          const Column(
            children: [
              SizedBox(width: 20, height: 20, child: WaveLoader(animate: true)),
              SizedBox(
                width: 20,
                height: 20,
                child: WaveLoader(animate: false),
              ),
              SizedBox(
                width: 30,
                height: 15,
                child: HideListened(hideListened: true),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      final waveElements = tester.elementList(find.byType(WaveLoader)).toList();
      final hideElement = tester.element(find.byType(HideListened));

      expect(
        find.descendant(
          of: find.byType(WaveLoader).first,
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(HideListened),
          matching: find.byType(RepaintBoundary),
        ),
        findsOneWidget,
      );

      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        for (final el in waveElements) {
          expect(el.dirty, isFalse);
        }
        expect(hideElement.dirty, isFalse);
      }
    },
  );

  testWidgets(
    'image_cache_helper wraps avatars in bounded ResizeImage respecting DPR',
    (tester) async {
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetDevicePixelRatio);

      late int dim40;
      late int dimHuge;
      late ImageProvider<Object> epProvider;
      late ImageProvider<Object> podProvider;

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) {
              dim40 = cacheDimension(context, 40);
              dimHuge = cacheDimension(context, 5000);
              epProvider = resizedEpisodeAvatar(_episodeA, 40, context);
              podProvider = resizedPodcastAvatar(_podcastA, 50, context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pump();

      expect(dim40, 80);
      expect(dimHuge, 1024);
      expect(epProvider, isA<ResizeImage>());
      expect((epProvider as ResizeImage).width, 80);
      expect(podProvider, isA<ResizeImage>());
      expect((podProvider as ResizeImage).width, 100);
    },
  );

  testWidgets(
    'SettingState & AudioPlayerNotifier selector value equality avoids rebuilds on unrelated ticks',
    (tester) async {
      final audio = _FakeAudio();
      final settings = SettingState();
      addTearDown(audio.dispose);
      addTearDown(settings.dispose);

      var selectorBuilds = 0;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AudioPlayerNotifier>.value(value: audio),
            ChangeNotifierProvider<SettingState>.value(value: settings),
          ],
          child: _wrapApp(
            Selector<
              AudioPlayerNotifier,
              ({bool isPlaying, bool inQueue, bool episodeState})
            >(
              selector: (_, a) {
                const url = 'https://example.com/a.mp3';
                return (
                  isPlaying: a.episode?.enclosureUrl == url && a.playerRunning,
                  inQueue: a.playlists.isNotEmpty &&
                      a.queue.episodes.any((e) => e?.enclosureUrl == url),
                  episodeState: a.episodeState,
                );
              },
              builder: (_, data, _) {
                selectorBuilds++;
                return Text('${data.isPlaying}-${data.inQueue}');
              },
            ),
          ),
        ),
      );
      await tester.pump();
      expect(selectorBuilds, 1);

      // 30 position ticks -> 0 rebuilds.
      for (var i = 1; i <= 30; i++) {
        audio.tickPosition(i * 200);
        await tester.pump();
      }
      expect(selectorBuilds, 1);

      // Toggling episodeState -> 1 rebuild.
      audio.toggleEpisodeState();
      await tester.pump();
      expect(selectorBuilds, 2);

      // Switching active episode away -> 1 rebuild.
      audio.setCurrent(_episodeB, true);
      await tester.pump();
      expect(selectorBuilds, 3);
    },
  );
}
