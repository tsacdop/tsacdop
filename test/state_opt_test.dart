import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsacdop/local_storage/key_value_storage.dart';
import 'package:tsacdop/state/audio_state.dart';
import 'package:tsacdop/state/setting_state.dart';
import 'package:tsacdop/type/episodebrief.dart';
import 'package:tsacdop/widgets/audiopanel.dart';

import 'support/playback_fakes.dart';

class _BulkTestDatabase extends TestEpisodeDatabase {
  final List<EpisodeBrief> newItems = [];
  int removeEpisodeNewMarkCalls = 0;
  int removeAllNewMarkCalls = 0;
  int mediaIdLookups = 0;

  @override
  Future<List<EpisodeBrief>> getRecentNewRssItem() async => List.of(newItems);

  @override
  Future<void> removeEpisodeNewMark(String? url) async {
    removeEpisodeNewMarkCalls++;
  }

  @override
  Future<void> removeAllNewMark() async {
    removeAllNewMarkCalls++;
  }

  @override
  Future<EpisodeBrief?> getRssItemWithMediaId(String id) async {
    mediaIdLookups++;
    return super.getRssItemWithMediaId(id);
  }
}

EpisodeBrief _episode(int i) => EpisodeBrief(
  'Episode $i',
  'https://example.com/ep_$i.mp3',
  0,
  i,
  'Podcast',
  null,
  3600,
  0,
  '',
  1,
  mediaId: 'https://example.com/ep_$i.mp3',
  skipSecondsStart: 0,
  skipSecondsEnd: 0,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingState optimizations', () {
    test(
      'lightTheme and darkTheme are memoized across unrelated setting changes and invalidate on accent/realDark changes',
      () async {
        SharedPreferences.setMockInitialValues({
          accentsKey: '009688',
          themesKey: 0,
          realDarkKey: 0,
          introKey: 3,
          updateIntervalKey: 24,
          autoUpdateKey: 0,
        });
        final setting = SettingState();
        addTearDown(setting.dispose);
        await setting.initData();

        final light1 = setting.lightTheme;
        final dark1 = setting.darkTheme;
        expect(identical(setting.lightTheme, light1), isTrue);
        expect(identical(setting.darkTheme, dark1), isTrue);

        // Unrelated setting mutation must preserve theme object identity.
        setting.setAutoPlay = false;
        setting.setDefaultSleepTimer = 45;
        expect(identical(setting.lightTheme, light1), isTrue);
        expect(identical(setting.darkTheme, dark1), isTrue);

        // Real dark invalidates only darkTheme.
        setting.setRealDark = true;
        expect(identical(setting.lightTheme, light1), isTrue);
        expect(identical(setting.darkTheme, dark1), isFalse);
        final dark2 = setting.darkTheme;
        expect(dark2.primaryColor, Colors.black);
        expect(identical(setting.darkTheme, dark2), isTrue);

        // Accent color invalidates both themes.
        setting.setAccentColor = const Color(0xFFFF5722);
        expect(identical(setting.lightTheme, light1), isFalse);
        expect(identical(setting.darkTheme, dark2), isFalse);
      },
    );

    test(
      'addListener runs secondary initialization only once across many subscribers',
      () async {
        SharedPreferences.setMockInitialValues({
          accentsKey: '009688',
          themesKey: 0,
          realDarkKey: 0,
          introKey: 3,
          updateIntervalKey: 24,
          autoUpdateKey: 0,
          defaultSleepTimerKey: 42,
          fastForwardSecondsKey: 45,
          rewindSecondsKey: 15,
          showNotesFontKey: 2,
          openAllPodcastDefaultKey: 1,
          localeKey: ['en', ''],
        });
        final setting = SettingState();
        addTearDown(setting.dispose);
        await setting.initData();

        var notifications = 0;
        for (var i = 0; i < 20; i++) {
          setting.addListener(() => notifications++);
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(setting.defaultSleepTimer, 42);
        expect(setting.fastForwardSeconds, 45);
        expect(setting.rewindSeconds, 15);
        expect(setting.showNotesFontIndex, 2);
        expect(setting.openAllPodcastDefalt, isTrue);
        // Should not have re-triggered Workmanager or extra notifications.
        expect(notifications, 0);
      },
    );
  });

  group('AudioPlayerNotifier optimizations', () {
    late _BulkTestDatabase database;
    late TestAudioHandler handler;
    late AudioPlayerNotifier audio;

    setUp(() {
      SharedPreferences.setMockInitialValues(preferences());
      database = _BulkTestDatabase();
      handler = TestAudioHandler();
      audio = AudioPlayerNotifier(
        dbHelper: database,
        createHandler: (_, _) async => handler,
      );
    });

    tearDown(() async {
      audio.dispose();
      await Future<void>.delayed(Duration.zero);
      await handler.mediaItem.close();
      await handler.playbackState.close();
      await handler.customEvent.close();
      await handler.queue.close();
    });

    test(
      'coalesces sub-second position ticks on ChangeNotifier while keeping ms state and progressListenable live',
      () async {
        await audio.playFromLastPosition();
        await Future<void>.delayed(Duration.zero);

        var notifierTicks = 0;
        var progressTicks = 0;
        audio.addListener(() => notifierTicks++);
        audio.progressListenable.addListener(() => progressTicks++);

        // Emit 5 sub-second ticks inside second 200 on a 3600s episode.
        for (final ms in [200100, 200300, 200500, 200700, 200900]) {
          handler.progress(ms);
          await Future<void>.delayed(Duration.zero);
        }

        // Exact ms state & progressListenable updated on every tick.
        expect(audio.lastPosition, 200900);
        expect(audio.backgroundAudioPosition, 200900);
        expect(audio.progressListenable.value.position, 200900);
        expect(progressTicks, 5);
        // ChangeNotifier coalesced 10 stream events (5 customEvent + 5 playbackState) to 1!
        expect(notifierTicks, 1);

        // Crossing into second 201 triggers exactly 1 more notification.
        handler.progress(201100);
        await Future<void>.delayed(Duration.zero);
        expect(notifierTicks, 2);
        expect(audio.lastPosition, 201100);

        // Pause state transition ALWAYS notifies immediately even in same second.
        await audio.pauseAduio();
        await Future<void>.delayed(Duration.zero);
        expect(notifierTicks, 3);
        expect(audio.playing, isFalse);
      },
    );

    test(
      'reuses current episode when mediaItem duration updates for same mediaId',
      () async {
        await audio.playFromLastPosition();
        await Future<void>.delayed(Duration.zero);
        final lookupsAfterStart = database.mediaIdLookups;

        // Re-emit mediaItem with updated duration for the same episode.
        handler.mediaItem.add(
          handler.mediaItem.value!.copyWith(
            duration: const Duration(minutes: 45),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(database.mediaIdLookups, lookupsAfterStart);
        expect(audio.backgroundAudioDuration, 45 * 60 * 1000);
      },
    );

    test(
      'addNewEpisode batches queue updates into a single notifyListeners and skips redundant per-episode mark writes',
      () async {
        await audio.initPlaylist();
        for (var i = 0; i < 50; i++) {
          final ep = _episode(i);
          database.episodes[ep.enclosureUrl] = ep;
          database.newItems.add(ep);
        }
        // Include an existing episode to verify O(1) deduplication.
        database.newItems.add(first);

        var notifications = 0;
        audio.addListener(() => notifications++);
        await audio.initialize();
        notifications = 0;

        await audio.addNewEpisode([]);

        expect(audio.queue.length, 52); // 2 initial + 50 new (duplicate skipped)
        expect(notifications, 1);
        expect(database.removeEpisodeNewMarkCalls, 0);
        expect(database.removeAllNewMarkCalls, 1);
      },
    );

    test(
      'clearPlaylist while playing retains active episode and notifies once',
      () async {
        await audio.playFromLastPosition();
        final extras = List.generate(30, _episode);
        for (final ep in extras) {
          database.episodes[ep.enclosureUrl] = ep;
        }
        audio.addEpisodesToPlaylist(audio.queue, episodes: extras);
        expect(audio.queue.length, 32);

        var notifications = 0;
        audio.addListener(() => notifications++);
        audio.clearPlaylist(audio.queue);

        expect(audio.queue.episodes, [paused]);
        expect(audio.queue.episodeList, [paused.enclosureUrl]);
        expect(notifications, 1);
      },
    );

    test('sleepTimer cancels countdown and stop timers cleanly', () async {
      await audio.initPlaylist();
      audio.setSleepTimerMode = SleepTimerMode.timer;
      audio.sleepTimer(1);
      expect(audio.startSleepTimer, isTrue);
      expect(audio.timeLeft, 60);

      audio.cancelTimer();
      expect(audio.startSleepTimer, isFalse);
      expect(audio.timeLeft, 0);
      expect(audio.switchValue, 0);

      var notificationsAfterCancel = 0;
      audio.addListener(() => notificationsAfterCancel++);
      await audio.initialize();
      notificationsAfterCancel = 0;

      // Wait >1s to verify no leaked Timer.periodic fires.
      await Future<void>.delayed(const Duration(milliseconds: 1150));
      expect(notificationsAfterCancel, 0);
    });
  });

  group('AudioPanel rebuild isolation', () {
    testWidgets(
      'scrollToTop and backToMini do not rebuild miniPanel or expandedPanel on animation frames',
      (tester) async {
        final key = GlobalKey<AudioPanelState>();
        var miniBuilds = 0;
        var expandedBuilds = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AudioPanel(
                key: key,
                minHeight: 70,
                maxHeight: 300,
                expandHeight: 500,
                miniPanel: Builder(
                  builder: (_) {
                    miniBuilds++;
                    return const SizedBox(height: 70);
                  },
                ),
                expandedPanel: Builder(
                  builder: (_) {
                    expandedBuilds++;
                    return const SizedBox(height: 300);
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final initialMini = miniBuilds;

        key.currentState!.scrollToTop();
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 25));
        }
        await tester.pumpAndSettle();

        // miniPanel wasn't rebuilt during expansion; expandedPanel mounted once.
        expect(miniBuilds, initialMini);
        expect(expandedBuilds, lessThanOrEqualTo(2));

        final expandedBeforeCollapse = expandedBuilds;
        key.currentState!.backToMini();
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 25));
        }
        await tester.pumpAndSettle();

        expect(expandedBuilds, expandedBeforeCollapse);
      },
    );
  });
}
