import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsacdop/service/now_playing_widget.dart';
import 'package:tsacdop/state/audio_state.dart';

import 'support/playback_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.stonegate.tsacdop/now_playing');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late TestAudioHandler handler;
  late List<Object?> updates;
  Map getLatest() => updates.last as Map;

  setUp(() async {
    SharedPreferences.setMockInitialValues(preferences());
    handler = TestAudioHandler();
    updates = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'update');
      updates.add(call.arguments);
      return null;
    });
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await handler.mediaItem.close();
    await handler.playbackState.close();
    await handler.customEvent.close();
    await handler.queue.close();
  });

  test(
    'updates for playback and skips, coalescing frequent position events',
    () async {
      final audio = AudioPlayerNotifier(
        dbHelper: TestEpisodeDatabase(),
        createHandler: (_, _) async => handler,
      );
      await audio.initialize();
      await pumpEventQueue();
      addTearDown(audio.dispose);
      expect(updates, [null]);
      final episode = first.toMediaItem().copyWith(
        artUri: Uri.file('/cover art.jpg'),
      );
      handler.mediaItem.add(episode);
      await handler.play();
      await pumpEventQueue();
      expect(getLatest()['title'], first.title);
      expect(getLatest()['podcast'], first.feedTitle);
      expect(getLatest()['artPath'], '/cover art.jpg');
      expect(getLatest()['playing'], isTrue);
      expect(getLatest()['duration'], 3600000);
      expect(getLatest()['position'], 0);
      expect(getLatest()['surface'], isNot(getLatest()['surfaceDark']));

      updates.clear();
      handler.progress(3000);
      handler.mediaItem.add(
        episode.copyWith(duration: const Duration(hours: 1)),
      );
      await pumpEventQueue();
      expect(updates, isEmpty);

      handler.customEvent.add({'position': const Duration(seconds: 6)});
      await pumpEventQueue();
      expect(updates.single, containsPair('position', 6000));
      handler.progress(36000);
      await pumpEventQueue();
      expect(getLatest()['position'], 36000);
      handler.progress(26000);
      await pumpEventQueue();
      expect(getLatest()['position'], 26000);

      await handler.pause();
      await pumpEventQueue();
      expect(getLatest()['playing'], isFalse);
      expect(getLatest()['artPath'], '/cover art.jpg');
      expect(getLatest()['position'], 26000);

      await handler.play();
      handler.mediaItem.add(paused.toMediaItem());
      await pumpEventQueue();
      expect(getLatest()['title'], paused.title);
      expect(getLatest()['podcast'], paused.feedTitle);
      expect(getLatest()['artPath'], isNull);
      expect(getLatest()['playing'], isTrue);
    },
  );

  test(
    'uses the player duration, speed and configured seek intervals',
    () async {
      final subscription = NowPlayingWidget.listen(
        handler,
        config: const AudioServiceConfig(
          rewindInterval: Duration(seconds: 10),
          fastForwardInterval: Duration(seconds: 45),
        ),
      );
      addTearDown(subscription.cancel);
      final item = first.toMediaItem();
      handler.mediaItem.add(item);
      await handler.play();
      await pumpEventQueue();
      expect(getLatest()['duration'], 3600000);
      expect(getLatest()['rewind'], 10);
      expect(getLatest()['forward'], 45);

      handler.mediaItem.add(
        item.copyWith(duration: const Duration(minutes: 52)),
      );
      handler.playbackState.add(
        PlaybackState(
          processingState: AudioProcessingState.buffering,
          playing: true,
          speed: 1.5,
          updatePosition: const Duration(seconds: 2),
        ),
      );
      await pumpEventQueue();
      expect(getLatest()['duration'], 3120000);
      expect(getLatest()['speed'], 1.5);
      expect(getLatest()['buffering'], isTrue);
      expect(getLatest()['position'], 2000);
      await handler.play();
      await pumpEventQueue();
      expect(getLatest()['buffering'], isFalse);
    },
  );

  test('clears on stop, completion, errors and missing metadata', () async {
    final subscription = NowPlayingWidget.listen(handler);
    addTearDown(subscription.cancel);
    for (final state in [
      AudioProcessingState.idle,
      AudioProcessingState.completed,
      AudioProcessingState.error,
    ]) {
      handler.mediaItem.add(first.toMediaItem());
      await handler.play();
      await pumpEventQueue();
      expect(updates.last, isNotNull);
      handler.playbackState.add(PlaybackState(processingState: state));
      await pumpEventQueue();
      expect(updates.last, isNull);
    }
    await handler.play();
    await pumpEventQueue();
    handler.mediaItem.add(null);
    await pumpEventQueue();
    expect(updates.last, isNull);
  });

  test('a slow cover cannot delay or overwrite a later episode', () async {
    final cover = Completer<Uri>();
    final subscription = NowPlayingWidget.listen(
      handler,
      loadArtwork: (_) => cover.future,
    );
    addTearDown(subscription.cancel);
    handler.mediaItem.add(
      first.toMediaItem().copyWith(
        artUri: Uri.parse('https://example.com/art.jpg'),
      ),
    );
    await handler.play();
    await pumpEventQueue();
    expect(updates.last, containsPair('title', first.title));
    expect(updates.last, containsPair('artPath', null));

    handler.mediaItem.add(paused.toMediaItem());
    await pumpEventQueue();
    expect(updates.last, containsPair('title', paused.title));

    updates.clear();
    cover.complete(Uri.file('/stale.jpg'));
    await pumpEventQueue();
    expect(updates, isEmpty);
  });
}
