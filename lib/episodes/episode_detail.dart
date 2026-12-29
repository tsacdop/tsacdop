import 'dart:developer' as developer;

import 'package:flutter/material.dart' hide MenuBar;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:tsacdop/episodes/menu_bar.dart';
import 'package:tsacdop/episodes/shownote.dart';
import 'package:tsacdop/util/helpers.dart';

import '../home/audioplayer.dart';
import '../home/resume_playback.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../state/audio_state.dart';
import '../type/episodebrief.dart';
import '../type/play_histroy.dart';
import '../util/extension_helper.dart';
import '../widgets/audiopanel.dart';
import '../widgets/custom_widget.dart';

class EpisodeDetail extends StatefulWidget {
  final EpisodeBrief? episodeItem;
  final String heroTag;
  final bool hide;
  const EpisodeDetail({
    this.episodeItem,
    this.heroTag = '',
    this.hide = false,
    super.key,
  });

  @override
  _EpisodeDetailState createState() => _EpisodeDetailState();
}

class _EpisodeDetailState extends State<EpisodeDetail> {
  final GlobalKey<AudioPanelState> _playerKey = GlobalKey<AudioPanelState>();
  bool _isPlayerExpanded = false;

  /// Show episode title in AppBar once scrolled past header title.
  bool _showTitle = false;
  bool _showMenu = true;
  late Future<PlayHistory> _positionFuture;
  late final ScrollController _controller;

  Future<PlayHistory> _getPosition(EpisodeBrief episode) async {
    final dbHelper = DBHelper();
    return dbHelper.getPosition(episode);
  }

