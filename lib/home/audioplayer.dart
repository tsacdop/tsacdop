import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:line_icons/line_icons.dart';
import 'package:marquee/marquee.dart';
import 'package:provider/provider.dart';
import 'package:tsacdop/episodes/shownote.dart';
import 'package:tuple/tuple.dart';

import '../episodes/episode_detail.dart';
import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../playlists/playlist_home.dart';
import '../state/audio_state.dart';
import '../type/chapter.dart';
import '../type/episodebrief.dart';
import '../type/play_histroy.dart';
import '../type/playlist.dart';
import '../util/extension_helper.dart';
import '../util/pageroute.dart';
import '../widgets/audiopanel.dart';
import '../widgets/custom_slider.dart';
import '../widgets/custom_widget.dart';
import 'resume_playback.dart';

const List kMinsToSelect = [10, 15, 20, 25, 30, 45, 60, 70, 80, 90, 99];
const List kMinPlayerHeight = <double>[70.0, 75.0, 80.0];
const List kMaxPlayerHeight = <double>[300.0, 325.0, 350.0];

String _formatSpeed(double speed) {
  if (speed == speed.roundToDouble()) {
    return '${speed.toStringAsFixed(1)}x';
  }
  final twoDec = speed.toStringAsFixed(2);
  if (twoDec.endsWith('0')) {
    return '${speed.toStringAsFixed(1)}x';
  }
  return '${twoDec}x';
}

class PlayerWidget extends StatelessWidget {
  const PlayerWidget({
    super.key,
    this.playerKey,
    this.isPlayingPage = false,
    this.onExpandedChanged,
    this.collapsedBottomPadding = 0,
  });
  final GlobalKey<AudioPanelState>? playerKey;
  final bool isPlayingPage;
  final ValueChanged<bool>? onExpandedChanged;
  final double collapsedBottomPadding;

  @override
  Widget build(BuildContext context) {
    return Selector<AudioPlayerNotifier, Tuple3<bool, PlayerHeight?, bool>>(
      selector: (_, audio) =>
          Tuple3(audio.playerRunning, audio.playerHeight, audio.canResume),
      builder: (_, data, _) {
        if (!data.item1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            onExpandedChanged?.call(false);
          });
          if (!data.item3) return const Center();
          return Align(
            alignment: Alignment.bottomCenter,
            child: Selector<AudioPlayerNotifier, Tuple2<EpisodeBrief?, int>>(
              selector: (_, audio) => Tuple2(audio.episode, audio.lastPosition),
              builder: (context, saved, _) => ResumePlaybackBar(
                episode: saved.item1!,
                position: saved.item2,
                bottomPadding: collapsedBottomPadding,
                onResume: context
                    .read<AudioPlayerNotifier>()
                    .playFromLastPosition,
              ),
            ),
          );
        } else {
          final height = data.item2 ?? PlayerHeight.short;
          final minHeight =
              (kMinPlayerHeight[height.index] as double) +
              collapsedBottomPadding;
          final maxHeight = math.min(
            kMaxPlayerHeight[height.index] as double,
            context.height - 20,
          );
          final expandHeight = context.height - context.paddingTop - 20;
          return AudioPanel(
            minHeight: minHeight,
            maxHeight: maxHeight,
            expandHeight: expandHeight,
            key: playerKey,
            onExpandedChanged: onExpandedChanged,
            miniPanel: _MiniPanel(
              bottomPadding: collapsedBottomPadding,
              onExpand: () => playerKey?.currentState?.scrollToTop(),
            ),
            expandedPanel: ControlPanel(
              maxHeight: maxHeight,
              expandHeight: expandHeight,
              isPlayingPage: isPlayingPage,
              onExpand: () => playerKey?.currentState?.scrollToTop(),
              onClose: () => playerKey?.currentState?.backToMini(),
            ),
          );
        }
      },
    );
  }
}

class _MiniPanel extends StatelessWidget {
  const _MiniPanel({required this.bottomPadding, this.onExpand});

