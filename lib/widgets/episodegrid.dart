import 'package:auto_animated/auto_animated.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:focused_menu/focused_menu.dart';
import 'package:focused_menu/modals.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';

import '../episodes/episode_detail.dart';
import '../home/audioplayer.dart';
import '../home/resume_playback.dart';
import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../podcasts/podcast_detail.dart';
import '../state/audio_state.dart';
import '../state/download_state.dart';
import '../type/episodebrief.dart';
import '../type/play_histroy.dart';
import '../type/podcastlocal.dart';
import '../util/extension_helper.dart';
import '../util/open_container.dart';
import '../util/pageroute.dart';
import 'custom_widget.dart';
import 'general_dialog.dart';
import 'image_cache_helper.dart';

enum Layout { three, two, one }

const double _kCardRadius = 14.0;
const BorderRadius _kCardBorderRadius = BorderRadius.all(
  Radius.circular(_kCardRadius),
);

class EpisodeGrid extends StatefulWidget {
  final List<EpisodeBrief>? episodes;
  final bool showFavorite;
  final bool showDownload;
  final bool showNumber;
  final int? episodeCount;
  final Layout? layout;
  final bool? reverse;
  final bool? multiSelect;
  final ValueChanged<List<EpisodeBrief>?>? onSelect;
  final bool openPodcast;
  final List<EpisodeBrief>? selectedList;

  /// Count of animation items.
  final int initNum;

  const EpisodeGrid({
    super.key,
    required this.episodes,
    this.initNum = 12,
    this.showDownload = false,
    this.showFavorite = false,
    this.showNumber = false,
    this.episodeCount = 0,
    this.layout = Layout.three,
    this.reverse,
    this.openPodcast = false,
    this.multiSelect = false,
    this.onSelect,
    this.selectedList,
  });

  @override
  State<EpisodeGrid> createState() => _EpisodeGridState();
}

class _EpisodeGridState extends State<EpisodeGrid> {
  static const _liveOptions = LiveOptions(
    delay: Duration.zero,
    showItemInterval: Duration(milliseconds: 50),
    showItemDuration: Duration(milliseconds: 50),
  );

