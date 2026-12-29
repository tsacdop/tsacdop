import 'dart:async';
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:focused_menu/focused_menu.dart';
import 'package:focused_menu/modals.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';
import 'package:tuple/tuple.dart' as tuple;

import '../episodes/episode_detail.dart';
import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../podcasts/podcast_detail.dart';
import '../podcasts/podcast_manage.dart';
import '../podcasts/podcastlist.dart';
import '../state/audio_state.dart';
import '../state/download_state.dart';
import '../state/podcast_group.dart';
import '../state/refresh_podcast.dart';
import '../state/setting_state.dart';
import '../type/episodebrief.dart';
import '../type/play_histroy.dart';
import '../type/podcastlocal.dart';
import '../util/extension_helper.dart';
import '../util/hide_player_route.dart';
import '../util/pageroute.dart';
import '../widgets/custom_widget.dart';
import '../widgets/general_dialog.dart';
import '../widgets/image_cache_helper.dart';

class ScrollPodcasts extends StatefulWidget {
  const ScrollPodcasts({super.key});

  @override
  _ScrollPodcastsState createState() => _ScrollPodcastsState();
}

class _ScrollPodcastsState extends State<ScrollPodcasts>
    with SingleTickerProviderStateMixin {
  int _groupIndex = 0;
  final _dbHelper = DBHelper();
  Map<String, int> _updateCounts = const {};
  Map<String, List<EpisodeBrief>> _topEpisodesByFeed = const {};
  String _loadedBatchKey = '';
  tuple.Tuple2<bool, bool>? _lastSyncState;
  late AnimationController _controller;
  late Animation<double> _slideAnimation;
  TweenSequence<double> _getSlideTween(double value) => TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(begin: 0.0, end: value),
      weight: 3 / 5,
    ),
    TweenSequenceItem(tween: ConstantTween<double>(value), weight: 1 / 5),
    TweenSequenceItem(
      tween: Tween<double>(begin: -value, end: 0),
      weight: 1 / 5,
    ),
  ]);

  @override
  void initState() {
    super.initState();
    _groupIndex = 0;
    _controller =
        AnimationController(vsync: this, duration: Duration(milliseconds: 150))
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed) _controller.reset();
          });
    _slideAnimation = _getSlideTween(0.0).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _ensureGroupBatchLoaded(
    List<PodcastLocal> podcasts,
    tuple.Tuple2<bool, bool> syncState,
  ) {
    final feedIds = [
      for (final p in podcasts)
        if (p.id != null && p.id!.isNotEmpty) p.id!,
    ];
    final key = '${syncState.item1}|${syncState.item2}|${feedIds.join(',')}';
    if (key == _loadedBatchKey) return;
    _loadedBatchKey = key;
    if (feedIds.isEmpty) {
      _updateCounts = const {};
      _topEpisodesByFeed = const {};
      return;
    }
    Future.wait<dynamic>([
      _dbHelper.getPodcastUpdateCountsBatch(feedIds),
      _dbHelper.getRssItemsTopBatch(feedIds, limitPerFeed: 2),
    ]).then((results) {
      if (!mounted || _loadedBatchKey != key) return;
      setState(() {
        _updateCounts = results[0] as Map<String, int>;
        _topEpisodesByFeed = results[1] as Map<String, List<EpisodeBrief>>;
      });
    });
  }

  double _episodeCardHeight(double width) {
    final cellWidth = math.max(120.0, (width - 54.0) / 2.0);
    return math.max(118.0, cellWidth / 1.42);
  }

  Future<void> _switchGroup({
    required List<PodcastGroup?> groups,
    required int currentIndex,
    required bool forward,
    required String addSomeGroupsMsg,
  }) async {
    if (groups.length <= 1) {
      Fluttertoast.showToast(
        msg: addSomeGroupsMsg,
        gravity: ToastGravity.BOTTOM,
      );
      return;
    }
    final nextIndex = forward
        ? (currentIndex < groups.length - 1 ? currentIndex + 1 : 0)
        : (currentIndex > 0 ? currentIndex - 1 : groups.length - 1);
    if (!mounted) return;
    setState(
      () => _slideAnimation = _getSlideTween(
        forward ? -20 : 20,
      ).animate(_controller),
    );
    _controller.forward(from: 0.0);
    await Future.delayed(const Duration(milliseconds: 50));
    if (mounted) {
      setState(() {
        _groupIndex = nextIndex;
      });
    }
  }

  Widget _buildGroupHeader(
    BuildContext context, {
    required List<PodcastGroup?> groups,
    required int groupIndex,
    required PodcastGroup currentGroup,
    required bool import,
  }) {
    final s = context.s;
    final hasMultipleGroups = groups.length > 1;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12.0),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: hasMultipleGroups
                        ? () => _switchGroup(
                            groups: groups,
                            currentIndex: groupIndex,
                            forward: true,
                            addSomeGroupsMsg: s.addSomeGroups,
                          )
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6.0,
                        vertical: 6.0,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              currentGroup.name ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.titleMedium?.copyWith(
                                color: context.accentColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (hasMultipleGroups) ...[
                            const SizedBox(width: 4),
                            Icon(
                              Icons.unfold_more_rounded,
                              size: 16,
                              color: context.onSurfaceVariant,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${groupIndex + 1}/${groups.length}',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: context.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  if (!import) {
                    Navigator.push(
                      context,
                      SlideLeftRoute(
                        page: context.read<SettingState>().openAllPodcastDefalt!
                            ? PodcastList()
                            : PodcastManage(),
                      ),
                    );
                  }
                },
                onLongPress: () {
                  if (!import) {
                    Navigator.push(
                      context,
                      SlideLeftRoute(page: PodcastList()),
                    );
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8.0,
                    vertical: 6.0,
                  ),
                  child: Text(
                    s.homeGroupsSeeAll,
                    style: context.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: import
                          ? context.onSurfaceVariant
                          : context.accentColor,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final s = context.s;
    final episodeCardHeight = _episodeCardHeight(width);
    final previewAreaHeight = episodeCardHeight + 60.0;
    return Selector2<
      GroupList,
      RefreshWorker,
      tuple.Tuple3<List<PodcastGroup?>, bool, bool>
    >(
      selector: (_, groupList, refreshWorker) => tuple.Tuple3(
        groupList.groups,
        groupList.created,
        refreshWorker.created,
      ),
      builder: (_, data, _) {
        final syncState = tuple.Tuple2(data.item2, data.item3);
        if (_lastSyncState != null && _lastSyncState != syncState) {
          _loadedBatchKey = '';
        }
        _lastSyncState = syncState;
        final groups = data.item1;
        final import = data.item2;
        if (groups.isEmpty) {
          return SizedBox(height: previewAreaHeight + 108.0);
        }
        final groupIndex = _groupIndex.clamp(0, groups.length - 1);
        _groupIndex = groupIndex;
        final currentGroup = groups[groupIndex]!;
        _ensureGroupBatchLoaded(currentGroup.podcasts, syncState);
        if (currentGroup.podcastList.isEmpty) {
          return Column(
            mainAxisAlignment: MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              GestureDetector(
                onVerticalDragEnd: (event) {
                  final velocity = event.primaryVelocity ?? 0;
                  if (velocity > 200) {
                    _switchGroup(
                      groups: groups,
                      currentIndex: groupIndex,
                      forward: false,
                      addSomeGroupsMsg: s.addSomeGroups,
                    );
                  } else if (velocity < -200) {
                    _switchGroup(
                      groups: groups,
                      currentIndex: groupIndex,
                      forward: true,
                      addSomeGroupsMsg: s.addSomeGroups,
                    );
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildGroupHeader(
                      context,
                      groups: groups,
                      groupIndex: groupIndex,
                      currentGroup: currentGroup,
                      import: import,
                    ),
                    Container(
                      height: 68,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      color: context.background,
                      child: Row(
                        children: <Widget>[
                          _circleContainer(context),
                          _circleContainer(context),
                          _circleContainer(context),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 2,
                ),
                child: Material(
                  color: context.primaryColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: context.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Container(
                    constraints: BoxConstraints(
                      minHeight: previewAreaHeight - 4,
                    ),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    alignment: Alignment.center,
                    child: groupIndex == 0
                        ? Text.rich(
                            TextSpan(
                              style: context.textTheme.bodyLarge?.copyWith(
                                height: 1.6,
                                color: context.onSurfaceVariant,
                              ),
                              children: [
                                TextSpan(
                                  text: 'Welcome to Tsacdop\n',
                                  style: context.textTheme.titleLarge?.copyWith(
                                    color: context.accentColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                TextSpan(
                                  text: 'Get started\n',
                                  style: context.textTheme.titleMedium
                                      ?.copyWith(
                                        color: context.onSurface,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                const TextSpan(text: 'Tap '),
                                WidgetSpan(
                                  alignment: PlaceholderAlignment.middle,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Icon(
                                      Icons.add_circle_outline,
                                      size: 20,
                                      color: context.accentColor,
                                    ),
                                  ),
                                ),
                                const TextSpan(text: ' to search podcasts'),
                              ],
                            ),
                            textAlign: TextAlign.center,
                          )
                        : Text(
                            s.noPodcastGroup,
                            textAlign: TextAlign.center,
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: context.onSurfaceVariant,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          );
        }
        return DefaultTabController(
          length: currentGroup.podcasts.length,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              GestureDetector(
                onVerticalDragEnd: (event) async {
                  final velocity = event.primaryVelocity ?? 0;
                  if (velocity > 200) {
                    await _switchGroup(
                      groups: groups,
                      currentIndex: groupIndex,
                      forward: false,
                      addSomeGroupsMsg: s.addSomeGroups,
                    );
                  } else if (velocity < -200) {
                    await _switchGroup(
                      groups: groups,
                      currentIndex: groupIndex,
                      forward: true,
                      addSomeGroupsMsg: s.addSomeGroups,
                    );
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _buildGroupHeader(
                      context,
                      groups: groups,
                      groupIndex: groupIndex,
                      currentGroup: currentGroup,
                      import: import,
                    ),
                    Container(
                      height: 68,
                      width: width,
                      alignment: Alignment.centerLeft,
                      color: context.background,
                      child: TabBar(
                        padding: const EdgeInsets.symmetric(horizontal: 6.0),
                        labelPadding: const EdgeInsets.fromLTRB(
                          6.0,
                          4.0,
                          6.0,
                          10.0,
                        ),
                        dividerColor: Colors.transparent,
                        dividerHeight: 0,
                        indicator: CircleTabIndicator(
                          color: context.accentColor,
                          radius: 3,
                        ),
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        overlayColor: WidgetStatePropertyAll<Color>(
                          context.accentColor.withValues(alpha: 0.08),
                        ),
                        splashBorderRadius: BorderRadius.circular(28),
                        tabs: currentGroup.podcasts.map<Widget>((podcastLocal) {
                          final color = podcastLocal.backgroudColor(context);
                          return Tab(
                            height: 54,
                            child: RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: _slideAnimation,
                                child: CircleAvatar(
                                  radius: 24,
                                  backgroundColor: color.withValues(alpha: 0.35),
                                  backgroundImage: resizedPodcastAvatar(
                                    podcastLocal,
                                    48,
                                    context,
                                  ),
                                  child: _updateIndicator(podcastLocal),
                                ),
                                builder: (context, child) => Transform.translate(
                                  offset: Offset(0, _slideAnimation.value),
                                  child: child,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: previewAreaHeight,
                child: TabBarView(
                  children: currentGroup.podcasts.map<Widget>((podcastLocal) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12.0,
                        vertical: 2.0,
                      ),
                      child: Material(
                        key: ObjectKey(podcastLocal.title),
                        color: context.primaryColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: context.outlineVariant.withValues(
                              alpha: 0.5,
                            ),
                            width: 1,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.push(
                              context,
                              HidePlayerRoute(
                                PodcastDetail(podcastLocal: podcastLocal),
                                PodcastDetail(
                                  podcastLocal: podcastLocal,
                                  hide: true,
                                ),
                                duration: const Duration(milliseconds: 300),
                              ),
                            );
                          },
                          child: PodcastPreview(
                            podcastLocal: podcastLocal,
                            preloadedEpisodes:
                                _topEpisodesByFeed[podcastLocal.id],
                            episodeCardHeight: episodeCardHeight,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _circleContainer(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 6),
    height: 48,
    width: 48,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.surfaceContainerHighest,
    ),
  );

  Widget _updateIndicator(PodcastLocal podcastLocal) {
    final count = _updateCounts[podcastLocal.id] ?? 0;
    return count > 0
        ? Align(
            alignment: Alignment.bottomRight,
            child: Container(
              height: 11,
              width: 11,
              decoration: BoxDecoration(
                color: context.error,
                border: Border.all(color: context.background, width: 2),
                shape: BoxShape.circle,
              ),
            ),
          )
        : const SizedBox.shrink();
  }
}

class PodcastPreview extends StatefulWidget {
  final PodcastLocal? podcastLocal;
  final List<EpisodeBrief>? preloadedEpisodes;
  final double? episodeCardHeight;

  const PodcastPreview({
    this.podcastLocal,
    this.preloadedEpisodes,
    this.episodeCardHeight,
    super.key,
  });

  @override
  _PodcastPreviewState createState() => _PodcastPreviewState();
}

class _PodcastPreviewState extends State<PodcastPreview> {
  final _dbHelper = DBHelper();
  Future<List<EpisodeBrief>>? _getRssItem;
  tuple.Tuple2<bool, bool>? _lastSyncState;

  @override
  void initState() {
    super.initState();
    if (widget.preloadedEpisodes == null) {
      _getRssItem = _getRssItemTop(widget.podcastLocal!);
    }
  }

  @override
  void didUpdateWidget(covariant PodcastPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.preloadedEpisodes != null) {
      _getRssItem = null;
    } else if (oldWidget.podcastLocal?.id != widget.podcastLocal?.id ||
        _getRssItem == null) {
      _getRssItem = _getRssItemTop(widget.podcastLocal!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.podcastLocal!.backgroudColor(context);
    return Column(
      children: <Widget>[
        Expanded(
          child: widget.preloadedEpisodes != null
              ? ShowEpisode(
                  episodes: widget.preloadedEpisodes,
                  podcastLocal: widget.podcastLocal,
                  cardHeight: widget.episodeCardHeight,
                )
              : Selector2<RefreshWorker, GroupList, tuple.Tuple2<bool, bool>>(
                  selector: (_, refreshWorker, groupWorker) =>
                      tuple.Tuple2(refreshWorker.created, groupWorker.created),
                  builder: (_, data, _) {
                    if (_lastSyncState != null && _lastSyncState != data) {
                      _getRssItem = _getRssItemTop(widget.podcastLocal!);
                    }
                    _lastSyncState = data;
                    return FutureBuilder<List<EpisodeBrief>>(
                      future: _getRssItem,
                      builder: (context, snapshot) {
                        return (snapshot.hasData)
                            ? ShowEpisode(
                                episodes: snapshot.data,
                                podcastLocal: widget.podcastLocal,
                                cardHeight: widget.episodeCardHeight,
                              )
                            : const Padding(padding: EdgeInsets.all(5.0));
                      },
                    );
                  },
                ),
        ),
        SizedBox(
          height: 42,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Text(
                    widget.podcastLocal!.title!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: c,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: context.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<List<EpisodeBrief>> _getRssItemTop(PodcastLocal podcastLocal) async {
    return _dbHelper.getRssItemTop(podcastLocal.id);
  }
}

class ShowEpisode extends StatefulWidget {
  final List<EpisodeBrief>? episodes;
  final PodcastLocal? podcastLocal;
  final double? cardHeight;
  const ShowEpisode({
    super.key,
    this.episodes,
    this.podcastLocal,
    this.cardHeight,
  });

  @override
  State<ShowEpisode> createState() => _ShowEpisodeState();
}

class _ShowEpisodeState extends State<ShowEpisode> {
  final _dbHelper = DBHelper();
  List<int> _menuList = const [];
  bool _tapToOpen = false;
  Map<String, _PreviewEpisodeMeta> _episodeStates = const {};
  List<String> _loadedUrls = const [];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void didUpdateWidget(covariant ShowEpisode oldWidget) {
    super.didUpdateWidget(oldWidget);
    final urls = _extractUrls(widget.episodes);
    if (!_sameUrls(_loadedUrls, urls)) {
      _loadEpisodeStates(urls);
    }
  }

  static List<String> _extractUrls(List<EpisodeBrief>? episodes) {
    if (episodes == null || episodes.isEmpty) return const [];
    final count = math.min(episodes.length, 2);
    return [for (var i = 0; i < count; i++) episodes[i].enclosureUrl];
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
      KeyValueStorage(tapToOpenPopupMenuKey).getInt(defaultValue: 0),
      _dbHelper.getEpisodeStates(urls),
    ]);
    if (!mounted) return;
    setState(() {
      _menuList = results[0] as List<int>;
      _tapToOpen = (results[1] as int) == 1;
      _episodeStates = results[2] as Map<String, _PreviewEpisodeMeta>;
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
    final podcastLocal = widget.podcastLocal!;
    final episodes = widget.episodes!;
    final c = podcastLocal.backgroudColor(context);
    final cardColor = podcastLocal.cardColor(context);
    final cardHeight = widget.cardHeight ?? 118.0;
    return CustomScrollView(
      physics: const NeverScrollableScrollPhysics(),
      primary: false,
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(10.0, 10.0, 10.0, 4.0),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              mainAxisExtent: cardHeight,
            ),
            delegate: SliverChildBuilderDelegate((context, index) {
              final episode = episodes[index];
              return Selector<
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
                builder: (_, data, _) => _ShowEpisodeCard(
                  key: ValueKey(episode.enclosureUrl),
                  episode: episode,
                  podcastLocal: podcastLocal,
                  dbHelper: _dbHelper,
                  accentColor: c,
                  cardColor: cardColor,
                  menuList: _menuList,
                  tapToOpen: _tapToOpen,
                  isPlaying: data.isPlaying,
                  inQueue: data.inQueue,
                  episodeState: data.episodeState,
                  preloadedMeta: _episodeStates[episode.enclosureUrl],
                ),
              );
            }, childCount: math.min(episodes.length, 2)),
          ),
        ),
      ],
    );
  }
}

typedef _PreviewEpisodeMeta = ({int listened, bool liked, bool downloaded});

class _ShowEpisodeCard extends StatefulWidget {
  const _ShowEpisodeCard({
    super.key,
    required this.episode,
    required this.podcastLocal,
    required this.dbHelper,
    required this.accentColor,
    required this.cardColor,
    required this.menuList,
    required this.tapToOpen,
    required this.isPlaying,
    required this.inQueue,
    required this.episodeState,
    required this.preloadedMeta,
  });

  final EpisodeBrief episode;
  final PodcastLocal podcastLocal;
  final DBHelper dbHelper;
  final Color accentColor;
  final Color cardColor;
  final List<int> menuList;
  final bool tapToOpen;
  final bool isPlaying;
  final bool inQueue;
  final bool episodeState;
  final _PreviewEpisodeMeta? preloadedMeta;

  @override
  State<_ShowEpisodeCard> createState() => _ShowEpisodeCardState();
}

class _ShowEpisodeCardState extends State<_ShowEpisodeCard> {
  static const _PreviewEpisodeMeta _initialMeta = (
    listened: 0,
    liked: false,
    downloaded: false,
  );

  _PreviewEpisodeMeta? _overrideMeta;

  @override
  void didUpdateWidget(covariant _ShowEpisodeCard oldWidget) {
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
      _overrideMeta = states[url] ?? _initialMeta;
    });
  }

  Future<void> _markListened(EpisodeBrief episode) async {
    var marked = await widget.dbHelper.checkMarked(episode);
    if (!marked) {
      final history = PlayHistory(episode.title, episode.enclosureUrl, 0, 1);
      await widget.dbHelper.saveHistory(history);
    }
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
      Provider.of<DownloadState>(context, listen: false).startTask(episode);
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
          child: Text(s.confirm, style: TextStyle(color: context.error)),
        ),
      ],
    );
    return ifUseData;
  }

  void _openEpisodeDetail(BuildContext context, EpisodeBrief episode) {
    Navigator.push(
      context,
      ScaleRoute(
        page: EpisodeDetail(
          episodeItem: episode,
          heroTag: 'scroll',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final episode = widget.episode;
    final menuList = widget.menuList;
    final menuBg = context.surfaceContainerHigh;

    final meta = _overrideMeta ?? widget.preloadedMeta ?? _initialMeta;
    final isListened = meta.listened;
    final isLiked = meta.liked;
    final isDownloaded = meta.downloaded;

    final cardContent = Padding(
      padding: const EdgeInsets.all(10.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Hero(
                tag: '${episode.enclosureUrl}scroll',
                child: CircleAvatar(
                  radius: 11,
                  backgroundImage: resizedPodcastAvatar(
                    widget.podcastLocal,
                    22,
                    context,
                  ),
                ),
              ),
              const Spacer(),
              if (widget.isPlaying)
                Container(
                  height: 18,
                  width: 18,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  child: WaveLoader(color: context.accentColor),
                ),
              if (episode.isNew == 1)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: context.colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'NEW',
                    maxLines: 1,
                    style: TextStyle(
                      color: context.colorScheme.onErrorContainer,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                      height: 1.1,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                episode.title ?? '',
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodySmall?.copyWith(
                  color: context.onSurface,
                  fontWeight: FontWeight.w500,
                  height: 1.25,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Flexible(
                child: Text(
                  episode.pubDate!.toDate(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    height: 1.1,
                    fontSize: 11,
                    color: context.onSurfaceVariant,
                  ),
                ),
              ),
              if (episode.duration != 0 ||
                  (episode.enclosureLength != null &&
                      episode.enclosureLength != 0))
                const SizedBox(width: 6),
              if (episode.duration != 0)
                Text(
                  episode.duration!.toTime,
                  maxLines: 1,
                  style: TextStyle(
                    height: 1.1,
                    fontSize: 11,
                    color: context.onSurfaceVariant,
                  ),
                ),
              if (episode.duration != 0 &&
                  episode.enclosureLength != null &&
                  episode.enclosureLength != 0)
                Text(
                  ' · ',
                  style: TextStyle(
                    height: 1.1,
                    fontSize: 11,
                    color: context.onSurfaceVariant,
                  ),
                ),
              if (episode.enclosureLength != null &&
                  episode.enclosureLength != 0)
                Text(
                  '${episode.enclosureLength! ~/ 1000000}MB',
                  maxLines: 1,
                  style: TextStyle(
                    height: 1.1,
                    fontSize: 11,
                    color: context.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return FocusedMenuHolder(
      blurSize: 0.0,
      menuItemExtent: 45,
      menuBoxDecoration: BoxDecoration(
        color: menuBg,
        borderRadius: const BorderRadius.all(Radius.circular(14.0)),
      ),
      duration: const Duration(milliseconds: 100),
      tapMode: widget.tapToOpen ? TapMode.onTap : TapMode.onLongPress,
      animateMenuItems: false,
      blurBackgroundColor: context.brightness == Brightness.light
          ? Colors.white38
          : Colors.black54,
      bottomOffsetHeight: 10,
      menuOffset: 6,
      menuItems: <FocusedMenuItem>[
        FocusedMenuItem(
          backgroundColor: menuBg,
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
            backgroundColor: menuBg,
            title: widget.inQueue ? Text(s.remove) : Text(s.later),
            trailingIcon: Icon(
              LineIcons.clock,
              color: context.colorScheme.secondary,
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
            title: isLiked ? Text(s.unlike) : Text(s.like),
            trailingIcon: Icon(
              LineIcons.heart,
              color: context.error,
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
            backgroundColor: menuBg,
            title: isListened > 0
                ? Text(
                    s.listened,
                    style: TextStyle(color: context.onSurfaceVariant),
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
                painter: ListenedAllPainter(context.accentColor, stroke: 1.5),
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
              }
            },
          ),
        if (menuList.contains(4))
          FocusedMenuItem(
            backgroundColor: menuBg,
            title: isDownloaded
                ? Text(
                    s.downloaded,
                    style: TextStyle(color: context.onSurfaceVariant),
                  )
                : Text(s.download),
            trailingIcon: Icon(
              LineIcons.download,
              color: context.colorScheme.tertiary,
            ),
            onPressed: () {
              if (!isDownloaded) {
                _requestDownload(context, episode: episode);
              }
            },
          ),
        if (menuList.contains(5))
          FocusedMenuItem(
            backgroundColor: menuBg,
            title: Text(s.playNext),
            trailingIcon: Icon(
              LineIcons.lightningBolt,
              color: context.accentColor,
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
      onPressed: () => _openEpisodeDetail(context, episode),
      child: Material(
        color: widget.cardColor,
        borderRadius: BorderRadius.circular(12.0),
        clipBehavior: Clip.antiAlias,
        child: widget.tapToOpen
            ? cardContent
            : InkWell(
                borderRadius: BorderRadius.circular(12.0),
                onTap: () => _openEpisodeDetail(context, episode),
                child: cardContent,
              ),
      ),
    );
  }
}

//Circle Indicator
class CircleTabIndicator extends Decoration {
  final BoxPainter _painter;
  CircleTabIndicator({required Color color, required double radius})
    : _painter = _CirclePainter(color, radius);
  static Null _returnNull() => null;
  @override
  BoxPainter createBoxPainter([VoidCallback onChanged = _returnNull]) =>
      _painter;
}

class _CirclePainter extends BoxPainter {
  final Paint _paint;
  final double radius;

  _CirclePainter(Color color, this.radius)
    : _paint = Paint()
        ..color = color
        ..isAntiAlias = true;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration cfg) {
    final circleOffset =
        offset + Offset(cfg.size!.width / 2, cfg.size!.height - radius);
    canvas.drawCircle(circleOffset, radius, _paint);
  }
}