  final double bottomPadding;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final s = context.s;
    return Selector<AudioPlayerNotifier, EpisodeBrief?>(
      selector: (_, audio) => audio.episode,
      builder: (context, episode, _) {
        final bgColor = episode == null
            ? context.primaryColor
            : episode.cardColor(context);
        final progressColor = episode != null
            ? episode.backgroudColor(context)
            : context.accentColor;

        return Material(
          color: bgColor,
          surfaceTintColor: Colors.transparent,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: context.outlineVariant.withValues(alpha: 0.4),
                  width: 0.5,
                ),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                children: <Widget>[
                  ValueListenableBuilder<PlaybackProgress>(
                    valueListenable: audio.progressListenable,
                    builder: (_, progress, _) {
                      return SizedBox(
                        height: 2.5,
                        child: LinearProgressIndicator(
                          value: progress.sliderValue.clamp(0.0, 1.0),
                          backgroundColor: context.outlineVariant.withValues(
                            alpha: 0.25,
                          ),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            progressColor,
                          ),
                        ),
                      );
                    },
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 14, right: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: <Widget>[
                          Expanded(
                            child: InkWell(
                              onTap: onExpand,
                              borderRadius: BorderRadius.circular(10),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 6,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      episode?.title ?? '',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: context.onSurface,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Selector<
                                      AudioPlayerNotifier,
                                      Tuple3<bool, int, String?>
                                    >(
                                      selector: (_, audio) => Tuple3(
                                        audio.buffering,
                                        math.max(
                                          0,
                                          (audio.backgroundAudioDuration -
                                                  (audio.backgroundAudioPosition ??
                                                      0)) ~/
                                              1000,
                                        ),
                                        audio.remoteErrorMessage,
                                      ),
                                      builder: (_, data, _) {
                                        if (data.item3 != null) {
                                          return Text(
                                            data.item3!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: context.error,
                                            ),
                                          );
                                        }
                                        if (data.item1) {
                                          return Text(
                                            s.buffering,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: context.accentColor,
                                            ),
                                          );
                                        }
                                        return Text(
                                          s.timeLeft(data.item2.toTime),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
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
                            ),
                          ),
                          const SizedBox(width: 6),
                          Selector<AudioPlayerNotifier, Tuple2<bool, bool>>(
                            selector: (_, audio) =>
                                Tuple2(audio.buffering, audio.playing),
                            builder: (_, state, _) {
                              final buffering = state.item1;
                              final playing = state.item2;
                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Material(
                                    type: MaterialType.transparency,
                                    shape: const CircleBorder(),
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: buffering
                                          ? null
                                          : playing
                                          ? () => audio.pauseAduio()
                                          : () => audio.resumeAudio(),
                                      child: SizedBox(
                                        width: 44,
                                        height: 44,
                                        child: Center(
                                          child: buffering
                                              ? SizedBox(
                                                  width: 40,
                                                  height: 40,
                                                  child: Stack(
                                                    alignment: Alignment.center,
                                                    children: <Widget>[
                                                      if (episode != null)
                                                        SizedBox(
                                                          width: 36,
                                                          height: 36,
                                                          child: CircleAvatar(
                                                            backgroundColor:
                                                                episode
                                                                    .backgroudColor(
                                                                      context,
                                                                    ),
                                                            backgroundImage:
                                                                episode
                                                                    .avatarImage,
                                                          ),
                                                        ),
                                                      Container(
                                                        width: 40,
                                                        height: 40,
                                                        decoration: BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          color: Colors.black
                                                              .withValues(
                                                                alpha: 0.45,
                                                              ),
                                                        ),
                                                      ),
                                                      const SizedBox(
                                                        width: 18,
                                                        height: 18,
                                                        child:
                                                            CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              : playing && episode != null
                                              ? OverflowBox(
                                                  maxHeight: 52,
                                                  child: RepaintBoundary(
                                                    child: ImageRotate(
                                                      episodeItem: episode,
                                                    ),
                                                  ),
                                                )
                                              : SizedBox(
                                                  width: 40,
                                                  height: 40,
                                                  child: Stack(
                                                    alignment: Alignment.center,
                                                    children: <Widget>[
                                                      if (episode != null)
                                                        SizedBox(
                                                          width: 36,
                                                          height: 36,
                                                          child: CircleAvatar(
                                                            backgroundColor:
                                                                episode
                                                                    .backgroudColor(
                                                                      context,
                                                                    ),
                                                            backgroundImage:
                                                                episode
                                                                    .avatarImage,
                                                          ),
                                                        ),
                                                      Container(
                                                        width: 40,
                                                        height: 40,
                                                        decoration: BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          color: Colors.black
                                                              .withValues(
                                                                alpha: 0.45,
                                                              ),
                                                        ),
                                                      ),
                                                      const Icon(
                                                        Icons
                                                            .play_arrow_rounded,
                                                        color: Colors.white,
                                                        size: 22,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: () => audio.playNext(),
                                    iconSize: 24.0,
                                    icon: const Icon(Icons.skip_next_rounded),
                                    color: context.onSurface,
                                  ),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class LastPosition extends StatefulWidget {
  const LastPosition({super.key});

  @override
  State<LastPosition> createState() => _LastPositionState();
}

class _LastPositionState extends State<LastPosition> {
  final DBHelper _dbHelper = DBHelper();
  String? _cachedEpisodeUrl;
  Future<PlayHistory>? _positionFuture;

  Future<PlayHistory> _getPosition(EpisodeBrief episode) {
    if (_cachedEpisodeUrl != episode.enclosureUrl || _positionFuture == null) {
      _cachedEpisodeUrl = episode.enclosureUrl;
      _positionFuture = _dbHelper.getPosition(episode);
    }
    return _positionFuture!;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    return Selector<AudioPlayerNotifier, EpisodeBrief?>(
      selector: (_, audio) => audio.episode,
      builder: (context, episode, child) {
        if (episode == null) return const SizedBox.shrink();
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Selector<AudioPlayerNotifier, bool?>(
                selector: (_, audio) => audio.skipSilence,
                builder: (_, data, _) {
                  final enabled = data ?? false;
                  return TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: enabled
                          ? context.accentColor
                          : context.onSurfaceVariant,
                      backgroundColor: enabled
                          ? context.accentColor.withValues(alpha: 0.12)
                          : Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: enabled
                              ? context.accentColor
                              : context.outlineVariant,
                        ),
                      ),
                    ),
                    onPressed: () =>
                        audio.setSkipSilence(skipSilence: !enabled),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.flash_on_rounded,
                          size: 16,
                          color: enabled
                              ? context.accentColor
                              : context.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          s.skipSilence,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: enabled
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: enabled
                                ? context.accentColor
                                : context.onSurface,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              Selector<AudioPlayerNotifier, bool?>(
                selector: (_, audio) => audio.boostVolume,
                builder: (_, data, _) {
                  final enabled = data ?? false;
                  return TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: enabled
                          ? context.accentColor
                          : context.onSurfaceVariant,
                      backgroundColor: enabled
                          ? context.accentColor.withValues(alpha: 0.12)
                          : Colors.transparent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: enabled
                              ? context.accentColor
                              : context.outlineVariant,
                        ),
                      ),
                    ),
                    onPressed: () =>
                        audio.setBoostVolume(boostVolume: !enabled),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.volume_up_rounded,
                          size: 16,
                          color: enabled
                              ? context.accentColor
                              : context.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          s.boostVolume,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: enabled
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: enabled
                                ? context.accentColor
                                : context.onSurface,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: 8),
              FutureBuilder<PlayHistory>(
                future: _getPosition(episode),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) return const SizedBox.shrink();
                  final history = snapshot.data!;
                  if ((history.seekValue ?? 0) > 0.90) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CustomPaint(
                          painter: ListenedAllPainter(
                            context.accentColor,
                            stroke: 2.0,
                          ),
                        ),
                      ),
                    );
                  }
                  if ((history.seconds ?? 0) < 10) {
                    return const SizedBox.shrink();
                  }
                  return OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: context.accentColor,
                      side: BorderSide(color: context.accentColor),
                      shape: const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () =>
                        audio.seekTo((history.seconds! * 1000).toInt()),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CustomPaint(
                            painter: ListenedPainter(
                              context.accentColor,
                              stroke: 2.0,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          history.seconds!.toTime,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Selector<AudioPlayerNotifier, double>(
                selector: (_, audio) => audio.switchValue,
                builder: (_, data, _) => data == 1
                    ? SizedBox(
                        height: 24,
                        width: 34,
                        child: Transform.rotate(
                          angle: math.pi * 0.7,
                          child: Icon(
                            Icons.brightness_2,
                            size: 16,
                            color: context.accentColor,
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }
}

class PlaylistWidget extends StatefulWidget {
  const PlaylistWidget({super.key});

  @override
  State<PlaylistWidget> createState() => _PlaylistWidgetState();
}

class _PlaylistWidgetState extends State<PlaylistWidget> {
  @override
  Widget build(BuildContext context) {
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Material(
        color: context.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        child: Selector<AudioPlayerNotifier, Tuple2<Playlist?, EpisodeBrief?>>(
          selector: (_, audio) => Tuple2(audio.playlist, audio.episode),
          builder: (_, data, _) {
            final playlist = data.item1;
            if (playlist == null) return const SizedBox.shrink();
            final episodes = playlist.episodes;
            return Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: episodes.length,
                    itemBuilder: (context, index) {
                      final ep = episodes[index];
                      if (ep == null) return const SizedBox.shrink();
                      final isPlaying = ep == data.item2;
                      final rowBg = isPlaying
                          ? context.colorScheme.primaryContainer
                          : Colors.transparent;
                      final rowFg = isPlaying
                          ? context.colorScheme.onPrimaryContainer
                          : context.onSurface;
                      return Material(
                        color: rowBg,
                        child: InkWell(
                          onTap: () async {
                            if (!isPlaying) {
                              if (playlist.name == 'Queue') {
                                audio.episodeLoad(ep);
                              } else {
                                await context
                                    .read<AudioPlayerNotifier>()
                                    .loadEpisodeFromPlaylist(ep);
                              }
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: <Widget>[
                                CircleAvatar(
                                  radius: 16,
                                  backgroundImage: ep.avatarImage,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    ep.title ?? '',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: rowFg,
                                      fontWeight: isPlaying
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                                if (isPlaying)
                                  Container(
                                    height: 20,
                                    width: 20,
                                    margin: const EdgeInsets.only(left: 10),
                                    child: RepaintBoundary(
                                      child: WaveLoader(color: rowFg),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: context.outlineVariant.withValues(alpha: 0.4),
                ),
                SizedBox(
                  height: 56.0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            playlist.name == 'Queue'
                                ? context.s.queue
                                : '${context.s.homeMenuPlaylist}-${playlist.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.accentColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Material(
                          borderRadius: BorderRadius.circular(20),
                          clipBehavior: Clip.antiAlias,
                          color: context.surfaceContainerHigh,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => audio.playNext(),
                            child: SizedBox(
                              height: 40,
                              width: 40,
                              child: Icon(
                                Icons.skip_next,
                                size: 22,
                                color: context.onSurface,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Material(
                          borderRadius: BorderRadius.circular(20),
                          clipBehavior: Clip.antiAlias,
                          color: context.surfaceContainerHigh,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () {
                              Navigator.push(
                                context,
                                SlideLeftRoute(page: PlaylistHome()),
                              );
                            },
                            child: SizedBox(
                              height: 40.0,
                              width: 40.0,
                              child: Icon(
                                Icons.queue_music,
                                size: 22.0,
                                color: context.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class SleepMode extends StatefulWidget {
  const SleepMode({super.key});

  @override
  SleepModeState createState() => SleepModeState();
}

class SleepModeState extends State<SleepMode>
    with SingleTickerProviderStateMixin {
  int _minSelected = 30;
  bool _openClock = false;
  late AnimationController _controller;
  late Animation<double> _animation;
  bool _syncedInitialController = false;

  Future<void> _getDefaultTime() async {
    final defaultSleepTimerStorage = KeyValueStorage(defaultSleepTimerKey);
    final defaultTime = await defaultSleepTimerStorage.getInt(defaultValue: 30);
    if (mounted) setState(() => _minSelected = defaultTime);
  }

  @override
  void initState() {
    super.initState();
    _getDefaultTime();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
        if (audio.switchValue != 1) {
          audio
            ..sleepTimer(_minSelected)
            ..setSwitchValue = 1;
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_syncedInitialController) {
      _syncedInitialController = true;
      final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
      if (audio.switchValue == 1) {
        _controller.value = 1.0;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleMode(AudioPlayerNotifier audio, SleepTimerMode mode, bool active) {
    audio.setSleepTimerMode = mode;
    if (!active) {
      _controller.forward(from: 0.0);
    } else {
      _controller.reverse();
      audio.cancelTimer();
    }
  }

  Widget _buildActionPill({
    required BuildContext context,
    required Widget label,
    required VoidCallback onTap,
    required bool isNight,
    required bool isSelected,
  }) {
    final borderColor = isNight
        ? Colors.white54
        : isSelected
        ? context.accentColor
        : context.outlineVariant;
    final bgColor = isNight
        ? Colors.white.withValues(alpha: 0.12)
        : context.surfaceContainerHigh;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 110, minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(color: borderColor),
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: label,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final colorTween = ColorTween(
      begin: context.surfaceContainer,
      end: const Color(0xFF0A0D16),
    );

    return Selector<AudioPlayerNotifier, Tuple2<double, SleepTimerMode>>(
      selector: (_, audio) => Tuple2(audio.switchValue, audio.sleepTimerMode),
      builder: (_, data, _) {
        final isActive = data.item1 == 1;
        final activeMode = data.item2;

        return AnimatedBuilder(
          animation: _animation,
          builder: (context, _) {
            final t = isActive ? 1.0 : _animation.value;
            final isNight = t > 0.5;

            return ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Container(
                color: colorTween.transform(t),
                child: Stack(
                  children: <Widget>[
                    if (isActive)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: RepaintBoundary(
                            child: CustomPaint(painter: StarSky()),
                          ),
                        ),
                      ),
                    if (isActive) const MeteorLoader(),
                    Column(
                      children: <Widget>[
                        Expanded(
                          child: isActive || t > 0.6
                              ? Center(
                                  child: Transform.translate(
                                    offset: Offset(0, 12 * (1 - t)),
                                    child: Opacity(
                                      opacity: t.clamp(0.0, 1.0),
                                      child: Text(
                                        s.goodNight,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 22,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : Opacity(
                                  opacity: (1 - t * 1.6).clamp(0.0, 1.0),
                                  child: Center(
                                    child: SingleChildScrollView(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      child: _openClock
                                          ? SleepTimerPicker(
                                              onChange: (duration) {
                                                setState(() {
                                                  _minSelected =
                                                      duration.inMinutes;
                                                });
                                              },
                                            )
                                          : Wrap(
                                              spacing: 10,
                                              runSpacing: 10,
                                              alignment: WrapAlignment.center,
                                              children: kMinsToSelect.map((e) {
                                                final selected =
                                                    e == _minSelected;
                                                return Material(
                                                  color: selected
                                                      ? context.accentColor
                                                      : context
                                                            .surfaceContainerHigh,
                                                  shape: const CircleBorder(),
                                                  clipBehavior: Clip.antiAlias,
                                                  child: InkWell(
                                                    customBorder:
                                                        const CircleBorder(),
                                                    onTap: () => setState(
                                                      () => _minSelected =
                                                          e as int,
                                                    ),
                                                    child: SizedBox(
                                                      width: 42,
                                                      height: 42,
                                                      child: Center(
                                                        child: Text(
                                                          e.toString(),
                                                          style: TextStyle(
                                                            fontSize: 13.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: selected
                                                                ? context
                                                                      .onPrimary
                                                                : context
                                                                      .onSurface,
                                                            fontFeatures: const [
                                                              FontFeature.tabularFigures(),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              }).toList(),
                                            ),
                                    ),
                                  ),
                                ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            child: isActive
                                ? Center(
                                    key: ValueKey(activeMode),
                                    child: activeMode ==
                                            SleepTimerMode.endOfEpisode
                                        ? _buildActionPill(
                                            context: context,
                                            isNight: true,
                                            isSelected: true,
                                            onTap: () => _toggleMode(
                                              audio,
                                              SleepTimerMode.endOfEpisode,
                                              true,
                                            ),
                                            label: Text(
                                              s.endOfEpisode,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          )
                                        : _buildActionPill(
                                            context: context,
                                            isNight: true,
                                            isSelected: true,
                                            onTap: () => _toggleMode(
                                              audio,
                                              SleepTimerMode.timer,
                                              true,
                                            ),
                                            label:
                                                Selector<
                                                  AudioPlayerNotifier,
                                                  int
                                                >(
                                                  selector: (_, audio) =>
                                                      audio.timeLeft,
                                                  builder: (_, timeLeft, _) =>
                                                      Text(
                                                        timeLeft.toTime,
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          fontFeatures: [
                                                            FontFeature.tabularFigures(),
                                                          ],
                                                        ),
                                                      ),
                                                ),
                                          ),
                                  )
                                : Row(
                                    key: const ValueKey('sleep-idle-actions'),
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: <Widget>[
                                      Flexible(
                                        child: _buildActionPill(
                                          context: context,
                                          isNight: isNight,
                                          isSelected: false,
                                          onTap: () => _toggleMode(
                                            audio,
                                            SleepTimerMode.endOfEpisode,
                                            false,
                                          ),
                                          label: Text(
                                            s.endOfEpisode,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: isNight
                                                  ? Colors.white
                                                  : context.onSurface,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Flexible(
                                        child: _buildActionPill(
                                          context: context,
                                          isNight: isNight,
                                          isSelected: false,
                                          onTap: () => _toggleMode(
                                            audio,
                                            SleepTimerMode.timer,
                                            false,
                                          ),
                                          label: Text(
                                            (_minSelected * 60).toTime,
                                            style: TextStyle(
                                              color: isNight
                                                  ? Colors.white
                                                  : context.onSurface,
                                              fontWeight: FontWeight.w600,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                        Divider(
                          height: 1,
                          thickness: 0.5,
                          color: isNight
                              ? Colors.white24
                              : context.outlineVariant.withValues(alpha: 0.4),
                        ),
                        SizedBox(
                          height: 56.0,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16.0,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  context.s.sleepTimer,
                                  style: TextStyle(
                                    color: isNight
                                        ? Colors.white
                                        : context.accentColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                const Spacer(),
                                if (!isActive)
                                  Material(
                                    borderRadius: BorderRadius.circular(20),
                                    clipBehavior: Clip.antiAlias,
                                    color: context.surfaceContainerHigh,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(20),
                                      onTap: () {
                                        setState(() {
                                          _openClock = !_openClock;
                                        });
                                      },
                                      child: SizedBox(
                                        height: 40.0,
                                        width: 40.0,
                                        child: Icon(
                                          _openClock
                                              ? LineIcons.stopwatch
                                              : LineIcons.clock,
                                          size: 20.0,
                                          color: context.onSurface,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class ChaptersWidget extends StatefulWidget {
  const ChaptersWidget({super.key});

  @override
  State<ChaptersWidget> createState() => _ChaptersWidgetState();
}

class _ChaptersWidgetState extends State<ChaptersWidget> {
  bool _showChapter = false;
  String? _cachedChapterLink;
  Future<List<Chapters>?>? _chaptersFuture;

  Future<List<Chapters>?> _getChaptersCached(EpisodeBrief episode) {
    final link = episode.chapterLink ?? '';
    if (_cachedChapterLink != link || _chaptersFuture == null) {
      _cachedChapterLink = link;
      _chaptersFuture = _getChapters(episode);
    }
    return _chaptersFuture!;
  }

  Future<List<Chapters>?> _getChapters(EpisodeBrief episode) async {
    if (episode.chapterLink == null || episode.chapterLink!.isEmpty) {
      return [];
    }
    try {
      final file = await DefaultCacheManager().getSingleFile(
        episode.chapterLink!,
      );
      final response = await file.readAsString();
      final chapterInfo = ChapterInfo.fromJson(jsonDecode(response));
      return chapterInfo.chapters;
    } catch (e) {
      developer.log('Download chapter error', error: e);
      return [];
    }
  }

  Widget _chapterDetailWidget(Chapters chapters) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: context.accentColor,
              side: BorderSide(color: context.accentColor),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () {
              context.read<AudioPlayerNotifier>().seekTo(
                (chapters.startTime ?? 0) * 1000,
              );
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CustomPaint(
                    painter: ListenedPainter(context.accentColor, stroke: 2.0),
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  (chapters.startTime ?? 0).toTime,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                Text(
                  chapters.title ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (chapters.url != null && chapters.url!.isNotEmpty)
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          chapters.url!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.accentColor,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: context.accentColor,
                          overlayColor: context.accentColor.withValues(
                            alpha: 0.12,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => chapters.url!.launchUrl,
                        child: const Text('Visit'),
                      ),
                    ],
                  ),
                if (chapters.img != null && chapters.img!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: _ChapterImage(chapters.img),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Material(
        color: context.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        child: Selector<AudioPlayerNotifier, EpisodeBrief?>(
          selector: (_, audio) => audio.episode,
          builder: (_, episode, _) {
            if (episode == null) return const SizedBox.shrink();
            final hasChapters =
                episode.chapterLink != null && episode.chapterLink!.isNotEmpty;
            return Column(
              children: [
                Expanded(
                  child: _showChapter && hasChapters
                      ? FutureBuilder<List<Chapters>?>(
                          future: _getChaptersCached(episode),
                          builder: (context, snapshot) {
                            if (snapshot.hasData) {
                              final data = snapshot.data!;
                              return Scrollbar(
                                child: ListView.builder(
                                  itemCount: data.length,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  itemBuilder: (context, index) {
                                    return _chapterDetailWidget(data[index]);
                                  },
                                ),
                              );
                            }
                            return Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: Platform.isIOS
                                    ? const CupertinoActivityIndicator()
                                    : const CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                              ),
                            );
                          },
                        )
                      : Scrollbar(
                          child: ListView(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            children: <Widget>[
                              if (episode.episodeImage != null &&
                                  episode.episodeImage!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    0,
                                    12,
                                    8,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(10.0),
                                    child: CachedNetworkImage(
                                      width: 100,
                                      fit: BoxFit.fitWidth,
                                      alignment: Alignment.center,
                                      imageUrl: episode.episodeImage!,
                                      placeholderFadeInDuration: Duration.zero,
                                      progressIndicatorBuilder:
                                          (context, url, downloadProgress) =>
                                              Container(
                                                height: 50,
                                                width: 50,
                                                alignment: Alignment.center,
                                                child: SizedBox(
                                                  width: 20,
                                                  height: 2,
                                                  child:
                                                      LinearProgressIndicator(
                                                        value: downloadProgress
                                                            .progress,
                                                      ),
                                                ),
                                              ),
                                      errorWidget: (context, url, error) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                ),
                              ShowNote(episode: episode),
                            ],
                          ),
                        ),
                ),
                Divider(
                  height: 1,
                  thickness: 0.5,
                  color: context.outlineVariant.withValues(alpha: 0.4),
                ),
                SizedBox(
                  height: 56.0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            context.s.homeToprightMenuAbout,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.accentColor,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (hasChapters) ...[
                          const SizedBox(width: 12),
                          Material(
                            borderRadius: BorderRadius.circular(20),
                            clipBehavior: Clip.antiAlias,
                            color: context.surfaceContainerHigh,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () {
                                setState(() {
                                  _showChapter = !_showChapter;
                                });
                              },
                              child: SizedBox(
                                height: 40.0,
                                width: 40.0,
                                child: Icon(
                                  !_showChapter
                                      ? Icons.bookmark_border_outlined
                                      : Icons.chrome_reader_mode_outlined,
                                  size: 20,
                                  color: context.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ChapterImage extends StatefulWidget {
  final String? url;
  const _ChapterImage(this.url);

  @override
  __ChapterImageState createState() => __ChapterImageState();
}

class __ChapterImageState extends State<_ChapterImage> {
  bool _openFullImage = false;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          CachedNetworkImage(
            width: double.infinity,
            height: _openFullImage ? null : 56,
            fit: BoxFit.fitWidth,
            alignment: Alignment.center,
            imageUrl: widget.url!,
            placeholderFadeInDuration: Duration.zero,
            progressIndicatorBuilder: (context, url, downloadProgress) =>
                Container(
                  height: 56,
                  width: double.infinity,
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: 24,
                    height: 2,
                    child: LinearProgressIndicator(
                      value: downloadProgress.progress,
                    ),
                  ),
                ),
            errorWidget: (context, url, error) => const SizedBox.shrink(),
          ),
          if (!_openFullImage)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 28,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.55),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _openFullImage = !_openFullImage),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ControlPanel extends StatefulWidget {
  const ControlPanel({
    this.onExpand,
    this.onClose,
    this.maxHeight,
    this.expandHeight,
    this.isPlayingPage = false,
    super.key,
  });
  final VoidCallback? onExpand;
  final VoidCallback? onClose;
  final double? maxHeight;
  final double? expandHeight;
  final bool isPlayingPage;
  @override
  State<ControlPanel> createState() => _ControlPanelState();
}

class _ControlPanelState extends State<ControlPanel>
    with TickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  late Future<List<double>> _speedListFuture;
  TabController? _tabController;
  int _tabIndex = 0;
  double? _draggingValue;

  Future<List<double>> _getSpeedList() async {
    final storage = KeyValueStorage('speedListKey');
    return await storage.getSpeedList();
  }

  @override
  void initState() {
    super.initState();
    _speedListFuture = _getSpeedList();
    _tabController = TabController(vsync: this, length: 3)
      ..addListener(() {
        if (_tabIndex != _tabController!.index) {
          setState(() => _tabIndex = _tabController!.index);
        }
      });
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _tabController!.dispose();
    super.dispose();
  }

  Widget _buildSliderSection(
    BuildContext context,
    AudioPlayerNotifier audio,
    SliderThemeData sliderThemeData,
  ) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 2, left: 20, right: 20),
          child: SizedBox(
            height: 32,
            child: SliderTheme(
              data: sliderThemeData,
              child: ValueListenableBuilder<PlaybackProgress>(
                valueListenable: audio.progressListenable,
                builder: (_, progress, _) {
                  final value = (_draggingValue ?? progress.sliderValue).clamp(
                    0.0,
                    1.0,
                  );
                  return Slider(
                    value: value,
                    onChangeStart: (val) =>
                        setState(() => _draggingValue = val),
                    onChanged: (val) => setState(() => _draggingValue = val),
                    onChangeEnd: (val) {
                      setState(() => _draggingValue = null);
                      audio.sliderSeek(val);
                    },
                  );
                },
              ),
            ),
          ),
        ),
        SizedBox(
          height: 18.0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Row(
              children: <Widget>[
                ValueListenableBuilder<PlaybackProgress>(
                  valueListenable: audio.progressListenable,
                  builder: (_, progress, _) {
                    final displayMs = _draggingValue != null
                        ? (_draggingValue! * progress.duration).round()
                        : progress.position;
                    return Text(
                      (displayMs ~/ 1000).toTime,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    );
                  },
                ),
                Expanded(
                  child:
                      Selector<
                        AudioPlayerNotifier,
                        Tuple2<AudioProcessingState, String?>
                      >(
                        selector: (_, audio) =>
                            Tuple2(audio.audioState, audio.remoteErrorMessage),
                        builder: (_, status, _) => Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: status.item2 != null
                              ? Text(
                                  status.item2!,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.error,
                                  ),
                                )
                              : Text(
                                  status.item1 ==
                                              AudioProcessingState.buffering ||
                                          status.item1 ==
                                              AudioProcessingState.loading
                                      ? context.s.buffering
                                      : '',
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: context.accentColor,
                                  ),
                                ),
                        ),
                      ),
                ),
                ValueListenableBuilder<PlaybackProgress>(
                  valueListenable: audio.progressListenable,
                  builder: (_, progress, _) => Text(
                    (progress.duration ~/ 1000).toTime,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTransportRow(BuildContext context, AudioPlayerNotifier audio) {
    return SizedBox(
      height: 70,
      child: Selector<AudioPlayerNotifier, bool>(
        selector: (_, audio) => audio.playing,
        builder: (_, playing, _) {
          final skipColor = playing
              ? context.onSurface
              : context.onSurface.withValues(alpha: 0.35);

          return Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: context.onSurface,
                  disabledForegroundColor: context.onSurface.withValues(
                    alpha: 0.35,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: const StadiumBorder(),
                ),
                onPressed: playing ? () => audio.rewind() : null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.fast_rewind_rounded, size: 26, color: skipColor),
                    const SizedBox(width: 4),
                    Selector<AudioPlayerNotifier, int?>(
                      selector: (_, audio) => audio.rewindSeconds,
                      builder: (_, seconds, _) => Text(
                        '${seconds ?? 10}s',
                        style: TextStyle(
                          color: skipColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Material(
                color: context.accentColor,
                shape: const CircleBorder(),
                elevation: 3,
                shadowColor: context.accentColor.withValues(alpha: 0.35),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: playing
                      ? () => audio.pauseAduio()
                      : () => audio.resumeAudio(),
                  child: SizedBox(
                    height: 56,
                    width: 56,
                    child: Icon(
                      playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 34,
                      color: context.onPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: context.onSurface,
                  disabledForegroundColor: context.onSurface.withValues(
                    alpha: 0.35,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  shape: const StadiumBorder(),
                ),
                onPressed: playing ? () => audio.fastForward() : null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Selector<AudioPlayerNotifier, int?>(
                      selector: (_, audio) => audio.fastForwardSeconds,
                      builder: (_, seconds, _) => Text(
                        '${seconds ?? 30}s',
                        style: TextStyle(
                          color: skipColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.fast_forward_rounded,
                      size: 26,
                      color: skipColor,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEpisodeTitle(BuildContext context) {
    final titleStyle = TextStyle(
      fontWeight: FontWeight.w600,
      fontSize: 17,
      color: context.onSurface,
    );
    return SizedBox(
      height: 26,
      child: Selector<AudioPlayerNotifier, String?>(
        selector: (_, audio) => audio.episode?.title,
        builder: (context, rawTitle, _) {
          final title = rawTitle ?? '';
          if (title.isEmpty) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LayoutBuilder(
              builder: (context, size) {
                final tp = TextPainter(
                  text: TextSpan(text: title, style: titleStyle),
                  maxLines: 1,
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout(maxWidth: size.maxWidth);
                if (tp.didExceedMaxLines) {
                  return RepaintBoundary(
                    child: Marquee(
                      text: title,
                      style: titleStyle,
                      scrollAxis: Axis.horizontal,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      blankSpace: 30.0,
                      velocity: 45.0,
                      pauseAfterRound: const Duration(milliseconds: 800),
                      startPadding: 12.0,
                      accelerationDuration: const Duration(milliseconds: 100),
                      accelerationCurve: Curves.linear,
                      decelerationDuration: const Duration(milliseconds: 100),
                      decelerationCurve: Curves.linear,
                    ),
                  );
                }
                return Center(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildBottomBar(
    BuildContext context,
    AudioPlayerNotifier audio, {
    required bool isExpanded,
    required double height,
    required double maxHeight,
    required double expandHeight,
  }) {
    final denominator = math.max(1.0, expandHeight - maxHeight);
    final rawFraction = ((height + 16.0 - maxHeight) / denominator).clamp(
      0.0,
      1.0,
    );
    final tabHorizontalPadding = math.max(0.0, context.width / 2 - 80.0);

    return SafeArea(
      top: false,
      child: SizedBox(
        height: isExpanded ? 52.0 : 48.0,
        child: isExpanded
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 36,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: tabHorizontalPadding,
                      ),
                      child: TabBar(
                        controller: _tabController,
                        dividerColor: Colors.transparent,
                        dividerHeight: 0,
                        indicatorSize: TabBarIndicatorSize.label,
                        labelColor: context.accentColor,
                        unselectedLabelColor: context.onSurfaceVariant,
                        indicator: const BoxDecoration(),
                        tabs: [
                          const SizedBox(
                            height: 24,
                            width: 24,
                            child: Icon(Icons.playlist_play, size: 22),
                          ),
                          SizedBox(
                            height: 24,
                            width: 24,
                            child: Transform.rotate(
                              angle: math.pi * 0.7,
                              child: const Icon(Icons.brightness_2, size: 18),
                            ),
                          ),
                          const SizedBox(
                            height: 24,
                            width: 24,
                            child: Icon(Icons.library_books, size: 18),
                          ),
                        ],
                      ),
                    ),
                  ),
                  CustomPaint(
                    size: const Size(120, 5),
                    painter: TabIndicator(
                      index: _tabIndex,
                      indicatorSize: 10,
                      fraction: rawFraction,
                      accentColor: context.accentColor,
                      color: context.onSurfaceVariant,
                    ),
                  ),
                ],
              )
            : AnimatedBuilder(
                animation: _animation,
                builder: (context, _) {
                  final setSpeed = _animation.value;
                  return Selector<
                    AudioPlayerNotifier,
                    Tuple2<EpisodeBrief?, double?>
                  >(
                    selector: (_, audio) =>
                        Tuple2(audio.episode, audio.currentSpeed),
                    builder: (_, data, _) {
                      final episode = data.item1;
                      final currentSpeed = data.item2 ?? 1.0;

                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            if (setSpeed == 0) ...[
                              Expanded(
                                child: episode == null
                                    ? const SizedBox.shrink()
                                    : Material(
                                        color: Colors.transparent,
                                        borderRadius: BorderRadius.circular(10),
                                        clipBehavior: Clip.antiAlias,
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          onTap: () {
                                            widget.onClose?.call();
                                            if (!widget.isPlayingPage) {
                                              Navigator.push(
                                                context,
                                                FadeRoute(
                                                  page: EpisodeDetail(
                                                    episodeItem: episode,
                                                    heroTag: 'playpanel',
                                                  ),
                                                ),
                                              );
                                            }
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 6,
                                            ),
                                            child: Row(
                                              children: [
                                                SizedBox(
                                                  height: 28.0,
                                                  width: 28.0,
                                                  child: CircleAvatar(
                                                    backgroundImage:
                                                        episode.avatarImage,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    episode.feedTitle ?? '',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: context.onSurface,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 6),
                              Material(
                                color: Colors.transparent,
                                borderRadius: BorderRadius.circular(14),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: widget.onExpand,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    child: Icon(
                                      Icons.keyboard_arrow_up_rounded,
                                      size: 22,
                                      color: context.accentColor,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ] else
                              Expanded(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 4,
                                  ),
                                  scrollDirection: Axis.horizontal,
                                  child: FutureBuilder<List<double>>(
                                    future: _speedListFuture,
                                    initialData: const [],
                                    builder: (context, snapshot) => Row(
                                      children: snapshot.data!.map<Widget>((e) {
                                        final isSelected =
                                            (e - currentSpeed).abs() < 0.005;
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 3,
                                          ),
                                          child: Material(
                                            color: isSelected
                                                ? context.accentColor
                                                : context.surfaceContainerHigh,
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                              onTap: () {
                                                if (setSpeed > 0.5) {
                                                  audio.setSpeed(e);
                                                }
                                              },
                                              child: ConstrainedBox(
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 44,
                                                      minHeight: 34,
                                                    ),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                      ),
                                                  child: Center(
                                                    child: Text(
                                                      _formatSpeed(e),
                                                      style: TextStyle(
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: isSelected
                                                            ? context.onPrimary
                                                            : context.onSurface,
                                                        fontFeatures: const [
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                              ),
                            Material(
                              color: setSpeed > 0
                                  ? context.surfaceContainerHigh
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  if (setSpeed == 0) {
                                    _speedListFuture = _getSpeedList();
                                    _controller.forward();
                                  } else {
                                    _controller.reverse();
                                  }
                                },
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 48,
                                    minHeight: 36,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    child: Center(
                                      child: setSpeed > 0.5
                                          ? Icon(
                                              Icons.close_rounded,
                                              size: 18,
                                              color: context.onSurface,
                                            )
                                          : Text(
                                              _formatSpeed(currentSpeed),
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: context.onSurface,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final sliderThemeData = SliderTheme.of(context).copyWith(
      activeTrackColor: context.accentColor,
      inactiveTrackColor: context.outlineVariant.withValues(alpha: 0.45),
      trackHeight: 4.5,
      trackShape: MyRectangularTrackShape(),
      thumbColor: context.accentColor,
      thumbShape: const RoundSliderThumbShape(
        enabledThumbRadius: 7.0,
        disabledThumbRadius: 6.0,
      ),
      overlayColor: context.accentColor.withValues(alpha: 0.18),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16.0),
    );

    final maxHeight = widget.maxHeight ?? (kMaxPlayerHeight[0] as double);
    final expandHeight =
        widget.expandHeight ?? (context.height - context.paddingTop - 20);
    final collapsedThreshold = maxHeight - 14.0;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final maxExpandInnerHeight = math.max(maxHeight, expandHeight) - 16.0;
    const expandedChromeHeight = 52.0 + 70.0 + 34.0 + 52.0;
    final fullTabHeight = math.max(
      120.0,
      maxExpandInnerHeight - expandedChromeHeight - bottomInset,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        final isExpanded = height > collapsedThreshold;

        return Material(
          color: context.primaryColor,
          surfaceTintColor: Colors.transparent,
          child: Column(
            children: <Widget>[
              _buildSliderSection(context, audio, sliderThemeData),
              if (!isExpanded) const Spacer(),
              _buildTransportRow(context, audio),
              if (!isExpanded) const Spacer(),
              Padding(
                padding: EdgeInsets.symmetric(vertical: isExpanded ? 4 : 0),
                child: _buildEpisodeTitle(context),
              ),
              if (!isExpanded) ...[
                const SizedBox(height: 4),
                const SizedBox(height: 34, child: LastPosition()),
                const Spacer(),
              ] else
                Expanded(
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: SizedBox(
                      height: fullTabHeight,
                      child: ScrollConfiguration(
                        behavior: NoGrowBehavior(),
                        child: TabBarView(
                          controller: _tabController,
                          children: const [
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16.0),
                              child: PlaylistWidget(),
                            ),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16.0),
                              child: SleepMode(),
                            ),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16.0),
                              child: ChaptersWidget(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              _buildBottomBar(
                context,
                audio,
                isExpanded: isExpanded,
                height: height,
                maxHeight: maxHeight,
                expandHeight: expandHeight,
              ),
            ],
          ),
        );
      },
    );
  }
}