  final _dbHelper = DBHelper();
  late final ScrollController _scrollController;
  List<int> _menuList = const [];
  bool _tapToOpen = false;
  Map<String, _EpisodeMetadata> _episodeStates = const {};
  List<String> _loadedUrls = const [];

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _loadInitialData();
  }

  @override
  void didUpdateWidget(covariant EpisodeGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    final urls = _extractUrls(widget.episodes);
    if (!_sameUrls(_loadedUrls, urls)) {
      _loadEpisodeStates(urls);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  static List<String> _extractUrls(List<EpisodeBrief>? episodes) {
    if (episodes == null || episodes.isEmpty) return const [];
    return [for (final e in episodes) e.enclosureUrl];
  }

  static bool _sameUrls(List<String> a, List<String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _loadInitialData() async {
    final urls = _extractUrls(widget.episodes);
    _loadedUrls = urls;
    final results = await Future.wait<dynamic>([
      KeyValueStorage(episodePopupMenuKey).getMenu(),
      KeyValueStorage(tapToOpenPopupMenuKey).getBool(defaultValue: false),
      _dbHelper.getEpisodeStates(urls),
    ]);
    if (!mounted) return;
    setState(() {
      _menuList = results[0] as List<int>;
      _tapToOpen = results[1] as bool;
      _episodeStates = results[2] as Map<String, _EpisodeMetadata>;
    });
  }

  Future<void> _loadEpisodeStates(List<String> urls) async {
    _loadedUrls = urls;
    final states = await _dbHelper.getEpisodeStates(urls);
    if (!mounted || !_sameUrls(_loadedUrls, urls)) return;
    setState(() {
      _episodeStates = states;
    });
  }

  @override
  Widget build(BuildContext context) {
    final episodes = widget.episodes ?? const [];
    final layout = widget.layout ?? Layout.three;
    final bgColorCache = <String?, Color>{};
    final cardColorCache = <String?, Color>{};
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(
      1.0,
      1.4,
    );
    final extentFactor = 0.65 + 0.35 * textScale;
    final mainAxisExtent = switch (layout) {
      Layout.three => 132.0 * extentFactor,
      Layout.two => 138.0 * extentFactor,
      Layout.one => 104.0 * extentFactor,
    };

    return SliverPadding(
      padding: const EdgeInsets.only(
        top: 10.0,
        bottom: 5.0,
        left: 10.0,
        right: 10.0,
      ),
      sliver: LiveSliverGrid.options(
        controller: _scrollController,
        options: _liveOptions,
        itemCount: episodes.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: switch (layout) {
            Layout.three => 3,
            Layout.two => 2,
            Layout.one => 1,
          },
          mainAxisExtent: mainAxisExtent,
          mainAxisSpacing: 10.0,
          crossAxisSpacing: 10.0,
        ),
        itemBuilder: (context, index, animation) {
          final episode = episodes[index];
          final primaryColor = episode.primaryColor;
          final c = bgColorCache.putIfAbsent(
            primaryColor,
            () => episode.backgroudColor(context),
          );
          final cardColor = cardColorCache.putIfAbsent(
            primaryColor,
            () => episode.cardColor(context),
          );

          return FadeTransition(
            opacity: Tween<double>(
              begin: index < widget.initNum ? 0 : 1,
              end: 1,
            ).animate(animation),
            child: Selector<
              AudioPlayerNotifier,
              ({bool isPlaying, bool inQueue, bool episodeState})
            >(
              selector: (_, audio) {
                final url = episode.enclosureUrl;
                final inQueue =
                    audio.playlists.isNotEmpty &&
                    audio.queue.episodes.any((e) => e?.enclosureUrl == url);
                return (
                  isPlaying:
                      audio.episode?.enclosureUrl == url && audio.playerRunning,
                  inQueue: inQueue,
                  episodeState: audio.episodeState,
                );
              },
              builder: (_, data, _) => _EpisodeGridItem(
                key: ValueKey(episode.enclosureUrl),
                episode: episode,
                index: index,
                dbHelper: _dbHelper,
                layout: layout,
                showFavorite: widget.showFavorite,
                showDownload: widget.showDownload,
                showNumber: widget.showNumber,
                episodeCount: widget.episodeCount,
                reverse: widget.reverse,
                openPodcast: widget.openPodcast,
                multiSelect: widget.multiSelect ?? false,
                selectedList: widget.selectedList,
                onSelect: widget.onSelect,
                color: c,
                cardColor: cardColor,
                menuList: _menuList,
                tapToOpen: _tapToOpen,
                isPlaying: data.isPlaying,
                inQueue: data.inQueue,
                episodeState: data.episodeState,
                preloadedMeta: _episodeStates[episode.enclosureUrl],
              ),
            ),
          );
        },
      ),
    );
  }
}

typedef _EpisodeMetadata = ({int listened, bool liked, bool downloaded});

class _EpisodeGridItem extends StatefulWidget {
  const _EpisodeGridItem({
    super.key,
    required this.episode,
    required this.index,
    required this.dbHelper,
    required this.layout,
    required this.showFavorite,
    required this.showDownload,
    required this.showNumber,
    required this.episodeCount,
    required this.reverse,
    required this.openPodcast,
    required this.multiSelect,
    required this.selectedList,
    required this.onSelect,
    required this.color,
    required this.cardColor,
    required this.menuList,
    required this.tapToOpen,
    required this.isPlaying,
    required this.inQueue,
    required this.episodeState,
    required this.preloadedMeta,
  });

  final EpisodeBrief episode;
  final int index;
  final DBHelper dbHelper;
  final Layout? layout;
  final bool showFavorite;
  final bool showDownload;
  final bool showNumber;
  final int? episodeCount;
  final bool? reverse;
  final bool openPodcast;
  final bool multiSelect;
  final List<EpisodeBrief>? selectedList;
  final ValueChanged<List<EpisodeBrief>?>? onSelect;
  final Color color;
  final Color cardColor;
  final List<int> menuList;
  final bool tapToOpen;
  final bool isPlaying;
  final bool inQueue;
  final bool episodeState;
  final _EpisodeMetadata? preloadedMeta;

  @override
  State<_EpisodeGridItem> createState() => _EpisodeGridItemState();
}

class _EpisodeGridItemState extends State<_EpisodeGridItem> {
  static const _EpisodeMetadata _initialMetadata = (
    listened: 0,
    liked: false,
    downloaded: false,
  );

  _EpisodeMetadata? _overrideMeta;

  @override
  void didUpdateWidget(covariant _EpisodeGridItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episode.enclosureUrl != widget.episode.enclosureUrl) {
      _overrideMeta = null;
    } else if (oldWidget.episodeState != widget.episodeState) {
      _refreshSingleMeta(widget.episode);
    } else if (oldWidget.preloadedMeta != widget.preloadedMeta &&
        widget.preloadedMeta != null) {
      _overrideMeta = null;
    }
  }

  Future<void> _refreshSingleMeta(EpisodeBrief episode) async {
    final url = episode.enclosureUrl;
    final states = await widget.dbHelper.getEpisodeStates([url]);
    if (!mounted || widget.episode.enclosureUrl != url) return;
    setState(() {
      _overrideMeta = states[url] ?? _initialMetadata;
    });
  }

  Future<void> _markListened(EpisodeBrief episode) async {
    final history = PlayHistory(episode.title, episode.enclosureUrl, 0, 1);
    await widget.dbHelper.saveHistory(history);
  }

  Future<void> _markNotListened(String url) async {
    await widget.dbHelper.markNotListened(url);
  }

  Future<void> _saveLiked(String url) async {
    await widget.dbHelper.setLiked(url);
  }

  Future<void> _setUnliked(String url) async {
    await widget.dbHelper.setUniked(url);
  }

  Future<void> _requestDownload(
    BuildContext context, {
    required EpisodeBrief episode,
  }) async {
    final downloadState = context.read<DownloadState>();
    final startMsg = context.s.downloadStart;
    final downloadUsingData = await KeyValueStorage(downloadUsingDataKey)
        .getBool(defaultValue: true, reverse: true);
    final result = await Connectivity().checkConnectivity();
    final usingData = result.contains(ConnectivityResult.mobile);
    var dataConfirm = true;
    if (downloadUsingData && usingData) {
      if (!context.mounted) return;
      dataConfirm = await _useDataConfirm(context);
    }
    if (dataConfirm) {
      downloadState.startTask(episode);
      Fluttertoast.showToast(msg: startMsg, gravity: ToastGravity.BOTTOM);
    }
  }

  Future<bool> _useDataConfirm(BuildContext context) async {
    var ifUseData = false;
    final s = context.s;
    await generalDialog(
      context,
      title: Text(s.cellularConfirm),
      content: Text(s.cellularConfirmDes),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: Text(
            s.cancel,
            style: TextStyle(color: context.onSurfaceVariant),
          ),
        ),
        TextButton(
          onPressed: () {
            ifUseData = true;
            Navigator.of(context).pop();
          },
          child: Text(s.confirm, style: TextStyle(color: context.accentColor)),
        ),
      ],
    );
    return ifUseData;
  }

  Future<PodcastLocal?> _getPodcast(String url) async {
    return widget.dbHelper.getPodcastWithUrl(url);
  }

  double _avatarSizeForLayout(BuildContext context) {
    return switch (widget.layout) {
      Layout.one => (context.width / 8).clamp(44.0, 56.0),
      Layout.two => (context.width / 14).clamp(26.0, 34.0),
      _ => (context.width / 16).clamp(24.0, 30.0),
    };
  }

  String _formatMetadata(EpisodeBrief episode) {
    final parts = <String>[];
    final duration = episode.duration ?? 0;
    if (duration >= 60) {
      parts.add(duration.toTime);
    }
    final length = episode.enclosureLength ?? 0;
    if (length > 0) {
      final mb = length ~/ 1000000;
      parts.add(mb > 0 ? '$mb MB' : '<1 MB');
    }
    return parts.join(' · ');
  }

  /// Episode title widget.
  Widget _title(BuildContext context, EpisodeBrief episode) {
    final layout = widget.layout ?? Layout.three;
    final baseStyle = context.textTheme.bodyMedium ?? const TextStyle();
    return Align(
      alignment: layout == Layout.one
          ? Alignment.centerLeft
          : Alignment.topLeft,
      child: Text(
        episode.title ?? '',
        maxLines: switch (layout) {
          Layout.one => 2,
          Layout.three => 3,
          Layout.two => 3,
        },
        overflow: TextOverflow.ellipsis,
        style: baseStyle.copyWith(
          fontSize: layout == Layout.three ? 12.5 : 13.5,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: context.onSurface,
        ),
      ),
    );
  }

  /// Circle avatar widget.
  Widget _circleImage(
    BuildContext context, {
    required EpisodeBrief episode,
    required Color color,
    required bool boo,
    double? radius,
  }) {
    final size = radius ?? _avatarSizeForLayout(context);
    final canOpenPodcast = widget.openPodcast && !widget.multiSelect;
    return Material(
      type: MaterialType.transparency,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: canOpenPodcast
            ? () async {
                final podcast = await _getPodcast(episode.enclosureUrl);
                if (!context.mounted) return;
                Navigator.push(
                  context,
                  SlideLeftRoute(page: PodcastDetail(podcastLocal: podcast)),
                );
              }
            : null,
        child: SizedBox(
          height: size,
          width: size,
          child: boo
              ? const SizedBox.shrink()
              : CircleAvatar(
                  backgroundColor: color.withValues(alpha: 0.4),
                  backgroundImage: resizedEpisodeAvatar(episode, size, context),
                ),
        ),
      ),
    );
  }

  Widget _downloadIndicater(
    BuildContext context, {
    required bool isDownloaded,
  }) {
    if (!(widget.showDownload || widget.layout != Layout.three) ||
        !isDownloaded) {
      return const SizedBox.shrink();
    }
    return Container(
      height: 18,
      width: 18,
      alignment: Alignment.center,
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.accentColor,
        shape: BoxShape.circle,
      ),
      child: CustomPaint(
        size: const Size(12, 12),
        painter: DownloadPainter(
          stroke: 1.3,
          color: context.accentColor,
          fraction: 1,
          progressColor: context.onPrimary,
          progress: 1,
        ),
      ),
    );
  }

  /// New indicator widget.
  Widget _isNewIndicator(BuildContext context, EpisodeBrief episode) {
    if (episode.isNew != 1) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: context.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'NEW',
        maxLines: 1,
        overflow: TextOverflow.clip,
        style: TextStyle(
          color: context.colorScheme.onErrorContainer,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
          height: 1.1,
        ),
      ),
    );
  }

  /// Count indicator widget.
  Widget _numberIndicater(
    BuildContext context, {
    required int index,
    required Color color,
  }) {
    if (!widget.showNumber) return const SizedBox.shrink();
    final number = (widget.reverse ?? false)
        ? (index + 1).toString()
        : ((widget.episodeCount ?? 0) - index).toString();
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        number,
        maxLines: 1,
        style: GoogleFonts.teko(
          textStyle: TextStyle(fontSize: 16, height: 1.0, color: color),
        ),
      ),
    );
  }

  /// Pubdate widget.
  Widget _pubDate(
    BuildContext context, {
    required EpisodeBrief episode,
    required Color color,
  }) => Text(
    episode.pubDate!.toDate(context),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: (context.textTheme.labelSmall ?? const TextStyle()).copyWith(
      height: 1.2,
      fontSize: 11,
      color: color,
    ),
  );

  Widget _selectedBadge(BuildContext context) => Container(
    height: 20,
    width: 20,
    decoration: BoxDecoration(
      color: context.accentColor,
      shape: BoxShape.circle,
    ),
    child: Icon(Icons.check, size: 14, color: context.onPrimary),
  );

  Widget _episodeCard(
    BuildContext context, {
    required bool isLiked,
    required bool isDownloaded,
    required int isListened,
    required bool boo,
    required bool isSelected,
  }) {
    final episode = widget.episode;
    final layout = widget.layout ?? Layout.three;
    final color = widget.color;
    if (layout == Layout.one) {
      return _layoutOneCard(
        context,
        color: color,
        isLiked: isLiked,
        isListened: isListened,
        isDownloaded: isDownloaded,
        boo: boo,
        isSelected: isSelected,
      );
    }

    final metadataText = layout != Layout.three ? _formatMetadata(episode) : '';
    final metaStyle = (context.textTheme.labelSmall ?? const TextStyle())
        .copyWith(fontSize: 11, height: 1.2, color: context.onSurfaceVariant);

    return Stack(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            layout == Layout.three ? 8.0 : 10.0,
            layout == Layout.three ? 8.0 : 10.0,
            layout == Layout.three ? 8.0 : 10.0,
            isListened > 0 ? 10.0 : 8.0,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  _circleImage(
                    context,
                    episode: episode,
                    color: color,
                    boo: boo,
                  ),
                  const Spacer(),
                  _isNewIndicator(context, episode),
                  _downloadIndicater(context, isDownloaded: isDownloaded),
                  _numberIndicater(context, index: widget.index, color: color),
                  if (widget.multiSelect && isSelected) ...[
                    const SizedBox(width: 4),
                    _selectedBadge(context),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Expanded(child: _title(context, episode)),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: _pubDate(context, episode: episode, color: color),
                  ),
                  if (metadataText.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          metadataText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: metaStyle,
                        ),
                      ),
                    ),
                  ],
                  if ((widget.showFavorite || layout != Layout.three) &&
                      isLiked) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.favorite,
                      color: context.colorScheme.error,
                      size: 13,
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        if (isListened > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(height: 3.5, color: context.accentColor),
          ),
      ],
    );
  }

  Widget _layoutOneCard(
    BuildContext context, {
    required Color color,
    required bool isLiked,
    required bool isDownloaded,
    required int isListened,
    required bool boo,
    required bool isSelected,
  }) {
    final episode = widget.episode;
    final metadataText = _formatMetadata(episode);
    final metaStyle = (context.textTheme.labelSmall ?? const TextStyle())
        .copyWith(fontSize: 11.5, height: 1.2, color: context.onSurfaceVariant);

    return Stack(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            12.0,
            8.0,
            12.0,
            isListened > 0 ? 10.0 : 8.0,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _circleImage(
                context,
                episode: episode,
                color: color,
                boo: boo,
                radius: _avatarSizeForLayout(context),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            episode.feedTitle ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                (context.textTheme.labelMedium ??
                                        const TextStyle())
                                    .copyWith(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      height: 1.2,
                                      color: color,
                                    ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _isNewIndicator(context, episode),
                        _downloadIndicater(context, isDownloaded: isDownloaded),
                        _numberIndicater(
                          context,
                          index: widget.index,
                          color: color,
                        ),
                        if (widget.multiSelect && isSelected) ...[
                          const SizedBox(width: 6),
                          _selectedBadge(context),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Expanded(child: _title(context, episode)),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        if (metadataText.isNotEmpty)
                          Flexible(
                            child: Text(
                              metadataText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: metaStyle,
                            ),
                          ),
                        if (isLiked) ...[
                          if (metadataText.isNotEmpty) const SizedBox(width: 6),
                          Icon(
                            Icons.favorite,
                            color: context.colorScheme.error,
                            size: 13,
                          ),
                        ],
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _pubDate(
                              context,
                              episode: episode,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (isListened > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(height: 3.5, color: context.accentColor),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final s = context.s;
    final episode = widget.episode;
    final menuList = widget.menuList;

    final meta = _overrideMeta ?? widget.preloadedMeta ?? _initialMetadata;
    final isListened = meta.listened;
    final isLiked = meta.liked;
    final isDownloaded = meta.downloaded;
    final isSelected = widget.selectedList?.contains(episode) ?? false;
    final menuBg = context.surfaceContainerHigh;

    return OpenContainerWrapper(
      avatarSize: _avatarSizeForLayout(context),
      flightStartOffset: switch (widget.layout ?? Layout.three) {
        Layout.three => const Offset(8, 8),
        Layout.two => const Offset(10, 10),
        Layout.one => null,
      },
      episode: episode,
      cardColor: widget.cardColor,
      tappable: false,
      closedBuilder: (context, action, boo) {
        if (widget.multiSelect) {
          final surfaceColor = isSelected
              ? Color.alphaBlend(
                  context.accentColor.withValues(alpha: 0.12),
                  widget.cardColor,
                )
              : widget.cardColor;
          return Material(
            color: surfaceColor,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: _kCardBorderRadius,
              side: BorderSide(
                color: isSelected
                    ? context.accentColor
                    : context.outlineVariant.withValues(alpha: 0.5),
                width: isSelected ? 2.0 : 1.0,
              ),
            ),
            child: InkWell(
              borderRadius: _kCardBorderRadius,
              onTap: () {
                final next = List<EpisodeBrief>.from(
                  widget.selectedList ?? const [],
                );
                if (!next.contains(episode)) {
                  next.add(episode);
                } else {
                  next.remove(episode);
                }
                widget.onSelect?.call(next);
              },
              child: _episodeCard(
                context,
                isLiked: isLiked,
                isDownloaded: isDownloaded,
                isListened: isListened,
                boo: boo,
                isSelected: isSelected,
              ),
            ),
          );
        }

        return Material(
          color: widget.cardColor,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: _kCardBorderRadius,
            side: BorderSide(
              color: widget.color.withValues(alpha: 0.16),
              width: 1.0,
            ),
          ),
          child: FocusedMenuHolder(
            blurSize: 0.0,
            menuItemExtent: 45,
            menuBoxDecoration: BoxDecoration(
              color: menuBg,
              borderRadius: _kCardBorderRadius,
            ),
            duration: const Duration(milliseconds: 100),
            tapMode: widget.tapToOpen ? TapMode.onTap : TapMode.onLongPress,
            animateMenuItems: false,
            blurBackgroundColor: Colors.black45,
            bottomOffsetHeight: 10,
            menuOffset: 6,
            menuItems: <FocusedMenuItem>[
              FocusedMenuItem(
                backgroundColor: menuBg,
                title: Text(
                  !widget.isPlaying ? s.play : s.playing,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.onSurface),
                ),
                trailingIcon: Icon(
                  LineIcons.playCircle,
                  color: context.accentColor,
                  size: 20,
                ),
                onPressed: () {
                  if (!widget.isPlaying) {
                    audio.episodeLoad(episode);
                  }
                },
              ),
              if (menuList.contains(1))
                FocusedMenuItem(
                  backgroundColor: menuBg,
                  title: Text(
                    widget.inQueue ? s.remove : s.later,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.onSurface),
                  ),
                  trailingIcon: Icon(
                    LineIcons.clock,
                    color: context.secondary,
                    size: 20,
                  ),
                  onPressed: () {
                    if (!widget.inQueue) {
                      audio.addToPlaylist(episode);
                      Fluttertoast.showToast(
                        msg: s.toastAddPlaylist,
                        gravity: ToastGravity.BOTTOM,
                      );
                    } else {
                      audio.delFromPlaylist(episode);
                      Fluttertoast.showToast(
                        msg: s.toastRemovePlaylist,
                        gravity: ToastGravity.BOTTOM,
                      );
                    }
                  },
                ),
              if (menuList.contains(2))
                FocusedMenuItem(
                  backgroundColor: menuBg,
                  title: Text(
                    isLiked ? s.unlike : s.like,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.onSurface),
                  ),
                  trailingIcon: Icon(
                    LineIcons.heart,
                    color: context.colorScheme.error,
                    size: 20,
                  ),
                  onPressed: () async {
                    if (isLiked) {
                      await _setUnliked(episode.enclosureUrl);
                      audio.setEpisodeState = true;
                      Fluttertoast.showToast(
                        msg: s.unliked,
                        gravity: ToastGravity.BOTTOM,
                      );
                    } else {
                      await _saveLiked(episode.enclosureUrl);
                      audio.setEpisodeState = true;
                      Fluttertoast.showToast(
                        msg: s.liked,
                        gravity: ToastGravity.BOTTOM,
                      );
                    }
                  },
                ),
              if (menuList.contains(3))
                FocusedMenuItem(
                  backgroundColor: menuBg,
                  title: Text(
                    isListened > 0 ? s.markNotListened : s.markListened,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isListened > 0
                          ? context.onSurfaceVariant
                          : context.onSurface,
                    ),
                  ),
                  trailingIcon: SizedBox(
                    width: 20,
                    height: 20,
                    child: CustomPaint(
                      painter: ListenedAllPainter(
                        context.accentColor,
                        stroke: 1.5,
                      ),
                    ),
                  ),
                  onPressed: () async {
                    if (isListened < 1) {
                      await _markListened(episode);
                      audio.setEpisodeState = true;
                      Fluttertoast.showToast(
                        msg: s.markListened,
                        gravity: ToastGravity.BOTTOM,
                      );
                    } else {
                      await _markNotListened(episode.enclosureUrl);
                      audio.setEpisodeState = true;
                      Fluttertoast.showToast(
                        msg: s.markNotListened,
                        gravity: ToastGravity.BOTTOM,
                      );
                    }
                  },
                ),
              if (menuList.contains(4))
                FocusedMenuItem(
                  backgroundColor: menuBg,
                  title: Text(
                    isDownloaded ? s.downloaded : s.download,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: isDownloaded
                          ? context.onSurfaceVariant
                          : context.onSurface,
                    ),
                  ),
                  trailingIcon: Icon(
                    LineIcons.download,
                    color: context.tertiary,
                    size: 20,
                  ),
                  onPressed: () async {
                    if (!isDownloaded) {
                      await _requestDownload(context, episode: episode);
                    }
                  },
                ),
              if (menuList.contains(5))
                FocusedMenuItem(
                  backgroundColor: menuBg,
                  title: Text(
                    s.playNext,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.onSurface),
                  ),
                  trailingIcon: Icon(
                    LineIcons.lightningBolt,
                    color: context.secondary,
                    size: 20,
                  ),
                  onPressed: () {
                    audio.moveToTop(episode);
                    Fluttertoast.showToast(
                      msg: s.playNextDes,
                      gravity: ToastGravity.BOTTOM,
                    );
                  },
                ),
            ],
            onPressed: action,
            child: InkWell(
              borderRadius: _kCardBorderRadius,
              onTap: widget.tapToOpen ? null : action,
              child: _episodeCard(
                context,
                isLiked: isLiked,
                isListened: isListened,
                isDownloaded: isDownloaded,
                boo: boo,
                isSelected: false,
              ),
            ),
          ),
        );
      },
    );
  }
}

