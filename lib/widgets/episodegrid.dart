import 'package:auto_animated/auto_animated.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:focused_menu/focused_menu.dart';
import 'package:focused_menu/modals.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';
import 'package:tuple/tuple.dart';

import '../episodes/episode_detail.dart';
import '../home/audioplayer.dart';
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
    final episodes = widget.episodes!;
    final layout = widget.layout;
    final bgColorCache = <String?, Color>{};
    final cardColorCache = <String?, Color>{};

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
          childAspectRatio: layout == Layout.three
              ? 1
              : layout == Layout.two
              ? 1.5
              : 4,
          crossAxisCount: layout == Layout.three
              ? 3
              : layout == Layout.two
              ? 2
              : 1,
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
                final inQueue = audio.playlists.isNotEmpty &&
                    audio.queue.episodes.any((e) => e?.enclosureUrl == url);
                return (
                  isPlaying: audio.episode?.enclosureUrl == url &&
                      audio.playerRunning,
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
                multiSelect: widget.multiSelect!,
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
    final downloadUsingData = await KeyValueStorage(downloadUsingDataKey)
        .getBool(defaultValue: true, reverse: true);
    final result = await Connectivity().checkConnectivity();
    final usingData = result.contains(ConnectivityResult.mobile);
    var dataConfirm = true;
    if (downloadUsingData && usingData) {
      dataConfirm = await _useDataConfirm(context);
    }
    if (dataConfirm) {
      context.read<DownloadState>().startTask(episode);
      Fluttertoast.showToast(
        msg: context.s.downloadStart,
        gravity: ToastGravity.BOTTOM,
      );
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
          child: Text(s.cancel, style: TextStyle(color: Colors.grey[600])),
        ),
        TextButton(
          onPressed: () {
            ifUseData = true;
            Navigator.of(context).pop();
          },
          child: Text(s.confirm, style: TextStyle(color: Colors.red)),
        ),
      ],
    );
    return ifUseData;
  }

  Future<PodcastLocal?> _getPodcast(String url) async {
    return widget.dbHelper.getPodcastWithUrl(url);
  }

  /// Episode title widget.
  Widget _title(EpisodeBrief episode) => Container(
    alignment:
        widget.layout == Layout.one ? Alignment.centerLeft : Alignment.topLeft,
    padding: EdgeInsets.only(top: 2.0),
    child: Text(
      episode.title!,
      maxLines: widget.layout == Layout.one
          ? 1
          : widget.layout == Layout.three
          ? 3
          : 4,
      overflow: widget.layout == Layout.one || widget.layout == Layout.three
          ? TextOverflow.ellipsis
          : TextOverflow.fade,
    ),
  );

  /// Circle avatar widget.
  Widget _circleImage(
    BuildContext context, {
    required EpisodeBrief episode,
    required Color color,
    required bool boo,
    double? radius,
  }) {
    final size = radius ?? context.width / 16;
    return InkWell(
      onTap: () async {
        if (widget.openPodcast) {
          final podcast = await _getPodcast(episode.enclosureUrl);
          if (!context.mounted) return;
          Navigator.push(
            context,
            SlideLeftRoute(page: PodcastDetail(podcastLocal: podcast)),
          );
        }
      },
      child: SizedBox(
        height: size,
        width: size,
        child: boo
            ? Center()
            : CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.5),
                backgroundImage: resizedEpisodeAvatar(episode, size, context),
              ),
      ),
    );
  }

  Widget _downloadIndicater(
    BuildContext context, {
    required bool isDownloaded,
  }) => widget.showDownload || widget.layout != Layout.three
      ? isDownloaded
            ? Container(
                height: 20,
                width: 20,
                alignment: Alignment.center,
                margin: EdgeInsets.symmetric(horizontal: 5),
                padding: EdgeInsets.fromLTRB(2, 2, 2, 3),
                decoration: BoxDecoration(
                  color: context.accentColor,
                  shape: BoxShape.circle,
                ),
                child: CustomPaint(
                  size: Size(12, 12),
                  painter: DownloadPainter(
                    stroke: 1.0,
                    color: context.accentColor,
                    fraction: 1,
                    progressColor: Colors.white,
                    progress: 1,
                  ),
                ),
              )
            : Center()
      : Center();

  /// New indicator widget.
  Widget _isNewIndicator(EpisodeBrief episode) => episode.isNew == 1
      ? Container(
          padding: EdgeInsets.symmetric(horizontal: 2),
          child: Text(
            'New',
            style: TextStyle(color: Colors.red, fontStyle: FontStyle.italic),
          ),
        )
      : Center();

  /// Count indicator widget.
  Widget _numberIndicater(
    BuildContext context, {
    required int index,
    required Color color,
  }) => widget.showNumber
      ? Container(
          alignment: Alignment.topRight,
          child: Text(
            widget.reverse!
                ? (index + 1).toString()
                : (widget.episodeCount! - index).toString(),
            style: GoogleFonts.teko(
              textStyle: TextStyle(fontSize: context.width / 24, color: color),
            ),
          ),
        )
      : Center();

  /// Pubdate widget
  Widget _pubDate(
    BuildContext context, {
    required EpisodeBrief episode,
    required Color color,
  }) => Text(
    episode.pubDate!.toDate(context),
    overflow: TextOverflow.visible,
    textAlign: TextAlign.center,
    style: TextStyle(
      height: 1,
      fontSize: context.width / 35,
      color: color,
      fontStyle: FontStyle.italic,
    ),
  );

  Widget _episodeCard(
    BuildContext context, {
    required bool isLiked,
    required bool isDownloaded,
    Color? cardColor,
    required int isListened,
    required bool boo,
  }) {
    final width = context.width;
    final episode = widget.episode;
    final layout = widget.layout;
    final color = widget.color;
    if (layout == Layout.one) {
      return _layoutOneCard(
        context,
        color: color,
        isLiked: isLiked,
        cardColor: cardColor,
        isListened: isListened,
        isDownloaded: isDownloaded,
        boo: boo,
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(15.0),
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        alignment: AlignmentDirectional.bottomCenter,
        children: [
          if (isListened > 0) Container(height: 4, color: context.accentColor),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Expanded(
                  flex: layout == Layout.one ? 1 : 2,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      layout != Layout.one
                          ? _circleImage(
                              context,
                              episode: episode,
                              color: color,
                              boo: boo,
                            )
                          : _pubDate(context, episode: episode, color: color),
                      Spacer(),
                      _isNewIndicator(episode),
                      _downloadIndicater(context, isDownloaded: isDownloaded),
                      _numberIndicater(
                        context,
                        index: widget.index,
                        color: color,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: layout == Layout.one ? 3 : 5,
                  child: layout != Layout.one
                      ? _title(episode)
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            _circleImage(
                              context,
                              episode: episode,
                              color: color,
                              boo: boo,
                            ),
                            SizedBox(width: 5),
                            Expanded(child: _title(episode)),
                          ],
                        ),
                ),
                Expanded(
                  flex: 1,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: <Widget>[
                      if (layout != Layout.one)
                        _pubDate(context, episode: episode, color: color),
                      Spacer(),
                      if (layout != Layout.three && episode.duration != 0)
                        Align(
                          alignment: Alignment.center,
                          child: Text(
                            episode.duration!.toTime,
                            style: TextStyle(fontSize: width / 35),
                          ),
                        ),
                      if (episode.duration != 0 &&
                          episode.enclosureLength != null &&
                          episode.enclosureLength != 0 &&
                          layout != Layout.three)
                        Text('|', style: TextStyle(fontSize: width / 35)),
                      if (layout != Layout.three &&
                          episode.enclosureLength != null &&
                          episode.enclosureLength != 0)
                        Align(
                          alignment: Alignment.center,
                          child: Text(
                            '${episode.enclosureLength! ~/ 1000000}MB',
                            style: TextStyle(fontSize: width / 35),
                          ),
                        ),
                      Padding(padding: EdgeInsets.all(1)),
                      if ((widget.showFavorite || layout != Layout.three) &&
                          isLiked)
                        Icon(
                          Icons.favorite,
                          color: Colors.red,
                          size: width / 35,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _layoutOneCard(
    BuildContext context, {
    required Color color,
    required bool isLiked,
    required bool isDownloaded,
    Color? cardColor,
    required int isListened,
    required bool boo,
  }) {
    final width = context.width;
    final episode = widget.episode;
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(15.0),
      ),
      clipBehavior: Clip.hardEdge,
      child: Stack(
        alignment: AlignmentDirectional.bottomCenter,
        children: [
          if (isListened > 0) Container(height: 4, color: context.accentColor),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 1,
                  child: Center(
                    child: _circleImage(
                      context,
                      episode: episode,
                      color: color,
                      boo: boo,
                      radius: context.width / 8,
                    ),
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 1,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.start,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                episode.feedTitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: color,
                                ),
                              ),
                            ),
                            _isNewIndicator(episode),
                            _downloadIndicater(
                              context,
                              isDownloaded: isDownloaded,
                            ),
                            _numberIndicater(
                              context,
                              index: widget.index,
                              color: color,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: _title(episode),
                        ),
                      ),
                      Expanded(
                        flex: 1,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: <Widget>[
                            if (episode.duration != 0)
                              Align(
                                alignment: Alignment.center,
                                child: Text(
                                  episode.duration!.toTime,
                                  style: TextStyle(fontSize: width / 35),
                                ),
                              ),
                            if (episode.duration != 0 &&
                                episode.enclosureLength != null &&
                                episode.enclosureLength != 0 &&
                                widget.layout != Layout.three)
                              Text('|', style: TextStyle(fontSize: width / 35)),
                            if (episode.enclosureLength != null &&
                                episode.enclosureLength != 0)
                              Align(
                                alignment: Alignment.center,
                                child: Text(
                                  '${episode.enclosureLength! ~/ 1000000}MB',
                                  style: TextStyle(fontSize: width / 35),
                                ),
                              ),
                            SizedBox(width: 4),
                            if (isLiked)
                              Icon(
                                Icons.favorite,
                                color: Colors.red,
                                size: width / 35,
                              ),
                            Spacer(),
                            _pubDate(context, episode: episode, color: color),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 8),
              ],
            ),
          ),
        ],
      ),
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

    return OpenContainerWrapper(
      avatarSize:
          widget.layout == Layout.one ? context.width / 8 : context.width / 16,
      episode: episode,
      closedBuilder: (context, action, boo) => Container(
        alignment: Alignment.center,
        child: widget.multiSelect
            ? Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () {
                    final selectedList = widget.selectedList!;
                    if (!selectedList.contains(episode)) {
                      selectedList.add(episode);
                    } else {
                      selectedList.remove(episode);
                    }
                    widget.onSelect!(selectedList);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15.0),
                      color: widget.cardColor,
                      border: Border.all(
                        color: widget.selectedList!.contains(episode)
                            ? context.accentColor
                            : context.brightness == Brightness.light
                            ? context.primaryColor
                            : context.background,
                        width: 1.0,
                      ),
                    ),
                    child: _episodeCard(
                      context,
                      isLiked: isLiked,
                      isDownloaded: isDownloaded,
                      isListened: isListened,
                      boo: boo,
                    ),
                  ),
                ),
              )
            : Container(
                decoration: BoxDecoration(
                  color: widget.cardColor,
                  borderRadius: BorderRadius.circular(20.0),
                  border: Border.all(
                    color: context.brightness == Brightness.light
                        ? context.primaryColor
                        : context.background,
                    width: 1.0,
                  ),
                ),
                child: FocusedMenuHolder(
                  blurSize: 0.0,
                  menuItemExtent: 45,
                  menuBoxDecoration: BoxDecoration(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(20.0),
                  ),
                  duration: Duration(milliseconds: 100),
                  tapMode: widget.tapToOpen
                      ? TapMode.onTap
                      : TapMode.onLongPress,
                  animateMenuItems: false,
                  blurBackgroundColor:
                      context.brightness == Brightness.light
                      ? Colors.white38
                      : Colors.black38,
                  bottomOffsetHeight: 10,
                  menuOffset: 6,
                  menuItems: <FocusedMenuItem>[
                    FocusedMenuItem(
                      backgroundColor: context.priamryContainer,
                      title: Text(!widget.isPlaying ? s.play : s.playing),
                      trailingIcon: Icon(
                        LineIcons.playCircle,
                        color: context.accentColor,
                      ),
                      onPressed: () {
                        if (!widget.isPlaying) {
                          audio.episodeLoad(episode);
                        }
                      },
                    ),
                    if (menuList.contains(1))
                      FocusedMenuItem(
                        backgroundColor: context.priamryContainer,
                        title: widget.inQueue
                            ? Text(s.remove)
                            : Text(s.later),
                        trailingIcon: Icon(
                          LineIcons.clock,
                          color: Colors.cyan,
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
                        backgroundColor: context.priamryContainer,
                        title: isLiked ? Text(s.unlike) : Text(s.like),
                        trailingIcon: Icon(
                          LineIcons.heart,
                          color: Colors.red,
                          size: 21,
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
                        backgroundColor: context.priamryContainer,
                        title: isListened > 0
                            ? Text(
                                s.markNotListened,
                                style: TextStyle(
                                  color: context.textColor.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              )
                            : Text(
                                s.markListened,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                        trailingIcon: SizedBox(
                          width: 23,
                          height: 23,
                          child: CustomPaint(
                            painter: ListenedAllPainter(
                              Colors.blue,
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
                        backgroundColor: context.priamryContainer,
                        title: isDownloaded
                            ? Text(
                                s.downloaded,
                                style: TextStyle(
                                  color: context.textColor.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              )
                            : Text(s.download),
                        trailingIcon: Icon(
                          LineIcons.download,
                          color: Colors.green,
                        ),
                        onPressed: () async {
                          if (!isDownloaded) {
                            await _requestDownload(
                              context,
                              episode: episode,
                            );
                          }
                        },
                      ),
                    if (menuList.contains(5))
                      FocusedMenuItem(
                        backgroundColor: context.priamryContainer,
                        title: Text(s.playNext),
                        trailingIcon: Icon(
                          LineIcons.lightningBolt,
                          color: Colors.amber,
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
                  child: _episodeCard(
                    context,
                    isLiked: isLiked,
                    isListened: isListened,
                    isDownloaded: isDownloaded,
                    cardColor: widget.cardColor,
                    boo: boo,
                  ),
                ),
              ),
      ),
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
  });

  final OpenContainerBuilder? closedBuilder;
  final EpisodeBrief? episode;
  final bool? playerRunning;
  final double? avatarSize;

  @override
  Widget build(BuildContext context) {
    return Selector<AudioPlayerNotifier, Tuple2<bool, PlayerHeight?>>(
      selector: (_, audio) => Tuple2(audio.playerRunning, audio.playerHeight),
      builder: (_, data, _) => OpenContainer(
        playerRunning: data.item1,
        playerHeight: kMinPlayerHeight[data.item2!.index],
        flightWidget: CircleAvatar(
          backgroundImage: resizedEpisodeAvatar(
            episode!,
            avatarSize ?? 32,
            context,
          ),
        ),
        flightWidgetSize: avatarSize,
        transitionDuration: Duration(milliseconds: 400),
        beginColor: Theme.of(context).primaryColor,
        endColor: Theme.of(context).primaryColor,
        closedColor: Theme.of(context).brightness == Brightness.light
            ? context.primaryColor
            : context.background,
        openColor: context.background,
        openElevation: 0,
        closedElevation: 0,
        openShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10.0),
        ),
        closedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5.0),
        ),
        transitionType: ContainerTransitionType.fadeThrough,
        openBuilder: (context, _, boo) {
          return EpisodeDetail(episodeItem: episode, hide: boo);
        },
        tappable: true,
        closedBuilder: closedBuilder!,
      ),
    );
  }
}
