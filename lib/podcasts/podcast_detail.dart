import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:html/parser.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';
import 'package:tuple/tuple.dart';

import '../home/audioplayer.dart';
import '../home/resume_playback.dart';
import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../state/audio_state.dart';
import '../state/download_state.dart';
import '../type/episodebrief.dart';
import '../type/fireside_data.dart';
import '../type/podcastlocal.dart';
import '../util/extension_helper.dart';
import '../widgets/audiopanel.dart';
import '../widgets/custom_widget.dart';
import '../widgets/episodegrid.dart';
import '../widgets/general_dialog.dart';
import '../widgets/image_cache_helper.dart';
import '../widgets/muiliselect_bar.dart';
import 'podcast_settings.dart';

const String kDefaultAvatar = """http://xuanmei.us/assets/default/avatar_small-
170afdc2be97fc6148b283083942d82c101d4c1061f6b28f87c8958b52664af9.jpg""";

class PodcastDetail extends StatefulWidget {
  const PodcastDetail({
    super.key,
    required this.podcastLocal,
    this.hide = false,
  });
  final PodcastLocal? podcastLocal;
  final bool hide;
  @override
  _PodcastDetailState createState() => _PodcastDetailState();
}

class _PodcastDetailState extends State<PodcastDetail> {
  final GlobalKey<RefreshIndicatorState> _refreshIndicatorKey =
      GlobalKey<RefreshIndicatorState>();

  final GlobalKey<AudioPanelState> _playerKey = GlobalKey<AudioPanelState>();
  bool _isPlayerExpanded = false;
  final _dbHelper = DBHelper();

  /// Episodes total count.
  int? _episodeCount;

  /// Default layout.
  Layout? _layout;

  /// If true, stop grid load animation.
  bool _scroll = false;

  late ScrollController _controller;

  /// Episodes num load first time.
  int _top = 96;
  int _dataCount = 0;

  /// Load more episodes when scroll to bottom.
  bool _loadMore = false;

  /// Change sort by.
  bool _reverse = false;

  /// Animated rotation turns for sort icon.
  double _sortTurns = 0.0;

  /// Filter type.
  Filter _filter = Filter.all;

  /// Query string
  String _query = '';

  /// Hide listened.
  bool? _hideListened;

  /// Selected episode list.
  List<EpisodeBrief>? _selectedEpisodes;

  /// Toggle for multi-select.
  bool _multiSelect = false;
  bool _selectAll = false;
  bool _selectBefore = false;
  bool _selectAfter = false;

  /// Show podcast info.
  bool _showInfo = false;

  late Future<void> _preferencesFuture;
  late Future<List<EpisodeBrief>> _episodesFuture;
  late Future<int?> _newCountFuture;
  Future<Tuple2<String?, List<PodcastHost>?>>? _hostsFuture;

  @override
  void initState() {
    super.initState();
    _loadMore = false;
    _reverse = false;
    _controller = ScrollController()..addListener(_onScroll);
    _scroll = false;
    _multiSelect = false;
    _selectAll = false;
    _selectAfter = false;
    _selectBefore = false;
    _showInfo = false;
    _preferencesFuture = _loadPreferences();
    _episodesFuture = _fetchEpisodes();
    _newCountFuture = _getNewCount();
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    final results = await Future.wait<dynamic>([
      KeyValueStorage(podcastLayoutKey).getInt(defaultValue: 1),
      KeyValueStorage(hideListenedKey).getBool(defaultValue: false),
    ]);
    final index = (results[0] as int).clamp(0, Layout.values.length - 1);
    final hideListened = results[1] as bool;
    _layout ??= Layout.values[index];
    _hideListened ??= hideListened;
    if (mounted) setState(() {});
  }

  Future<List<EpisodeBrief>> _fetchEpisodes() {
    return _getRssItem(
      widget.podcastLocal!,
      count: _top,
      reverse: _reverse,
      filter: _filter,
      query: _query,
    );
  }

  void _refreshEpisodes({bool refreshNewCount = false}) {
    _episodesFuture = _fetchEpisodes();
    if (refreshNewCount) {
      _newCountFuture = _getNewCount();
    }
  }

