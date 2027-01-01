import 'dart:async';
import 'dart:developer';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:rxdart/rxdart.dart';

import '../type/media_cache.dart';

typedef _Episode = ({
  String title,
  String? podcast,
  Uri? art,
  String? primaryColor,
  int duration,
});

abstract final class NowPlayingWidget {
  static const _channel = MethodChannel('com.stonegate.tsacdop/now_playing');

  static StreamSubscription<void> listen(
    AudioHandler handler, {
    AudioServiceConfig config = const AudioServiceConfig(),
    Future<Uri> Function(Uri) loadArtwork = _cachedArtwork,
  }) {
    final episodes = handler.mediaItem.map(_episode).distinct().switchMap((
      item,
    ) {
      final art = item?.art;
      final text = (
        episode: item,
        path: art?.scheme == 'file' ? art!.toFilePath() : null,
      );
      if (art == null || (art.scheme != 'https' && art.scheme != 'http')) {
        return Stream.value(text);
      }
      // Show text immediately and discard late cover downloads after a skip.
      return Stream.fromFuture(loadArtwork(art))
          .map<({_Episode? episode, String? path})>(
            (uri) => (episode: item, path: uri.toFilePath()),
          )
          .onErrorReturn(text)
          .startWith(text);
    });

    // Use the player's real position (including skipped silence and speed
    // changes). The launcher runs the animation and countdown independently.
    final playback =
        Rx.merge([
              handler.playbackState.map(
                (s) => (state: s, position: s.updatePosition),
              ),
              handler.customEvent
                  .whereType<Map>()
                  .map((e) => e['position'])
                  .whereType<Duration>()
                  .map(
                    (p) => (state: handler.playbackState.value, position: p),
                  ),
            ])
            .map((event) {
              final state = event.state;
              if (state.processingState == AudioProcessingState.idle ||
                  state.processingState == AudioProcessingState.completed ||
                  state.processingState == AudioProcessingState.error) {
                return null;
              }
              return (
                playing: state.playing,
                buffering: state.processingState != AudioProcessingState.ready,
                position: event.position.inMilliseconds,
                speed: state.speed,
              );
            })
            .distinct((previous, next) {
              if (previous == null || next == null) return previous == next;
              if (previous.playing != next.playing ||
                  previous.buffering != next.buffering ||
                  previous.speed != next.speed) {
                return false;
              }
              final change = next.position - previous.position;
              return change == 0 ||
                  (next.playing && change > 0 && change < 5000);
            });

    return Rx.combineLatest2(episodes, playback, (media, state) {
      final item = media.episode;
      if (state == null || item == null) return null;
      return (item: item, path: media.path, state: state);
    }).distinct().listen((snapshot) async {
      try {
        await _channel.invokeMethod<void>(
          'update',
          snapshot == null
              ? null
              : {
                  'title': snapshot.item.title,
                  'podcast': snapshot.item.podcast,
                  'artPath': snapshot.path,
                  'playing': snapshot.state.playing,
                  'buffering': snapshot.state.buffering,
                  'position': snapshot.state.position,
                  'duration': snapshot.item.duration,
                  'speed': snapshot.state.speed,
                  'rewind': config.rewindInterval.inSeconds,
                  'forward': config.fastForwardInterval.inSeconds,
                  ..._colors(snapshot.item.primaryColor),
                },
        );
      } on MissingPluginException {
        // The engine may be running without an Android activity.
      } on PlatformException catch (error) {
        log('Could not update Now Playing widget', error: error);
      }
    });
  }

  static _Episode? _episode(MediaItem? item) {
    if (item == null) return null;
    final duration = item.duration?.inMilliseconds ?? 0;
    return (
      title: item.title,
      podcast: item.artist ?? item.album,
      art: item.artUri,
      primaryColor: item.extras?['primaryColor'] as String?,
      duration: duration > 0
          ? duration
          : (item.extras?['durationSeconds'] as int? ?? 0) * 1000,
    );
  }

  // Share the mini player's cover-derived colors in both launcher themes.
  static Map<String, int> _colors(String? seed) {
    const light = Color(0xff00796b);
    const dark = Color(0xff77d9c7);
    final accent = cachedBackgroundColor(seed, Brightness.light, light);
    final accentDark = cachedBackgroundColor(seed, Brightness.dark, dark);
    // Keep the transport icon legible on especially bright or dark artwork.
    return {
      'surface': cachedCardColor(seed, Brightness.light, light).toARGB32(),
      'surfaceDark': cachedCardColor(seed, Brightness.dark, dark).toARGB32(),
      'accent':
          (accent.computeLuminance() > 0.27
                  ? Color.lerp(accent, const Color(0xff000000), 0.45)!
                  : accent)
              .toARGB32(),
      'accentDark':
          (accentDark.computeLuminance() < 0.38
                  ? Color.lerp(accentDark, const Color(0xffffffff), 0.48)!
                  : accentDark)
              .toARGB32(),
    };
  }

  static Future<Uri> _cachedArtwork(Uri uri) async =>
      (await AudioService.cacheManager.getSingleFile(uri.toString())).uri;
}