  void _scrollListener() {
    if (!_controller.hasClients) return;
    final direction = _controller.position.userScrollDirection;
    if (direction == ScrollDirection.reverse) {
      if (_showMenu && mounted) {
        setState(() => _showMenu = false);
      }
    } else if (direction == ScrollDirection.forward) {
      if (!_showMenu && mounted) {
        setState(() => _showMenu = true);
      }
    }
    final shouldShowTitle = _controller.offset > 56;
    if (shouldShowTitle != _showTitle && mounted) {
      setState(() => _showTitle = shouldShowTitle);
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = ScrollController()..addListener(_scrollListener);
    _positionFuture = _getPosition(widget.episodeItem!);
  }

  @override
  void didUpdateWidget(covariant EpisodeDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episodeItem?.enclosureUrl !=
        widget.episodeItem?.enclosureUrl) {
      _positionFuture = _getPosition(widget.episodeItem!);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_scrollListener);
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(BuildContext context, int durationSeconds) {
    if (durationSeconds < 60) {
      return '${durationSeconds}s';
    }
    return context.s.minsCount(durationSeconds ~/ 60);
  }

  String _formatSize(int bytes) {
    if (bytes < 1000000) {
      final kb = (bytes / 1000).round();
      return '${kb < 1 ? 1 : kb} KB';
    }
    return '${bytes ~/ 1000000} MB';
  }

  Widget _metaChip({
    required Color backgroundColor,
    required Color foregroundColor,
    required String label,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Text(
        label,
        style: context.textTheme.labelMedium?.copyWith(
          color: foregroundColor,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final episode = widget.episodeItem!;
    final audio = context.read<AudioPlayerNotifier>();
    final headerColor = episode.cardColor(context);
    final isHeaderDark =
        ThemeData.estimateBrightnessForColor(headerColor) == Brightness.dark;
    final headerFg = isHeaderDark ? Colors.white : const Color(0xFF1A1C1E);
    final systemUiOverlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: isHeaderDark ? Brightness.dark : Brightness.light,
      statusBarIconBrightness: isHeaderDark
          ? Brightness.light
          : Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
      systemNavigationBarIconBrightness: context.iconBrightness,
    );
    final bottomViewPadding = MediaQuery.viewPaddingOf(context).bottom;
    final duration = episode.duration ?? 0;
    final enclosureLength = episode.enclosureLength ?? 0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: systemUiOverlayStyle,
      child: PopScope<void>(
        canPop: !_isPlayerExpanded,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _isPlayerExpanded) {
            _playerKey.currentState?.backToMini();
          }
        },
        child: Scaffold(
          backgroundColor: context.background,
          body: SafeArea(
            top: false,
            bottom: false,
            child: Stack(
              children: <Widget>[
                StretchingOverscrollIndicator(
                  axisDirection: AxisDirection.down,
                  child: CustomScrollView(
                    controller: _controller,
                    slivers: <Widget>[
                      SliverAppBar(
                        systemOverlayStyle: systemUiOverlayStyle,
                        backgroundColor: headerColor,
                        foregroundColor: headerFg,
                        iconTheme: IconThemeData(color: headerFg),
                        floating: false,
                        pinned: true,
                        scrolledUnderElevation: 0,
                        elevation: 0,
                        leading: const CustomBackButton(),
                        title: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          child: _showTitle
                              ? Text(
                                  episode.title ?? '',
                                  key: const ValueKey('epTitle'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.titleMedium
                                      ?.copyWith(
                                        color: headerFg,
                                        fontWeight: FontWeight.w600,
                                      ),
                                )
                              : Text(
                                  episode.feedTitle ?? '',
                                  key: const ValueKey('feedTitle'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.textTheme.titleSmall?.copyWith(
                                    color: headerFg.withValues(alpha: 0.78),
                                  ),
                                ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                16,
                                20,
                                8,
                              ),
                              child: Text(
                                episode.title ?? '',
                                textAlign: TextAlign.left,
                                style: context.textTheme.headlineSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      height: 1.25,
                                    ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      s.published(
                                        formateDate(episode.pubDate!),
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: context.accentColor,
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                  if (episode.explicit == 1) ...[
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            context.colorScheme.errorContainer,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        'E',
                                        style: context.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: context
                                                  .colorScheme
                                                  .onErrorContainer,
                                            ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  if (duration > 0)
                                    _metaChip(
                                      backgroundColor:
                                          context.colorScheme.secondaryContainer,
                                      foregroundColor: context
                                          .colorScheme
                                          .onSecondaryContainer,
                                      label: _formatDuration(context, duration),
                                    ),
                                  if (enclosureLength > 0)
                                    _metaChip(
                                      backgroundColor:
                                          context.colorScheme.tertiaryContainer,
                                      foregroundColor: context
                                          .colorScheme
                                          .onTertiaryContainer,
                                      label: _formatSize(enclosureLength),
                                    ),
                                  FutureBuilder<PlayHistory>(
                                    future: _positionFuture,
                                    builder: (context, snapshot) {
                                      if (snapshot.hasError) {
                                        developer.log(
                                          snapshot.error.toString(),
                                        );
                                      }
                                      final seekValue =
                                          snapshot.data?.seekValue ?? 1.0;
                                      final seconds =
                                          snapshot.data?.seconds ?? 0;
                                      if (snapshot.hasData &&
                                          seekValue < 0.9 &&
                                          seconds > 10) {
                                        return OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor:
                                                context.accentColor,
                                            side: BorderSide(
                                              color: context.accentColor,
                                            ),
                                            minimumSize: const Size(0, 32),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 4,
                                            ),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                            shape: const StadiumBorder(),
                                          ),
                                          onPressed: () => audio.episodeLoad(
                                            episode,
                                            startPosition: seconds * 1000,
                                          ),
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
                                              const SizedBox(width: 6),
                                              Text(seconds.toTime),
                                            ],
                                          ),
                                        );
                                      }
                                      return const SizedBox.shrink();
                                    },
                                  ),
                                ],
                              ),
                            ),
                            Divider(
                              height: 1,
                              indent: 20,
                              endIndent: 20,
                              color: context.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ShowNote(episode: episode),
                            Selector<
                              AudioPlayerNotifier,
                              ({
                                bool running,
                                PlayerHeight? height,
                                bool canResume,
                              })
                            >(
                              selector: (_, audio) => (
                                running: audio.playerRunning,
                                height: audio.playerHeight,
                                canResume: audio.canResume,
                              ),
                              builder: (_, data, _) {
                                final playerBarHeight = data.running
                                    ? kMinPlayerHeight[(data.height ??
                                              PlayerHeight.short)
                                          .index] as double
                                    : (data.canResume
                                          ? resumePlaybackHeight(context)
                                          : 0.0);
                                return SizedBox(
                                  height:
                                      56 +
                                      playerBarHeight +
                                      bottomViewPadding +
                                      16,
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Selector<
                  AudioPlayerNotifier,
                  ({bool running, PlayerHeight? height, bool canResume})
                >(
                  selector: (_, audio) => (
                    running: audio.playerRunning,
                    height: audio.playerHeight,
                    canResume: audio.canResume,
                  ),
                  builder: (_, data, _) {
                    final playerBarHeight = data.running
                        ? kMinPlayerHeight[(data.height ?? PlayerHeight.short)
                                  .index]
                              as double
                        : (data.canResume
                              ? resumePlaybackHeight(context)
                              : 0.0);
                    final hasPlayerBar = playerBarHeight > 0;
                    final barBottomInset = hasPlayerBar
                        ? 0.0
                        : bottomViewPadding;
                    final menuHeight = 56.0 + barBottomInset;
                    return Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.only(
                          bottom: hasPlayerBar
                              ? playerBarHeight + bottomViewPadding
                              : 0,
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          curve: Curves.easeOutCubic,
                          height: _showMenu ? menuHeight : 0,
                          clipBehavior: Clip.hardEdge,
                          decoration: const BoxDecoration(),
                          child: OverflowBox(
                            alignment: Alignment.topCenter,
                            minHeight: menuHeight,
                            maxHeight: menuHeight,
                            child: MenuBar(
                              episodeItem: episode,
                              heroTag: widget.heroTag,
                              hide: widget.hide,
                              bottomPadding: barBottomInset,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                Selector<AudioPlayerNotifier, EpisodeBrief?>(
                  selector: (_, audio) => audio.episode,
                  builder: (_, data, _) => PlayerWidget(
                    playerKey: _playerKey,
                    isPlayingPage: data == episode,
                    collapsedBottomPadding: bottomViewPadding,
                    onExpandedChanged: (expanded) {
                      if (mounted && _isPlayerExpanded != expanded) {
                        setState(() => _isPlayerExpanded = expanded);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