  Future<void> _onScroll() async {
    if (!_controller.hasClients) return;
    if (_controller.offset == _controller.position.maxScrollExtent &&
        _dataCount == _top &&
        !_loadMore) {
      if (!mounted) return;
      setState(() {
        _loadMore = true;
        _top = _top + 36;
        _refreshEpisodes();
      });
      await _episodesFuture;
      if (mounted) {
        setState(() => _loadMore = false);
      }
    }
    if (_controller.offset > 0 && mounted && !_scroll) {
      setState(() => _scroll = true);
    }
  }

  Future<void> _updateRssItem(
    BuildContext context,
    PodcastLocal podcastLocal,
  ) async {
    final s = context.s;
    final downloader = Provider.of<DownloadState>(context, listen: false);
    final result = await _dbHelper.updatePodcastRss(podcastLocal);
    if (result >= 0) {
      Fluttertoast.showToast(
        msg: s.updateEpisodesCount(result),
        gravity: ToastGravity.TOP,
      );
    }
    if (result > 0) {
      final autoDownload = await _dbHelper.getAutoDownload(podcastLocal.id);
      if (autoDownload) {
        final connectivity = await Connectivity().checkConnectivity();
        final autoDownloadStorage = KeyValueStorage(autoDownloadNetworkKey);
        final autoDownloadNetwork = await autoDownloadStorage.getInt();
        if (autoDownloadNetwork == 1 ||
            connectivity.contains(ConnectivityResult.wifi)) {
          final episodes = await _dbHelper.getNewEpisodes(podcastLocal.id);
          // For safety
          if (episodes.length < 100) {
            for (var episode in episodes) {
              downloader.startTask(episode, showNotification: false);
            }
          }
        }
      }
    } else if (result != 0) {
      Fluttertoast.showToast(msg: s.updateFailed, gravity: ToastGravity.TOP);
    }
    if (mounted && result > 0) {
      setState(() {
        _refreshEpisodes(refreshNewCount: true);
      });
    }
  }

  Future<List<EpisodeBrief>> _getRssItem(
    PodcastLocal podcastLocal, {
    int? count,
    bool? reverse,
    Filter? filter,
    String? query,
  }) async {
    await _preferencesFuture;
    final effectiveHideListened = _hideListened ?? false;
    final results = await Future.wait<dynamic>([
      _dbHelper.getPodcastCounts(podcastLocal.id),
      _dbHelper.getRssItem(
        podcastLocal.id,
        count,
        reverse: reverse,
        filter: filter,
        query: query,
        hideListened: effectiveHideListened,
      ),
    ]);
    _episodeCount = results[0] as int?;
    final episodes = results[1] as List<EpisodeBrief>;
    _dataCount = episodes.length;
    return episodes;
  }

  Future<Tuple2<String?, List<PodcastHost>?>> _getHosts(
    PodcastLocal podcastLocal,
  ) async {
    final provider = podcastLocal.provider ?? '';
    if (!provider.contains('fireside')) return const Tuple2('', []);
    final data = FiresideData(podcastLocal.id, podcastLocal.link);
    await data.getData();
    return Tuple2(data.background, data.hosts);
  }

