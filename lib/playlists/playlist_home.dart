import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:color_thief_dart/color_thief_dart.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_media_metadata/flutter_media_metadata.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:tuple/tuple.dart';
import 'package:uuid/uuid.dart';

import '../home/home.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../state/audio_state.dart';
import '../state/setting_state.dart';
import '../type/episodebrief.dart';
import '../type/play_histroy.dart';
import '../type/playlist.dart';
import '../type/podcastlocal.dart';
import '../util/extension_helper.dart';
import '../util/helpers.dart';
import '../util/pageroute.dart';
import '../widgets/custom_widget.dart';
import '../widgets/dismissible_container.dart';
import '../widgets/image_cache_helper.dart';
import 'playlist_page.dart';

Uint8List? _resizeAlbumArtToPng(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return null;
  final thumbnail = img.copyResize(image, width: 300);
  return Uint8List.fromList(img.encodePng(thumbnail));
}

class PlaylistHome extends StatefulWidget {
  const PlaylistHome({super.key});

  @override
  _PlaylistHomeState createState() => _PlaylistHomeState();
}

class _PlaylistHomeState extends State<PlaylistHome> {
  Widget _body = const _Queue();
  String _selected = 'PlayNext';

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        context.read<AudioPlayerNotifier>().initPlaylist();
      }
    });
  }

  Widget _tabWidget({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool isSelected,
  }) {
    final bgColor = isSelected
        ? context.priamryContainer
        : context.surfaceContainerHigh;
    final fgColor = isSelected
        ? context.colorScheme.onPrimaryContainer
        : context.onSurfaceVariant;
    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isSelected ? 16 : 14,
            vertical: 9,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: fgColor),
              if (isSelected) ...[
                const SizedBox(width: 6),
                Text(
                  label,
                  style: context.textTheme.labelLarge?.copyWith(
                    color: fgColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final openPlaylistByDefault =
        context.read<SettingState>().openPlaylistDefault ?? false;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: PopScope<void>(
        canPop: !openPlaylistByDefault,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && openPlaylistByDefault) {
            Navigator.push(context, SlideRightRoute(page: const Home()));
          }
        },
        child: Scaffold(
          backgroundColor: context.background,
          appBar: AppBar(
            leading: const CustomBackButton(),
            centerTitle: true,
            scrolledUnderElevation: 0,
            systemOverlayStyle: context.overlay,
            title: Selector<AudioPlayerNotifier, EpisodeBrief?>(
              selector: (_, audio) => audio.episode,
              builder: (_, data, _) {
                return Text(
                  data?.title ?? s.playlists,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                );
              },
            ),
            backgroundColor: context.background,
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child:
                    Selector<
                      AudioPlayerNotifier,
                      Tuple4<Playlist?, bool, bool, EpisodeBrief?>
                    >(
                      selector: (_, audio) => Tuple4(
                        audio.playlist,
                        audio.playerRunning,
                        audio.playing,
                        audio.episode,
                      ),
                      builder: (_, data, _) {
                        final playlist = data.item1;
                        final running = data.item2;
                        final playing = data.item3;
                        final episode = data.item4;
                        final audio = context.read<AudioPlayerNotifier>();
                        final canSkipNext =
                            running &&
                            playlist != null &&
                            !(playlist.length == 1 && !playlist.isQueue);
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    children: [
                                      IconButton(
                                        tooltip: s.fastForward,
                                        icon: const Icon(
                                          Icons.fast_rewind_rounded,
                                        ),
                                        onPressed: running
                                            ? audio.rewind
                                            : null,
                                      ),
                                      Material(
                                        color: context.accentColor,
                                        shape: const CircleBorder(),
                                        elevation: 2,
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          customBorder: const CircleBorder(),
                                          onTap: () async {
                                            if (running) {
                                              playing
                                                  ? audio.pauseAduio()
                                                  : audio.resumeAudio();
                                            } else if (playlist == null ||
                                                playlist.isEmpty) {
                                              Fluttertoast.showToast(
                                                msg: 'Playlist is empty',
                                              );
                                            } else {
                                              try {
                                                await audio
                                                    .playFromLastPosition();
                                              } catch (_) {
                                                if (!context.mounted) return;
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      '${s.play}: ${s.statusFail}',
                                                    ),
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          child: SizedBox(
                                            width: 48,
                                            height: 48,
                                            child: Icon(
                                              playing
                                                  ? Icons.pause_rounded
                                                  : Icons.play_arrow_rounded,
                                              size: 28,
                                              color: context.onPrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: s.fastForward,
                                        icon: const Icon(
                                          Icons.fast_forward_rounded,
                                        ),
                                        onPressed: running
                                            ? audio.fastForward
                                            : null,
                                      ),
                                      IconButton(
                                        tooltip: s.playNext,
                                        icon: const Icon(
                                          Icons.skip_next_rounded,
                                        ),
                                        onPressed: canSkipNext
                                            ? audio.playNext
                                            : null,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  if (running)
                                    Selector<
                                      AudioPlayerNotifier,
                                      Tuple2<bool, String?>
                                    >(
                                      selector: (_, audio) => Tuple2(
                                        audio.buffering,
                                        audio.remoteErrorMessage,
                                      ),
                                      builder: (_, info, _) {
                                        if (info.item2 != null) {
                                          return Text(
                                            info.item2!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: context.error,
                                                ),
                                          );
                                        }
                                        if (info.item1) {
                                          return Text(
                                            s.buffering,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: context.accentColor,
                                                ),
                                          );
                                        }
                                        return ValueListenableBuilder<
                                          PlaybackProgress
                                        >(
                                          valueListenable:
                                              audio.progressListenable,
                                          builder: (_, progress, _) => Text(
                                            '${(progress.position ~/ 1000).toTime} / ${(progress.duration ~/ 1000).toTime}',
                                            style: context.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      context.onSurfaceVariant,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          ),
                                        );
                                      },
                                    )
                                  else
                                    Selector<AudioPlayerNotifier, int>(
                                      selector: (_, audio) =>
                                          audio.lastPosition,
                                      builder: (_, position, _) {
                                        return Text(
                                          '${(position ~/ 1000).toTime} / ${(episode?.duration ?? 0).toTime}',
                                          style: context.textTheme.bodySmall
                                              ?.copyWith(
                                                color: context.onSurfaceVariant,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                        );
                                      },
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            if (episode != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    SizedBox(
                                      width: 76,
                                      height: 76,
                                      child: Image(
                                        image: resizedEpisodeAvatar(
                                          episode,
                                          76,
                                          context,
                                        ),
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    if (running)
                                      ValueListenableBuilder<PlaybackProgress>(
                                        valueListenable:
                                            audio.progressListenable,
                                        builder: (_, progressValue, _) {
                                          final progress =
                                              progressValue.duration > 0
                                              ? ((progressValue.position *
                                                            100) ~/
                                                        progressValue.duration)
                                                    .clamp(0, 100)
                                              : 0;
                                          return RepaintBoundary(
                                            child: SizedBox(
                                              height: 76,
                                              width: 76,
                                              child: CustomPaint(
                                                painter:
                                                    CircleProgressIndicator(
                                                      progress,
                                                      color: Colors.black45,
                                                    ),
                                              ),
                                            ),
                                          );
                                        },
                                      )
                                    else
                                      Selector<AudioPlayerNotifier, int>(
                                        selector: (_, audio) {
                                          final duration =
                                              audio.episode?.duration ?? 0;
                                          if (duration > 0) {
                                            return (audio.lastPosition ~/
                                                    (duration * 10))
                                                .clamp(0, 100);
                                          }
                                          return 0;
                                        },
                                        builder: (_, progress, _) {
                                          return RepaintBoundary(
                                            child: SizedBox(
                                              height: 76,
                                              width: 76,
                                              child: CustomPaint(
                                                painter:
                                                    CircleProgressIndicator(
                                                      progress,
                                                      color: Colors.black45,
                                                    ),
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              )
                            else
                              Container(
                                decoration: BoxDecoration(
                                  color: context.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                width: 76,
                                height: 76,
                                child: Icon(
                                  Icons.podcasts_rounded,
                                  color: context.onSurfaceVariant,
                                  size: 28,
                                ),
                              ),
                          ],
                        );
                      },
                    ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _tabWidget(
                      icon: Icons.queue_music_rounded,
                      label: s.playNext,
                      isSelected: _selected == 'PlayNext',
                      onTap: () => setState(() {
                        _body = const _Queue();
                        _selected = 'PlayNext';
                      }),
                    ),
                    const SizedBox(width: 8),
                    _tabWidget(
                      icon: Icons.history_rounded,
                      label: s.settingsHistory,
                      isSelected: _selected == 'History',
                      onTap: () => setState(() {
                        _body = const _History();
                        _selected = 'History';
                      }),
                    ),
                    const SizedBox(width: 8),
                    _tabWidget(
                      icon: Icons.playlist_play_rounded,
                      label: s.playlists,
                      isSelected: _selected == 'Playlists',
                      onTap: () => setState(() {
                        _body = const _Playlists();
                        _selected = 'Playlists';
                      }),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                thickness: 1,
                color: context.outlineVariant.withValues(alpha: 0.4),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Queue extends StatefulWidget {
  const _Queue();

  @override
  __QueueState createState() => __QueueState();
}

class __QueueState extends State<_Queue> {
  Widget _emptyQueue(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.queue_music_rounded,
              size: 48,
              color: context.onSurfaceVariant.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 12),
            Text(
              context.s.playNextDes,
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    return Selector<
      AudioPlayerNotifier,
      Tuple3<Playlist?, bool, EpisodeBrief?>
    >(
      selector: (_, audio) =>
          Tuple3(audio.playlist, audio.playerRunning, audio.episode),
      builder: (_, data, _) {
        final queue = data.item1;
        final running = data.item2;
        final currentEpisode = data.item3;
        final episodes =
            queue?.episodes.whereType<EpisodeBrief>().toSet().toList() ??
            const <EpisodeBrief>[];

        if (queue == null || episodes.isEmpty) {
          return _emptyQueue(context);
        }

        if (queue.isQueue) {
          return ReorderableListView.builder(
            padding: EdgeInsets.only(bottom: 16 + bottomPadding),
            proxyDecorator: (child, index, animation) {
              return Material(
                elevation: 6,
                color: context.primaryColor,
                shadowColor: Colors.black26,
                child: child,
              );
            },
            onReorderItem: (oldIndex, newIndex) {
              context.read<AudioPlayerNotifier>().reorderPlaylist(
                oldIndex,
                newIndex,
              );
              setState(() {});
            },
            scrollDirection: Axis.vertical,
            itemCount: episodes.length,
            itemBuilder: (context, index) {
              final episode = episodes[index];
              final isPlayingCurrent =
                  running && episode.enclosureUrl == currentEpisode?.enclosureUrl;
              if (isPlayingCurrent) {
                return Column(
                  key: ValueKey('playing_${episode.enclosureUrl}'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ColoredBox(
                      color: context.surfaceContainerHigh,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10.0),
                        child: EpisodeCard(
                          episode,
                          isPlaying: true,
                          canReorder: true,
                          showDivider: false,
                          havePadding: false,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                  ],
                );
              }
              return DismissibleContainer(
                episode: episode,
                onRemove: (value) => setState(() {}),
                key: ValueKey(episode.enclosureUrl),
              );
            },
          );
        }

        return ListView.builder(
          padding: EdgeInsets.only(bottom: 16 + bottomPadding),
          itemCount: queue.episodes.length,
          itemBuilder: (context, index) {
            final episode = queue.episodes[index];
            if (episode == null) return const SizedBox.shrink();
            final isPlaying =
                currentEpisode != null &&
                currentEpisode.enclosureUrl == episode.enclosureUrl;
            return EpisodeCard(
              episode,
              isPlaying: isPlaying && running,
              tileColor: isPlaying ? context.surfaceContainerHigh : null,
              onTap: () async {
                if (!isPlaying) {
                  await context
                      .read<AudioPlayerNotifier>()
                      .loadEpisodeFromPlaylist(episode);
                }
              },
            );
          },
        );
      },
    );
  }
}

class _History extends StatefulWidget {
  const _History();

  @override
  __HistoryState createState() => __HistoryState();
}

class __HistoryState extends State<_History> {
  final dbHelper = DBHelper();
  bool _loadMore = false;
  late Future<List<PlayHistory>> _getData;
  int _top = 20;

  @override
  void initState() {
    super.initState();
    _getData = getPlayRecords(_top);
  }

  Future<List<PlayHistory>> getPlayRecords(int top) async {
    final playHistory = await dbHelper.getPlayRecords(top);
    for (final record in playHistory) {
      await record.getEpisode();
    }
    return playHistory;
  }

  Future<void> _loadMoreData() async {
    if (mounted) {
      setState(() => _loadMore = true);
    }
    _top += 20;
    final nextFuture = getPlayRecords(_top);
    await nextFuture;
    if (mounted) {
      setState(() {
        _getData = nextFuture;
        _loadMore = false;
      });
    }
  }

  Widget _timeTag(
    BuildContext context, {
    required EpisodeBrief episode,
    required int seconds,
    required double seekValue,
  }) {
    final audio = context.read<AudioPlayerNotifier>();
    final progress = seekValue.clamp(0.0, 1.0);
    return Material(
      color: context.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          audio.episodeLoad(episode, startPosition: seconds * 1000);
        },
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned.fill(
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: progress,
                child: ColoredBox(color: context.priamryContainer),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.play_arrow_rounded,
                    size: 14,
                    color: context.colorScheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    seconds.toTime,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: context.onSurface,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _playlistButton(BuildContext context, {required EpisodeBrief episode}) {
    final audio = context.read<AudioPlayerNotifier>();
    final s = context.s;
    return Selector<AudioPlayerNotifier, bool>(
      selector: (_, audio) =>
          audio.playlists.isNotEmpty && audio.queue.episodes.contains(episode),
      builder: (_, inQueue, _) {
        return IconButton(
          tooltip: s.playNext,
          icon: Icon(
            inQueue
                ? Icons.playlist_add_check_rounded
                : Icons.playlist_add_rounded,
            color: inQueue ? context.accentColor : context.onSurfaceVariant,
          ),
          onPressed: () {
            if (inQueue) {
              audio.delFromPlaylist(episode);
              Fluttertoast.showToast(
                msg: s.toastRemovePlaylist,
                gravity: ToastGravity.BOTTOM,
              );
            } else {
              audio.addToPlaylist(episode);
              Fluttertoast.showToast(
                msg: s.toastAddPlaylist,
                gravity: ToastGravity.BOTTOM,
              );
            }
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final audio = context.read<AudioPlayerNotifier>();
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    return FutureBuilder<List<PlayHistory>>(
      future: _getData,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: SizedBox(
              height: 24,
              width: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          );
        }
        final records = snapshot.data ?? const <PlayHistory>[];
        if (records.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 48,
                    color: context.onSurfaceVariant.withValues(alpha: 0.45),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.s.noEpisodeRecent,
                    textAlign: TextAlign.center,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return NotificationListener<ScrollNotification>(
          onNotification: (scrollInfo) {
            if (scrollInfo.metrics.pixels >=
                    scrollInfo.metrics.maxScrollExtent - 40 &&
                records.length == _top &&
                !_loadMore) {
              _loadMoreData();
            }
            return false;
          },
          child: ListView.builder(
            padding: EdgeInsets.only(bottom: 16 + bottomPadding),
            scrollDirection: Axis.vertical,
            itemCount: records.length + 1,
            itemBuilder: (context, index) {
              if (index == records.length) {
                return _loadMore
                    ? const SizedBox(
                        height: 2,
                        child: LinearProgressIndicator(),
                      )
                    : const SizedBox.shrink();
              }
              final record = records[index];
              final seekValue = record.seekValue ?? 0.0;
              final seconds = record.seconds ?? 0;
              final date = record.playdate?.millisecondsSinceEpoch ?? 0;
              final episode = record.episode;
              if (episode == null) return const SizedBox.shrink();
              final c = episode.backgroudColor(context);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                    onTap: () => audio.episodeLoad(
                      episode,
                      startPosition: seekValue < 0.9 ? seconds * 1000 : 0,
                    ),
                    leading: CircleAvatar(
                      radius: 22,
                      backgroundColor: c.withValues(alpha: 0.3),
                      backgroundImage: resizedEpisodeAvatar(
                        episode,
                        44,
                        context,
                      ),
                    ),
                    title: Text(
                      record.title ?? episode.title ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: <Widget>[
                          if (seekValue < 0.9) ...[
                            _timeTag(
                              context,
                              episode: episode,
                              seekValue: seekValue,
                              seconds: seconds,
                            ),
                            const SizedBox(width: 8),
                          ],
                          Expanded(
                            child: Text(
                              date > 0 ? date.toDate(context) : '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.bodySmall?.copyWith(
                                color: context.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    trailing: _playlistButton(context, episode: episode),
                  ),
                  Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: context.outlineVariant.withValues(alpha: 0.4),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _Playlists extends StatefulWidget {
  const _Playlists();

  @override
  __PlaylistsState createState() => __PlaylistsState();
}

class __PlaylistsState extends State<_Playlists> {
  final _dbHelper = DBHelper();
  final Map<String, Future<EpisodeBrief?>> _episodeFutures = {};

  Future<EpisodeBrief?> _getEpisode(String url) {
    return _episodeFutures.putIfAbsent(
      url,
      () => _dbHelper.getRssItemWithUrl(url),
    );
  }

  Widget _createNewPlaylistTile(BuildContext context) {
    final s = context.s;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      onTap: () {
        showGeneralDialog(
          context: context,
          barrierDismissible: true,
          barrierLabel: MaterialLocalizations.of(
            context,
          ).modalBarrierDismissLabel,
          barrierColor: Colors.black54,
          transitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (context, animation, secondaryAnimation) =>
              const _NewPlaylist(),
        );
      },
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 50,
          width: 50,
          color: context.surfaceContainerHigh,
          child: Center(
            child: Icon(Icons.add_rounded, color: context.accentColor),
          ),
        ),
      ),
      title: Text(
        s.createNewPlaylist,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    return Selector<AudioPlayerNotifier, List<Playlist>>(
      selector: (_, audio) => audio.playlists,
      builder: (_, data, _) {
        if (data.isEmpty) {
          return ListView(
            padding: EdgeInsets.only(top: 8, bottom: 16 + bottomPadding),
            children: [_createNewPlaylistTile(context)],
          );
        }
        return ScrollConfiguration(
          behavior: NoGrowBehavior(),
          child: ListView.builder(
            padding: EdgeInsets.only(bottom: 16 + bottomPadding),
            itemCount: data.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                final queue = data.first;
                final collageEpisodes = queue.episodes
                    .whereType<EpisodeBrief>()
                    .take(4)
                    .toList();
                return InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (context) => PlaylistDetail(queue),
                      ),
                    ).then((value) {
                      if (mounted) setState(() {});
                    });
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            height: 80,
                            width: 80,
                            color: context.surfaceContainerHigh,
                            child: collageEpisodes.isEmpty
                                ? Icon(
                                    Icons.queue_music_rounded,
                                    size: 32,
                                    color: context.onSurfaceVariant,
                                  )
                                : GridView.builder(
                                    physics:
                                        const NeverScrollableScrollPhysics(),
                                    padding: EdgeInsets.zero,
                                    gridDelegate:
                                        const SliverGridDelegateWithFixedCrossAxisCount(
                                          childAspectRatio: 1,
                                          crossAxisCount: 2,
                                          mainAxisSpacing: 0.0,
                                          crossAxisSpacing: 0.0,
                                        ),
                                    itemCount: collageEpisodes.length,
                                    itemBuilder: (_, idx) {
                                      return Image(
                                        image: resizedEpisodeAvatar(
                                          collageEpisodes[idx],
                                          40,
                                          context,
                                        ),
                                        fit: BoxFit.cover,
                                      );
                                    },
                                  ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.queue,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${queue.length} ${s.episode(queue.length).toLowerCase()}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 4),
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  foregroundColor: context.accentColor,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  textStyle: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                onPressed: () {
                                  context
                                      .read<AudioPlayerNotifier>()
                                      .playlistLoad(queue);
                                },
                                icon: const Icon(
                                  Icons.play_arrow_rounded,
                                  size: 20,
                                ),
                                label: Text(s.play.toUpperCase()),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              if (index < data.length) {
                final playlist = data[index];
                final episodeList = playlist.episodeList;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  onTap: () async {
                    final nav = Navigator.of(context);
                    await context.read<AudioPlayerNotifier>().updatePlaylist(
                      playlist,
                      updateEpisodes: true,
                    );
                    if (!mounted) return;
                    nav.push(
                      MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (context) => PlaylistDetail(playlist),
                      ),
                    );
                  },
                  leading: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      height: 50,
                      width: 50,
                      color: context.surfaceContainerHigh,
                      child: episodeList.isEmpty
                          ? Icon(
                              Icons.playlist_play_rounded,
                              color: context.onSurfaceVariant,
                            )
                          : FutureBuilder<EpisodeBrief?>(
                              future: _getEpisode(episodeList.first),
                              builder: (_, snapshot) {
                                if (snapshot.data != null) {
                                  return Image(
                                    image: resizedEpisodeAvatar(
                                      snapshot.data!,
                                      50,
                                      context,
                                    ),
                                    fit: BoxFit.cover,
                                  );
                                }
                                return Icon(
                                  Icons.playlist_play_rounded,
                                  color: context.onSurfaceVariant,
                                );
                              },
                            ),
                    ),
                  ),
                  title: Text(
                    playlist.name ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${playlist.length} ${s.episode(playlist.length).toLowerCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: context.onSurfaceVariant,
                    ),
                  ),
                  trailing: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: context.accentColor,
                      textStyle: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 20),
                    label: Text(s.play.toUpperCase()),
                    onPressed: () {
                      context.read<AudioPlayerNotifier>().playlistLoad(
                        playlist,
                      );
                    },
                  ),
                );
              }
              return _createNewPlaylistTile(context);
            },
          ),
        );
      },
    );
  }
}

enum NewPlaylistOption { blank, randon10, latest10, folder }

class _NewPlaylist extends StatefulWidget {
  const _NewPlaylist();

  @override
  __NewPlaylistState createState() => __NewPlaylistState();
}

class __NewPlaylistState extends State<_NewPlaylist> {
  final _dbHelper = DBHelper();
  String _playlistName = '';
  NewPlaylistOption _option = NewPlaylistOption.blank;
  bool _loadFolder = false;
  late final FocusNode _focusNode;
  int? _error;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Future<List<EpisodeBrief>> _random() async {
    return _dbHelper.getRandomRssItem(10);
  }

  Future<List<EpisodeBrief>> _recent() async {
    return _dbHelper.getRecentRssItem(10);
  }

  Widget _createOption(NewPlaylistOption option) {
    final isSelected = _option == option;
    return Material(
      color: isSelected ? context.accentColor : context.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          setState(() => _option = option);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Text(
            _optionLabel(option).first,
            style: context.textTheme.labelMedium?.copyWith(
              color: isSelected ? context.onPrimary : context.onSurface,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  List<String> _optionLabel(NewPlaylistOption option) {
    switch (option) {
      case NewPlaylistOption.blank:
        return ['Empty', 'Add episodes later'];
      case NewPlaylistOption.randon10:
        return ['Random 10', 'Add 10 random episodes to playlist'];
      case NewPlaylistOption.latest10:
        return ['Latest 10', 'Add 10 latest updated episodes to playlist'];
      case NewPlaylistOption.folder:
        return ['Local folder', 'Choose a local folder'];
    }
  }

  Future<List<EpisodeBrief>> _loadLocalFolder() async {
    final episodes = <EpisodeBrief>[];
    String? dirPath;
    try {
      dirPath = await FilePicker.getDirectoryPath();
    } catch (e) {
      developer.log(e.toString(), name: 'Failed to load dir.');
    }
    final localFolder = await _dbHelper.getPodcastLocal([localFolderId]);
    if (localFolder.isEmpty) {
      const localPodcast = PodcastLocal(
        'Local Folder',
        '',
        '',
        '',
        'Local Folder',
        localFolderId,
        '',
        '',
        '',
        [],
      );
      await _dbHelper.savePodcastLocal(localPodcast);
    }
    if (dirPath != null) {
      final dir = Directory(dirPath);
      for (final file in dir.listSync()) {
        if (file is File && file.path.split('.').last == 'mp3') {
          final episode = await _getEpisodeFromFile(file.path);
          episodes.add(episode);
          await _dbHelper.saveLocalEpisode(episode);
        }
      }
    }
    return episodes;
  }

  Future<EpisodeBrief> _getEpisodeFromFile(String path) async {
    final fileLength = (await File(path).stat()).size;
    final pubDate = DateTime.now().millisecondsSinceEpoch;
    var primaryColor = '';
    var imagePath = '';
    final metadata = await MetadataRetriever.fromFile(File(path));
    if (metadata.albumArt != null) {
      final dir = await getApplicationDocumentsDirectory();
      final pngBytes = await compute(_resizeAlbumArtToPng, metadata.albumArt!);
      if (pngBytes != null) {
        final uuid = const Uuid().v4();
        imagePath = "${dir.path}/$uuid.png";
        await File(imagePath).writeAsBytes(pngBytes);
        primaryColor = await _getColor(File(imagePath));
      }
    }
    final fileName = path.split('/').last;
    return EpisodeBrief(
      fileName,
      'file://$path',
      fileLength,
      pubDate,
      metadata.albumName ?? '',
      primaryColor,
      metadata.trackDuration,
      0,
      '',
      0,
      episodeImage: imagePath,
    );
  }

  Future<String> _getColor(File file) async {
    final imageProvider = FileImage(file);
    final colorImage = await getImageFromProvider(imageProvider);
    final color = await getColorFromImage(colorImage);
    return color.toString();
  }

  Future<void> _submit() async {
    final trimmed = _playlistName.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = 0);
      return;
    }
    final audio = context.read<AudioPlayerNotifier>();
    if (audio.playlistExisted(trimmed)) {
      setState(() => _error = 1);
      return;
    }
    Playlist? playlist;
    switch (_option) {
      case NewPlaylistOption.blank:
        playlist = Playlist(trimmed);
        break;
      case NewPlaylistOption.latest10:
        final recent = await _recent();
        playlist = Playlist(
          trimmed,
          episodeList: [for (final e in recent) e.enclosureUrl],
        );
        await playlist.getPlaylist();
        break;
      case NewPlaylistOption.randon10:
        final random = await _random();
        playlist = Playlist(
          trimmed,
          episodeList: [for (final e in random) e.enclosureUrl],
        );
        await playlist.getPlaylist();
        break;
      case NewPlaylistOption.folder:
        _focusNode.unfocus();
        setState(() => _loadFolder = true);
        final episodes = await _loadLocalFolder();
        if (episodes.isNotEmpty) {
          playlist = Playlist(
            trimmed,
            isLocal: true,
            episodeList: [for (final e in episodes) e.enclosureUrl],
          );
          await playlist.getPlaylist();
        }
        if (mounted) {
          setState(() => _loadFolder = false);
        }
        break;
    }
    if (playlist == null || !mounted) return;
    audio.addPlaylist(playlist);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      elevation: 2,
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      actions: <Widget>[
        TextButton(
          onPressed: _loadFolder ? null : () => Navigator.of(context).pop(),
          child: Text(
            s.cancel,
            style: TextStyle(color: context.onSurfaceVariant),
          ),
        ),
        TextButton(
          onPressed: _loadFolder ? null : _submit,
          child: Text(
            s.confirm,
            style: TextStyle(color: context.accentColor),
          ),
        ),
      ],
      title: SizedBox(
        width: context.width - 160,
        child: Text(s.createNewPlaylist),
      ),
      content: _loadFolder
          ? SizedBox(
              height: 56,
              child: Center(
                child: Platform.isIOS
                    ? const CupertinoActivityIndicator()
                    : const CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  focusNode: _focusNode,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    hintText: s.createNewPlaylist,
                    filled: true,
                    focusedBorder: UnderlineInputBorder(
                      borderSide: BorderSide(
                        color: context.accentColor,
                        width: 2.0,
                      ),
                    ),
                    enabledBorder: UnderlineInputBorder(
                      borderSide: BorderSide(
                        color: context.outlineVariant,
                        width: 1.5,
                      ),
                    ),
                  ),
                  cursorRadius: const Radius.circular(2),
                  autofocus: true,
                  maxLines: 1,
                  textInputAction: TextInputAction.done,
                  onChanged: (value) {
                    _playlistName = value;
                    if (_error != null) {
                      setState(() => _error = null);
                    }
                  },
                  onSubmitted: (_) => _submit(),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _error == 1 ? s.playlistExisted : s.playlistNameEmpty,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: context.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _createOption(NewPlaylistOption.blank),
                    _createOption(NewPlaylistOption.randon10),
                    _createOption(NewPlaylistOption.latest10),
                    _createOption(NewPlaylistOption.folder),
                  ],
                ),
              ],
            ),
    );
  }
}
