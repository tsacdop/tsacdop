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

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final s = context.s;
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
        if (groups.isNotEmpty && _groupIndex < groups.length) {
          _ensureGroupBatchLoaded(groups[_groupIndex]!.podcasts, syncState);
        }
        if (groups.isEmpty) {
          return SizedBox(height: (width - 20) / 3 + 140);
        }
        if (groups[_groupIndex]!.podcastList.isEmpty) {
          return SizedBox(
            height: (width - 20) / 3 + 140,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                GestureDetector(
                  onVerticalDragEnd: (event) {
                    if (event.primaryVelocity! > 200) {
                      if (groups.length == 1) {
                        Fluttertoast.showToast(
                          msg: s.addSomeGroups,
                          gravity: ToastGravity.BOTTOM,
                        );
                      } else {
                        if (mounted) {
                          setState(() {
                            (_groupIndex != 0)
                                ? _groupIndex--
                                : _groupIndex = groups.length - 1;
                          });
                        }
                      }
                    } else if (event.primaryVelocity! < -200) {
                      if (groups.length == 1) {
                        Fluttertoast.showToast(
                          msg: s.addSomeGroups,
                          gravity: ToastGravity.BOTTOM,
                        );
                      } else {
                        if (mounted) {
                          setState(() {
                            (_groupIndex < groups.length - 1)
                                ? _groupIndex++
                                : _groupIndex = 0;
                          });
                        }
                      }
                    }
                  },
                  child: Column(
                    children: <Widget>[
                      SizedBox(
                        height: 30,
                        child: Row(
                          children: <Widget>[
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 15.0),
                              child: Text(
                                groups[_groupIndex]!.name!,
                                style: context.textTheme.bodyLarge!.copyWith(
                                  color: context.accentColor,
                                ),
                              ),
                            ),
                            Spacer(),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 15),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(15),
                                onTap: () {
                                  if (!import) {
                                    Navigator.push(
                                      context,
                                      SlideLeftRoute(
                                        page:
                                            context
                                                .read<SettingState>()
                                                .openAllPodcastDefalt!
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
                                  padding: const EdgeInsets.all(5.0),
                                  child: Text(
                                    s.homeGroupsSeeAll,
                                    style: context.textTheme.bodyLarge!
                                        .copyWith(
                                          color: import
                                              ? context.primaryColorDark
                                              : context.accentColor,
                                        ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        height: 70,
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
                Container(
                  height: (width - 20) / 3 + 40,
                  color: context.background,
                  margin: EdgeInsets.symmetric(horizontal: 15),
                  child: Center(
                    child: _groupIndex == 0
                        ? Text.rich(
                            TextSpan(
                              style: context.textTheme.titleLarge!.copyWith(
                                height: 2,
                              ),
                              children: [
                                TextSpan(
                                  text: 'Welcome to Tsacdop\n',
                                  style: context.textTheme.titleLarge!.copyWith(
                                    color: context.accentColor,
                                  ),
                                ),
                                TextSpan(
                                  text: 'Get started\n',
                                  style: context.textTheme.titleLarge!.copyWith(
                                    color: context.accentColor,
                                  ),
                                ),
                                TextSpan(text: 'Tap '),
                                WidgetSpan(
                                  child: Icon(Icons.add_circle_outline),
                                ),
                                TextSpan(text: ' to search podcasts'),
                              ],
                            ),
                          )
                        : Text(
                            s.noPodcastGroup,
                            style: TextStyle(
                              color: context.textTheme.bodyMedium!.color!
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          );
        }
        return DefaultTabController(
          length: groups[_groupIndex]!.podcasts.length,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              GestureDetector(
                onVerticalDragEnd: (event) async {
                  if (event.primaryVelocity! > 200) {
                    if (groups.length == 1) {
                      Fluttertoast.showToast(
                        msg: s.addSomeGroups,
                        gravity: ToastGravity.BOTTOM,
                      );
                    } else {
                      if (mounted) {
                        setState(
                          () => _slideAnimation = _getSlideTween(
                            20,
                          ).animate(_controller),
                        );
                        _controller.forward();
                        await Future.delayed(Duration(milliseconds: 50));
                        if (mounted) {
                          setState(() {
                            (_groupIndex != 0)
                                ? _groupIndex--
                                : _groupIndex = groups.length - 1;
                          });
                        }
                      }
                    }
                  } else if (event.primaryVelocity! < -200) {
                    if (groups.length == 1) {
                      Fluttertoast.showToast(
                        msg: s.addSomeGroups,
                        gravity: ToastGravity.BOTTOM,
                      );
                    } else {
                      setState(
                        () => _slideAnimation = _getSlideTween(
                          -20,
                        ).animate(_controller),
                      );
                      await Future.delayed(Duration(milliseconds: 50));
                      _controller.forward();
                      if (mounted) {
                        setState(() {
                          (_groupIndex < groups.length - 1)
                              ? _groupIndex++
                              : _groupIndex = 0;
                        });
                      }
                    }
                  }
                },
                child: Column(
                  children: <Widget>[
                    SizedBox(
                      height: 30,
                      child: Row(
                        children: <Widget>[
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 15.0,
                            ),
                            child: Text(
                              groups[_groupIndex]!.name!,
                              style: context.textTheme.bodyLarge!.copyWith(
                                color: context.accentColor,
                              ),
                            ),
                          ),
                          Spacer(),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 15),
                            child: InkWell(
                              onTap: () {
                                if (!import) {
                                  Navigator.push(
                                    context,
                                    SlideLeftRoute(
                                      page:
                                          context
                                              .read<SettingState>()
                                              .openAllPodcastDefalt!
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
                              borderRadius: BorderRadius.circular(5),
                              child: Padding(
                                padding: const EdgeInsets.all(5.0),
                                child: Text(
                                  s.homeGroupsSeeAll,
                                  style: context.textTheme.bodyLarge!.copyWith(
                                    color: import
                                        ? context.primaryColorDark
                                        : context.accentColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      height: 70,
                      width: width,
                      alignment: Alignment.centerLeft,
                      color: context.background,
                      child: TabBar(
                        labelPadding: EdgeInsets.fromLTRB(6.0, 5.0, 6.0, 10.0),
                        dividerColor: Colors.transparent,
                        dividerHeight: 0,
                        indicator: CircleTabIndicator(
                          color: context.accentColor,
                          radius: 3,
                        ),
                        isScrollable: true,
                        tabAlignment: TabAlignment.start,
                        overlayColor: const WidgetStatePropertyAll<Color>(
                          Colors.transparent,
                        ),
                        splashFactory: NoSplash.splashFactory,
                        tabs: groups[_groupIndex]!.podcasts.map<Widget>((
                          podcastLocal,
                        ) {
                          final color = podcastLocal.backgroudColor(context);
                          return Tab(
                            child: RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: _slideAnimation,
                                child: LimitedBox(
                                  maxHeight: 50,
                                  maxWidth: 50,
                                  child: CircleAvatar(
                                    backgroundColor: color.withValues(
                                      alpha: 0.5,
                                    ),
                                    backgroundImage: resizedPodcastAvatar(
                                      podcastLocal,
                                      50,
                                      context,
                                    ),
                                    child: _updateIndicator(podcastLocal),
                                  ),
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
              Container(
                height: (width - 20) / 3 + 40,
                decoration: BoxDecoration(
                  color: context.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: TabBarView(
                  children: groups[_groupIndex]!.podcasts.map<Widget>((
                    podcastLocal,
                  ) {
                    return Container(
                      decoration: BoxDecoration(
                        color: context.brightness == Brightness.light
                            ? context.primaryColor
                            : Colors.black12,
                      ),
                      margin: EdgeInsets.symmetric(horizontal: 5.0),
                      key: ObjectKey(podcastLocal.title),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () {
                            Navigator.push(
                              context,
                              HidePlayerRoute(
                                PodcastDetail(podcastLocal: podcastLocal),
                                PodcastDetail(
                                  podcastLocal: podcastLocal,
                                  hide: true,
                                ),
                                duration: Duration(milliseconds: 300),
                              ),
                            );
                          },
                          child: PodcastPreview(
                            podcastLocal: podcastLocal,
                            preloadedEpisodes:
                                _topEpisodesByFeed[podcastLocal.id],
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
    margin: EdgeInsets.symmetric(horizontal: 10),
    height: 50,
    width: 50,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.primaryColor,
    ),
  );

  Widget _updateIndicator(PodcastLocal podcastLocal) {
    final count = _updateCounts[podcastLocal.id] ?? 0;
    return count > 0
        ? Align(
            alignment: Alignment.bottomRight,
            child: Container(
              alignment: Alignment.center,
              height: 10,
              width: 10,
              decoration: BoxDecoration(
                color: Colors.red,
                border: Border.all(color: context.primaryColor, width: 2),
                shape: BoxShape.circle,
              ),
            ),
          )
        : Center();
  }
}

class PodcastPreview extends StatefulWidget {
  final PodcastLocal? podcastLocal;
  final List<EpisodeBrief>? preloadedEpisodes;

  const PodcastPreview({
    this.podcastLocal,
    this.preloadedEpisodes,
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
                              )
                            : Padding(padding: const EdgeInsets.all(5.0));
                      },
                    );
                  },
                ),
        ),
        Container(
          height: 40,
          padding: EdgeInsets.only(left: 10.0),
          alignment: Alignment.center,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 4,
                child: Text(
                  widget.podcastLocal!.title!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.bold, color: c),
                ),
              ),
              Expanded(
                flex: 1,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: Icon(Icons.arrow_forward),
                  ),
                ),
              ),
            ],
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
  const ShowEpisode({super.key, this.episodes, this.podcastLocal});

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
    return CustomScrollView(
      physics: NeverScrollableScrollPhysics(),
      primary: false,
      slivers: <Widget>[
        SliverPadding(
          padding: const EdgeInsets.all(5.0),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              childAspectRatio: 1.5,
              crossAxisCount: 2,
              mainAxisSpacing: 20,
              crossAxisSpacing: 14,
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

  @override
  Widget build(BuildContext context) {
    final width = context.width;
    final s = context.s;
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final episode = widget.episode;
    final menuList = widget.menuList;

    final meta = _overrideMeta ?? widget.preloadedMeta ?? _initialMeta;
    final isListened = meta.listened;
    final isLiked = meta.liked;
    final isDownloaded = meta.downloaded;

    return Align(
      alignment: Alignment.center,
      child: FocusedMenuHolder(
        blurSize: 0.0,
        menuItemExtent: 45,
        menuBoxDecoration: BoxDecoration(
          color: context.priamryContainer,
          borderRadius: BorderRadius.all(Radius.circular(15.0)),
        ),
        duration: Duration(milliseconds: 100),
        tapMode: widget.tapToOpen ? TapMode.onTap : TapMode.onLongPress,
        animateMenuItems: false,
        blurBackgroundColor: context.brightness == Brightness.light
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
              title: widget.inQueue ? Text(s.remove) : Text(s.later),
              trailingIcon: Icon(LineIcons.clock, color: Colors.cyan),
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
                      s.listened,
                      style: TextStyle(
                        color: context.textColor.withValues(alpha: 0.5),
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
                  painter: ListenedAllPainter(Colors.blue, stroke: 1.5),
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
              backgroundColor: context.priamryContainer,
              title: isDownloaded
                  ? Text(
                      s.downloaded,
                      style: TextStyle(
                        color: context.textColor.withValues(alpha: 0.5),
                      ),
                    )
                  : Text(s.download),
              trailingIcon: Icon(LineIcons.download, color: Colors.green),
              onPressed: () {
                if (!isDownloaded) {
                  _requestDownload(context, episode: episode);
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
        onPressed: () => Navigator.push(
          context,
          ScaleRoute(
            page: EpisodeDetail(
              episodeItem: episode,
              heroTag: 'scroll',
              //unique hero tag
            ),
          ),
        ),
        child: Container(
          padding: EdgeInsets.all(10.0),
          decoration: BoxDecoration(
            color: widget.cardColor,
            borderRadius: BorderRadius.circular(15.0),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Expanded(
                flex: 2,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: <Widget>[
                    Hero(
                      tag: '${episode.enclosureUrl}scroll',
                      child: SizedBox(
                        height: width / 18,
                        width: width / 18,
                        child: CircleAvatar(
                          backgroundImage: resizedPodcastAvatar(
                            widget.podcastLocal,
                            width / 18,
                            context,
                          ),
                        ),
                      ),
                    ),
                    Spacer(),
                    if (widget.isPlaying)
                      Container(
                        height: 20,
                        width: 20,
                        margin: EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(shape: BoxShape.circle),
                        child: WaveLoader(color: context.accentColor),
                      ),
                    episode.isNew == 1
                        ? Text(
                            'New',
                            style: TextStyle(
                              color: Colors.red,
                              fontStyle: FontStyle.italic,
                            ),
                          )
                        : Center(),
                  ],
                ),
              ),
              Expanded(
                flex: 5,
                child: Container(
                  padding: EdgeInsets.only(top: 2.0),
                  alignment: Alignment.topLeft,
                  child: Text(
                    episode.title!,
                    maxLines: 4,
                    overflow: TextOverflow.fade,
                  ),
                ),
              ),
              Expanded(
                flex: 1,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Text(
                      episode.pubDate!.toDate(context),
                      overflow: TextOverflow.visible,
                      style: TextStyle(
                        height: 1,
                        fontSize: width / 35,
                        color: widget.accentColor,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                    Spacer(),
                    if (episode.duration != 0)
                      Align(
                        alignment: Alignment.center,
                        child: Text(
                          episode.duration!.toTime,
                          style: TextStyle(fontSize: width / 35),
                        ),
                      ),
                    episode.duration == 0 ||
                            episode.enclosureLength == null ||
                            episode.enclosureLength == 0
                        ? Center()
                        : Text('|', style: TextStyle(fontSize: width / 35)),
                    if (episode.enclosureLength != null &&
                        episode.enclosureLength != 0)
                      Container(
                        alignment: Alignment.center,
                        child: Text(
                          '${episode.enclosureLength! ~/ 1000000}MB',
                          style: TextStyle(fontSize: width / 35),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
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