  Future<void> _checkPodcast() async {
    final exist = await _dbHelper.checkPodcast(widget.podcastLocal!.rssUrl);
    if (exist == '' && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<int?> _getNewCount() async {
    return _dbHelper.getPodcastUpdateCounts(widget.podcastLocal!.id);
  }

  Future<void> _removePodcastNewMark() async {
    await _dbHelper.removePodcastNewMark(widget.podcastLocal!.id);
  }

  String _activeFilterLabel(BuildContext context) {
    final s = context.s;
    switch (_filter) {
      case Filter.all:
        return s.filter;
      case Filter.liked:
        return s.homeTabMenuFavotite;
      case Filter.downloaded:
        return s.downloaded;
      case Filter.search:
        return _query.isNotEmpty ? _query : s.search;
    }
  }

  Widget _podcastLink({
    required BuildContext context,
    required String title,
    required IconData icon,
    required Color accent,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
      child: SizedBox(
        width: 64.0,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: accent.withValues(alpha: 0.16),
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(child: Icon(icon, size: 22, color: accent)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: context.textTheme.labelSmall?.copyWith(
                color: context.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _hostsList(BuildContext context, PodcastLocal podcastLocal) {
    final isDark = context.brightness == Brightness.dark;
    final linkColor = isDark ? Colors.green[300]! : Colors.green[700]!;
    final rssColor = isDark ? Colors.blue[300]! : Colors.blue[700]!;
    final donateColor = isDark ? Colors.red[300]! : Colors.red[700]!;
    final link = podcastLocal.link;
    final hasLink = link != null && link.isNotEmpty;

    return ColoredBox(
      color: context.surfaceContainerLow,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          FutureBuilder<Tuple2<String?, List<PodcastHost>?>>(
            future: _hostsFuture ??= _getHosts(podcastLocal),
            builder: (context, snapshot) {
              final hosts = snapshot.data?.item2 ?? const <PodcastHost>[];
              return Container(
                width: double.infinity,
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasLink)
                        _podcastLink(
                          context: context,
                          title: 'Link',
                          icon: Icons.link_rounded,
                          accent: linkColor,
                          onTap: () => link.launchUrl,
                        ),
                      if (podcastLocal.rssUrl.isNotEmpty)
                        _podcastLink(
                          context: context,
                          title: 'RSS',
                          icon: LineIcons.rssSquare,
                          accent: rssColor,
                          onTap: () => podcastLocal.rssUrl.launchUrl,
                        ),
                      if (podcastLocal.funding.isNotEmpty)
                        for (final funding in podcastLocal.funding)
                          if (funding.isNotEmpty)
                            _podcastLink(
                              context: context,
                              title: 'Donate',
                              icon: funding.contains('paypal')
                                  ? LineIcons.paypal
                                  : LineIcons.donate,
                              accent: donateColor,
                              onTap: () => funding.launchUrl,
                            ),
                      for (final host in hosts)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
                          child: SizedBox(
                            width: 64.0,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                if (host.image != null &&
                                    host.image!.isNotEmpty)
                                  CachedNetworkImage(
                                    imageUrl: host.image == kDefaultAvatar
                                        ? kDefaultAvatar
                                        : host.image!,
                                    memCacheWidth: cacheDimension(context, 44),
                                    progressIndicatorBuilder:
                                        (context, url, downloadProgress) =>
                                            CircleAvatar(
                                              radius: 22,
                                              backgroundColor:
                                                  context.surfaceContainerHigh,
                                              child: SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      value: downloadProgress
                                                          .progress,
                                                    ),
                                              ),
                                            ),
                                    errorWidget: (context, url, error) =>
                                        const CircleAvatar(
                                          radius: 22,
                                          backgroundImage: AssetImage(
                                            'assets/fireside.jpg',
                                          ),
                                        ),
                                    imageBuilder: (context, hostImage) =>
                                        CircleAvatar(
                                          radius: 22,
                                          backgroundImage: hostImage,
                                        ),
                                  )
                                else
                                  CircleAvatar(
                                    radius: 22,
                                    backgroundColor:
                                        context.surfaceContainerHigh,
                                    child: Icon(
                                      Icons.person_rounded,
                                      color: context.onSurfaceVariant,
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                Text(
                                  host.name ?? '',
                                  style: context.textTheme.labelSmall?.copyWith(
                                    color: context.onSurfaceVariant,
                                  ),
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            alignment: Alignment.topLeft,
            child: AboutPodcast(podcastLocal: podcastLocal),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: context.outlineVariant.withValues(alpha: 0.4),
          ),
        ],
      ),
    );
  }

  Widget _actionBar(BuildContext context) {
    final s = context.s;
    final hasActiveFilter = _filter != Filter.all;
    return Material(
      color: context.surfaceContainerLow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 48,
            child: Row(
              children: <Widget>[
                const SizedBox(width: 12),
                Material(
                  color: hasActiveFilter
                      ? context.priamryContainer
                      : Colors.transparent,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: hasActiveFilter
                          ? context.accentColor.withValues(alpha: 0.4)
                          : context.outlineVariant,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: PopupMenuButton<int>(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 3,
                    tooltip: s.filter,
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 0,
                        child: Row(
                          children: [
                            Text(s.all),
                            const Spacer(),
                            if (_filter == Filter.all) const DotIndicator(),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 1,
                        child: Row(
                          children: [
                            Text(s.homeTabMenuFavotite),
                            const Spacer(),
                            if (_filter == Filter.liked) const DotIndicator(),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 2,
                        child: Row(
                          children: [
                            Text(s.downloaded),
                            const Spacer(),
                            if (_filter == Filter.downloaded)
                              const DotIndicator(),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 3,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 8,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: context.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.search_rounded,
                                size: 16,
                                color: _query.isEmpty
                                    ? context.onSurfaceVariant
                                    : context.accentColor,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _query.isEmpty ? s.search : _query,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: _query.isEmpty
                                        ? context.onSurfaceVariant
                                        : context.accentColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    onSelected: (value) {
                      switch (value) {
                        case 0:
                          if (_filter != Filter.all) {
                            setState(() {
                              _filter = Filter.all;
                              _query = '';
                              _refreshEpisodes();
                            });
                          }
                          break;
                        case 1:
                          if (_filter != Filter.liked) {
                            setState(() {
                              _query = '';
                              _filter = Filter.liked;
                              _refreshEpisodes();
                            });
                          }
                          break;
                        case 2:
                          if (_filter != Filter.downloaded) {
                            setState(() {
                              _query = '';
                              _filter = Filter.downloaded;
                              _refreshEpisodes();
                            });
                          }
                          break;
                        case 3:
                          showGeneralDialog(
                            context: context,
                            barrierDismissible: true,
                            barrierLabel: MaterialLocalizations.of(
                              context,
                            ).modalBarrierDismissLabel,
                            barrierColor: Colors.black54,
                            transitionDuration: const Duration(
                              milliseconds: 200,
                            ),
                            pageBuilder:
                                (context, animation, secondaryAnimation) =>
                                    SearchEpisode(
                                      initialQuery: _query,
                                      onSearch: (query) {
                                        final trimmed = query?.trim() ?? '';
                                        if (trimmed.isNotEmpty) {
                                          setState(() {
                                            _query = trimmed;
                                            _filter = Filter.search;
                                            _refreshEpisodes();
                                          });
                                        }
                                      },
                                    ),
                          );
                          break;
                      }
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: 34,
                        maxWidth: 148,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              LineIcons.filter,
                              color: hasActiveFilter
                                  ? context.accentColor
                                  : context.onSurfaceVariant,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                _activeFilterLabel(context),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.textTheme.labelMedium?.copyWith(
                                  color: hasActiveFilter
                                      ? context.colorScheme.onPrimaryContainer
                                      : context.onSurface,
                                  fontWeight: hasActiveFilter
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                FutureBuilder<int?>(
                  future: _newCountFuture,
                  initialData: 0,
                  builder: (context, snapshot) {
                    if ((snapshot.data ?? 0) == 0) {
                      return const SizedBox.shrink();
                    }
                    return IconButton(
                      tooltip: s.removeNewMark,
                      icon: SizedBox(
                        height: 20,
                        width: 20,
                        child: CustomPaint(
                          painter: RemoveNewFlagPainter(
                            context.onSurfaceVariant,
                            context.error,
                          ),
                        ),
                      ),
                      onPressed: () async {
                        await _removePodcastNewMark();
                        if (mounted) {
                          setState(() {
                            _refreshEpisodes(refreshNewCount: true);
                          });
                        }
                      },
                    );
                  },
                ),
                if (!widget.hide)
                  IconButton(
                    tooltip: s.homeSubMenuSortBy,
                    icon: AnimatedRotation(
                      turns: _sortTurns,
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeInOutCubic,
                      child: Icon(
                        _reverse
                            ? LineIcons.hourglassStart
                            : LineIcons.hourglassEnd,
                        size: 20,
                        color: _reverse
                            ? context.accentColor
                            : context.onSurfaceVariant,
                      ),
                    ),
                    onPressed: () {
                      setState(() {
                        _reverse = !_reverse;
                        _sortTurns += 0.5;
                        _refreshEpisodes();
                      });
                    },
                  ),
                IconButton(
                  tooltip: s.hideListenedSetting,
                  icon: SizedBox(
                    width: 26,
                    height: 24,
                    child: HideListened(hideListened: _hideListened ?? false),
                  ),
                  onPressed: () {
                    setState(() {
                      _hideListened = !(_hideListened ?? false);
                      _refreshEpisodes();
                    });
                  },
                ),
                LayoutButton(
                  layout: _layout ?? Layout.two,
                  onPressed: (layout) => setState(() {
                    _layout = layout;
                  }),
                ),
                IconButton(
                  tooltip: s.selected(0),
                  icon: SizedBox(
                    width: 20,
                    height: 10,
                    child: CustomPaint(
                      painter: MultiSelectPainter(color: context.accentColor),
                    ),
                  ),
                  onPressed: () {
                    setState(() {
                      _top = -1;
                      _selectedEpisodes = [];
                      _multiSelect = true;
                      _refreshEpisodes();
                    });
                  },
                ),
                const SizedBox(width: 4),
              ],
            ),
          ),
          Divider(
            height: 1,
            thickness: 1,
            color: context.outlineVariant.withValues(alpha: 0.4),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyEpisodes(BuildContext context) {
    final s = context.s;
    final IconData icon;
    final String message;
    switch (_filter) {
      case Filter.liked:
        icon = Icons.favorite_border_rounded;
        message = s.noEpisodeFavorite;
        break;
      case Filter.downloaded:
        icon = Icons.download_done_rounded;
        message = s.noEpisodeDownload;
        break;
      case Filter.search:
        icon = Icons.search_off_rounded;
        message = s.noEpisodeRecent;
        break;
      case Filter.all:
        icon = Icons.podcasts_rounded;
        message = s.noEpisodeRecent;
        break;
    }
    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 48,
                color: context.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                textAlign: TextAlign.center,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final podcast = widget.podcastLocal!;
    final rawPrimary = podcast.primaryColor;
    final color = (rawPrimary != null && rawPrimary.isNotEmpty)
        ? rawPrimary.colorizedark()
        : context.accentColor;
    final isHeaderDark =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
    final headerFg = isHeaderDark ? Colors.white : const Color(0xFF1A1C1E);
    final headerOverlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isHeaderDark
          ? Brightness.light
          : Brightness.dark,
      statusBarBrightness: isHeaderDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: context.iconBrightness,
      systemNavigationBarContrastEnforced: false,
    );
    final s = context.s;
    final bottomViewPadding = MediaQuery.viewPaddingOf(context).bottom;
    final topPadding = MediaQuery.paddingOf(context).top;
    const expandedHeight = 224.0;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: headerOverlayStyle,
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
            child: RefreshIndicator(
              key: _refreshIndicatorKey,
              displacement: topPadding + kToolbarHeight + 16,
              color: context.accentColor,
              onRefresh: () async {
                await _updateRssItem(context, podcast);
              },
              child: Stack(
                children: <Widget>[
                  Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(
                        child: ScrollConfiguration(
                          behavior: NoGrowBehavior(),
                          child: CustomScrollView(
                            controller: _controller,
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: <Widget>[
                              SliverAppBar(
                                systemOverlayStyle: headerOverlayStyle,
                                actions: <Widget>[
                                  IconButton(
                                    icon: const Icon(Icons.more_vert),
                                    tooltip: s.menu,
                                    onPressed: () =>
                                        generalSheet(
                                          context,
                                          title: podcast.title,
                                          child: PodcastSetting(
                                            podcastLocal: podcast,
                                          ),
                                        ).then((value) {
                                          _checkPodcast();
                                          if (mounted) {
                                            setState(() {
                                              _refreshEpisodes(
                                                refreshNewCount: true,
                                              );
                                            });
                                          }
                                        }),
                                  ),
                                ],
                                elevation: 0,
                                scrolledUnderElevation: 0,
                                foregroundColor: headerFg,
                                iconTheme: IconThemeData(color: headerFg),
                                actionsIconTheme: IconThemeData(
                                  color: headerFg,
                                ),
                                expandedHeight: expandedHeight,
                                backgroundColor: color,
                                floating: false,
                                pinned: true,
                                leading: const CustomBackButton(),
                                flexibleSpace: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final minExtent =
                                        kToolbarHeight + topPadding;
                                    final maxExtent =
                                        expandedHeight + topPadding;
                                    final expandFraction =
                                        ((constraints.biggest.height -
                                                    minExtent) /
                                                (maxExtent - minExtent))
                                            .clamp(0.0, 1.0);
                                    final showCollapsedTitle =
                                        expandFraction < 0.25;
                                    final provider = podcast.provider ?? '';
                                    final author = podcast.author ?? '';

                                    return FlexibleSpaceBar(
                                      titlePadding:
                                          const EdgeInsetsDirectional.only(
                                            start: 56,
                                            end: 56,
                                            bottom: 16,
                                          ),
                                      title: IgnorePointer(
                                        ignoring: !showCollapsedTitle,
                                        child: AnimatedOpacity(
                                          opacity: showCollapsedTitle
                                              ? 1.0
                                              : 0.0,
                                          duration: const Duration(
                                            milliseconds: 160,
                                          ),
                                          child: Text(
                                            podcast.title ?? '',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.textTheme.titleMedium
                                                ?.copyWith(
                                                  color: headerFg,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ),
                                      background: Opacity(
                                        opacity: expandFraction,
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Padding(
                                              padding: EdgeInsets.fromLTRB(
                                                16,
                                                topPadding + kToolbarHeight,
                                                16,
                                                12,
                                              ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      podcast.title ?? '',
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: context
                                                          .textTheme
                                                          .headlineSmall
                                                          ?.copyWith(
                                                            color: headerFg,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            height: 1.2,
                                                          ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 14),
                                                  ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                    child: SizedBox(
                                                      height: 84,
                                                      width: 84,
                                                      child:
                                                          (podcast.imagePath !=
                                                                  null &&
                                                              podcast
                                                                  .imagePath!
                                                                  .isNotEmpty)
                                                          ? Image.file(
                                                              File(
                                                                podcast
                                                                    .imagePath!,
                                                              ),
                                                              fit: BoxFit.cover,
                                                              cacheWidth:
                                                                  cacheDimension(
                                                                    context,
                                                                    84,
                                                                  ),
                                                              errorBuilder:
                                                                  (
                                                                    context,
                                                                    _,
                                                                    _,
                                                                  ) => ColoredBox(
                                                                    color: headerFg
                                                                        .withValues(
                                                                          alpha:
                                                                              0.15,
                                                                        ),
                                                                    child: Icon(
                                                                      Icons
                                                                          .podcasts_rounded,
                                                                      size: 32,
                                                                      color: headerFg
                                                                          .withValues(
                                                                            alpha:
                                                                                0.7,
                                                                          ),
                                                                    ),
                                                                  ),
                                                            )
                                                          : ColoredBox(
                                                              color: headerFg
                                                                  .withValues(
                                                                    alpha: 0.15,
                                                                  ),
                                                              child: Icon(
                                                                Icons
                                                                    .podcasts_rounded,
                                                                size: 32,
                                                                color: headerFg
                                                                    .withValues(
                                                                      alpha:
                                                                          0.7,
                                                                    ),
                                                              ),
                                                            ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Material(
                                              color: headerFg.withValues(
                                                alpha: 0.1,
                                              ),
                                              child: InkWell(
                                                onTap: () => setState(
                                                  () => _showInfo = !_showInfo,
                                                ),
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                        vertical: 10,
                                                      ),
                                                  child: Row(
                                                    children: [
                                                      Expanded(
                                                        child: Column(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: <Widget>[
                                                            Text(
                                                              author.isNotEmpty
                                                                  ? author
                                                                  : (podcast
                                                                            .title ??
                                                                        ''),
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: context
                                                                  .textTheme
                                                                  .bodyMedium
                                                                  ?.copyWith(
                                                                    color:
                                                                        headerFg,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w500,
                                                                  ),
                                                            ),
                                                            if (provider
                                                                .isNotEmpty)
                                                              Text(
                                                                s.hostedOn(
                                                                  provider,
                                                                ),
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: context
                                                                    .textTheme
                                                                    .bodySmall
                                                                    ?.copyWith(
                                                                      color: headerFg
                                                                          .withValues(
                                                                            alpha:
                                                                                0.8,
                                                                          ),
                                                                    ),
                                                              ),
                                                          ],
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      UpDownIndicator(
                                                        status: _showInfo,
                                                        color: headerFg,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              if (_showInfo)
                                SliverToBoxAdapter(
                                  child: _hostsList(context, podcast),
                                ),
                              if (!_multiSelect)
                                SliverToBoxAdapter(child: _actionBar(context)),
                              if (!widget.hide)
                                FutureBuilder<List<EpisodeBrief>>(
                                  future: _episodesFuture,
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState ==
                                            ConnectionState.waiting &&
                                        !snapshot.hasData) {
                                      return const SliverFillRemaining(
                                        hasScrollBody: false,
                                        child: Center(
                                          child: SizedBox(
                                            width: 24,
                                            height: 24,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                            ),
                                          ),
                                        ),
                                      );
                                    }
                                    if (snapshot.hasData) {
                                      final episodes = snapshot.data!;
                                      if (episodes.isEmpty) {
                                        return _buildEmptyEpisodes(context);
                                      }
                                      if (_selectAll) {
                                        _selectedEpisodes = List.of(episodes);
                                      }
                                      if (_selectBefore &&
                                          (_selectedEpisodes?.isNotEmpty ??
                                              false)) {
                                        final index = episodes.indexOf(
                                          _selectedEpisodes!.first,
                                        );
                                        if (index > 0) {
                                          _selectedEpisodes = episodes.sublist(
                                            0,
                                            index + 1,
                                          );
                                        }
                                      }
                                      if (_selectAfter &&
                                          (_selectedEpisodes?.isNotEmpty ??
                                              false)) {
                                        final index = episodes.indexOf(
                                          _selectedEpisodes!.first,
                                        );
                                        if (index >= 0) {
                                          _selectedEpisodes = episodes.sublist(
                                            index,
                                          );
                                        }
                                      }
                                      return EpisodeGrid(
                                        episodes: episodes,
                                        showFavorite: true,
                                        showNumber:
                                            _filter == Filter.all &&
                                            !(_hideListened ?? false),
                                        layout: _layout,
                                        reverse: _reverse,
                                        episodeCount: _episodeCount,
                                        initNum: _scroll ? 0 : 12,
                                        multiSelect: _multiSelect,
                                        selectedList: _selectedEpisodes ?? [],
                                        onSelect: (value) => setState(() {
                                          _selectAll = false;
                                          _selectBefore = false;
                                          _selectAfter = false;
                                          _selectedEpisodes = value;
                                        }),
                                      );
                                    }
                                    return const SliverToBoxAdapter(
                                      child: SizedBox.shrink(),
                                    );
                                  },
                                ),
                              SliverToBoxAdapter(
                                child: _loadMore
                                    ? const SizedBox(
                                        height: 2,
                                        child: LinearProgressIndicator(),
                                      )
                                    : const SizedBox(height: 12),
                              ),
                            ],
                          ),
                        ),
                      ),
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
                          final playerHeight = data.running
                              ? kMinPlayerHeight[(data.height ??
                                        PlayerHeight.short)
                                    .index] as double
                              : (data.canResume
                                    ? resumePlaybackHeight(context)
                                    : 0.0);
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_multiSelect)
                                MultiSelectMenuBar(
                                  selectedList: _selectedEpisodes,
                                  selectAll: _selectAll,
                                  onSelectAll: (value) {
                                    setState(() {
                                      _selectAll = value;
                                      _selectAfter = false;
                                      _selectBefore = false;
                                      if (!value) {
                                        _selectedEpisodes = [];
                                      }
                                    });
                                  },
                                  onSelectAfter: (value) {
                                    setState(() {
                                      _selectBefore = false;
                                      _selectAfter = true;
                                    });
                                  },
                                  onSelectBefore: (value) {
                                    setState(() {
                                      _selectAfter = false;
                                      _selectBefore = true;
                                    });
                                  },
                                  onClose: (value) {
                                    setState(() {
                                      if (value) {
                                        _multiSelect = false;
                                        _selectAll = false;
                                        _selectAfter = false;
                                        _selectBefore = false;
                                      }
                                    });
                                  },
                                ),
                              SizedBox(height: playerHeight + bottomViewPadding),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                  PlayerWidget(
                    playerKey: _playerKey,
                    collapsedBottomPadding: bottomViewPadding,
                    onExpandedChanged: (expanded) {
                      if (mounted && _isPlayerExpanded != expanded) {
                        setState(() => _isPlayerExpanded = expanded);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AboutPodcast extends StatefulWidget {
  final PodcastLocal? podcastLocal;
  const AboutPodcast({this.podcastLocal, super.key});

  @override
  _AboutPodcastState createState() => _AboutPodcastState();
}

class _AboutPodcastState extends State<AboutPodcast> {
  String _description = '';
  bool _load = false;

  @override
  void initState() {
    super.initState();
    _getDescription(widget.podcastLocal!.id);
  }

  @override
  Widget build(BuildContext context) {
    if (!_load || _description.isEmpty) {
      return const SizedBox.shrink();
    }
    return Linkify(
      text: _description,
      style: context.textTheme.bodyMedium?.copyWith(
        color: context.onSurfaceVariant,
        height: 1.45,
      ),
      onOpen: (link) {
        link.url.launchUrl;
      },
      linkStyle: TextStyle(
        color: context.accentColor,
        decoration: TextDecoration.underline,
        textBaseline: TextBaseline.ideographic,
      ),
    );
  }

  Future<void> _getDescription(String? id) async {
    final dbHelper = DBHelper();
    final description = await dbHelper.getFeedDescription(id);
    if (description == null || description.isEmpty) {
      _description = '';
    } else {
      final doc = parse(description);
      final bodyText = doc.body?.text ?? '';
      _description = parse(bodyText).documentElement?.text.trim() ?? '';
    }
    if (mounted) setState(() => _load = true);
  }
}

class SearchEpisode extends StatefulWidget {
  const SearchEpisode({this.onSearch, this.initialQuery = '', super.key});
  final ValueChanged<String?>? onSearch;
  final String initialQuery;
  @override
  _SearchEpisodeState createState() => _SearchEpisodeState();
}

class _SearchEpisodeState extends State<SearchEpisode> {
  late final TextEditingController _controller;
  late String _query;

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery;
    _controller = TextEditingController(text: _query);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _query.trim();
    if (trimmed.isNotEmpty) {
      widget.onSearch?.call(trimmed);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      title: SizedBox(width: context.width - 160, child: Text(s.search)),
      content: TextField(
        decoration: InputDecoration(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          hintText: s.searchEpisode,
          filled: true,
          focusedBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: context.accentColor, width: 2.0),
          ),
          enabledBorder: UnderlineInputBorder(
            borderSide: BorderSide(color: context.outlineVariant, width: 1.5),
          ),
        ),
        cursorRadius: const Radius.circular(2),
        autofocus: true,
        maxLines: 1,
        textInputAction: TextInputAction.search,
        controller: _controller,
        onChanged: (value) {
          setState(() => _query = value);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            s.cancel,
            style: TextStyle(color: context.onSurfaceVariant),
          ),
        ),
        TextButton(
          onPressed: _query.trim().isNotEmpty ? _submit : null,
          child: Text(
            s.confirm,
            style: TextStyle(
              color: _query.trim().isNotEmpty
                  ? context.accentColor
                  : context.onSurfaceVariant.withValues(alpha: 0.4),
            ),
          ),
        ),
      ],
    );
  }
}