class OpenContainerWrapper extends StatelessWidget {
  const OpenContainerWrapper({
    super.key,
    this.closedBuilder,
    this.episode,
    this.playerRunning,
    this.avatarSize,
    this.flightStartOffset,
    this.cardColor,
    this.tappable = true,
  });

  final OpenContainerBuilder? closedBuilder;
  final EpisodeBrief? episode;
  final bool? playerRunning;
  final double? avatarSize;
  final Offset? flightStartOffset;
  final Color? cardColor;
  final bool tappable;

  @override
  Widget build(BuildContext context) {
    final resolvedCardColor = cardColor ?? context.primaryColor;
    return Selector<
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
            ? kMinPlayerHeight[(data.height ?? PlayerHeight.short).index]
                  as double
            : (data.canResume ? resumePlaybackHeight(context) : 0.0);
        return OpenContainer(
          playerRunning: playerBarHeight > 0,
          playerHeight: playerBarHeight,
          flightWidget: CircleAvatar(
            backgroundImage: resizedEpisodeAvatar(
              episode!,
              avatarSize ?? 32,
              context,
            ),
          ),
          flightWidgetSize: avatarSize,
          flightStartOffset: flightStartOffset,
          transitionDuration: const Duration(milliseconds: 400),
          beginColor: resolvedCardColor,
          endColor: context.background,
          closedColor: Colors.transparent,
          openColor: context.background,
          openElevation: 0,
          closedElevation: 0,
          openShape: const RoundedRectangleBorder(
            borderRadius: _kCardBorderRadius,
          ),
          closedShape: const RoundedRectangleBorder(
            borderRadius: _kCardBorderRadius,
          ),
          transitionType: ContainerTransitionType.fadeThrough,
          openBuilder: (context, _, boo) {
            return EpisodeDetail(episodeItem: episode, hide: boo);
          },
          tappable: tappable,
          closedBuilder: closedBuilder!,
        );
      },
    );
  }
}
