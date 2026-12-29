import 'dart:async';
import 'dart:io';

import 'package:feature_discovery/feature_discovery.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart';
import 'package:flutter/material.dart' hide showSearch;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';
import 'package:tuple/tuple.dart';

import 'package:flutter_downloader/flutter_downloader.dart';
import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../playlists/playlist_home.dart';
import '../state/audio_state.dart';
import '../state/download_state.dart';
import '../state/podcast_group.dart';
import '../state/refresh_podcast.dart';
import '../state/setting_state.dart';
import '../type/episodebrief.dart';
import '../type/download_sort.dart';
import '../util/extension_helper.dart';
import '../widgets/audiopanel.dart';
import '../widgets/custom_popupmenu.dart';
import '../widgets/custom_search_delegate.dart';
import '../widgets/custom_widget.dart';
import '../widgets/episodegrid.dart';
import '../widgets/feature_discovery.dart';
import '../widgets/image_cache_helper.dart';
import '../widgets/muiliselect_bar.dart';
import 'audioplayer.dart';
import 'download_list.dart';
import 'home_groups.dart';
import 'home_menu.dart';
import 'import_opml.dart';
import 'search_podcast.dart';
import 'resume_playback.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  _HomeState createState() => _HomeState();
}

class _HomeState extends State<Home> with SingleTickerProviderStateMixin {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final GlobalKey<AudioPanelState> _playerKey = GlobalKey<AudioPanelState>();
  bool _isPlayerExpanded = false;
  TabController? _controller;
  Decoration _getIndicator(BuildContext context) {
    return UnderlineTabIndicator(
      borderSide: BorderSide(color: context.accentColor, width: 3),
      insets: EdgeInsets.only(left: 10.0, right: 10.0, top: 10.0),
    );
  }

  final _androidAppRetain = MethodChannel("android_app_retain");
  var feature1OverflowMode = OverflowMode.clipContent;
  var feature1EnablePulsingAnimation = false;
  double top = 0;

  @override
  void initState() {
    _controller = TabController(length: 3, vsync: this);
    //  FeatureDiscovery.hasPreviouslyCompleted(context, addFeature).then((value) {
    //   if (!value) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      FeatureDiscovery.discoverFeatures(context, const <String>{
        addFeature,
        menuFeature,
        playlistFeature,
        //groupsFeature,
        //podcastFeature,
      });
    });
    //   }
    // });
    super.initState();
  }

  @override
  void dispose() {
    _controller!.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final height = (context.width - 20) / 3 + 140;
    final settings = Provider.of<SettingState>(context, listen: false);
    final s = context.s;
    final bottomViewPadding = MediaQuery.viewPaddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        systemNavigationBarIconBrightness: context.brightness,
        statusBarIconBrightness: context.iconBrightness,
        systemNavigationBarColor: context.background,
        statusBarColor: context.background,
      ),
      child: PopScope<void>(
        canPop: !_isPlayerExpanded && !Platform.isAndroid,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _isPlayerExpanded) {
            _playerKey.currentState!.backToMini();
          } else if (!didPop && Platform.isAndroid) {
            _androidAppRetain.invokeMethod('sendToBackground');
          }
        },
        child: Scaffold(
          key: _scaffoldKey,
          backgroundColor: context.background,
          body: Stack(
            children: <Widget>[
              SafeArea(
                bottom: false,
                child: ExtendedNestedScrollView(
                  onlyOneScrollInBody: true,
                  pinnedHeaderSliverHeightBuilder: () => 50,
                  headerSliverBuilder: (context, innerBoxScrolled) {
                    return <Widget>[
                      SliverToBoxAdapter(
                        child: Column(
                          children: <Widget>[
                            SizedBox(
                              height: 50.0,
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: <Widget>[
                                  featureDiscoveryOverlay(
                                    context,
                                    featureId: addFeature,
                                    tapTarget: Icon(Icons.add_circle_outline),
                                    title: s.featureDiscoverySearch,
                                    backgroundColor: Colors.cyan[600],
                                    buttonColor: Colors.cyan[500],
                                    description: s.featureDiscoverySearchDes,
                                    child: IconButton(
                                      tooltip: s.add,
                                      splashRadius: 20,
                                      icon: Icon(Icons.add_circle_outline),
                                      onPressed: () async {
                                        await showSearch<int?>(
                                          context: context,
                                          delegate: MyHomePageDelegate(
                                            searchFieldLabel: s.searchPodcast,
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  GestureDetector(
                                    onTap: () => {
                                      Theme.of(context).brightness ==
                                              Brightness.light
                                          ? settings.setTheme = ThemeMode.dark
                                          : settings.setTheme = ThemeMode.light,
                                    },
                                    child: Text(
                                      'Tsacdop',
                                      style: GoogleFonts.quicksand(
                                        color: context.accentColor,
                                        textStyle: TextStyle(fontSize: 25),
                                      ),
                                    ),
                                  ),
                                  featureDiscoveryOverlay(
                                    context,
                                    featureId: menuFeature,
                                    tapTarget: Icon(Icons.more_vert),
                                    backgroundColor: Colors.cyan[500],
                                    buttonColor: Colors.cyan[600],
                                    title: s.featureDiscoveryOMPL,
                                    description: s.featureDiscoveryOMPLDes,
                                    child: Padding(
                                      padding: const EdgeInsets.only(
                                        right: 5.0,
                                      ),
                                      child: PopupMenu(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Import(),
                          ],
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: height,
                          width: context.width,
                          child: ScrollPodcasts(),
                        ),
                      ),
                      SliverPersistentHeader(
                        delegate: _SliverAppBarDelegate(
                          TabBar(
                            dividerHeight: 0,
                            indicator: _getIndicator(context),
                            isScrollable: true,
                            tabAlignment: TabAlignment.start,
                            indicatorSize: TabBarIndicatorSize.tab,
                            controller: _controller,
                            tabs: <Widget>[
                              Tab(child: Text(s.homeTabMenuRecent)),
                              Tab(child: Text(s.homeTabMenuFavotite)),
                              Tab(child: Text(s.download)),
                            ],
                          ),
                          brightness: context.brightness,
                          accentColor: context.accentColor,
                          locale: Localizations.maybeLocaleOf(context),
                        ),
                        pinned: true,
                      ),
                    ];
                  },
                  body: Column(
                    children: [
                      Expanded(
                        child: TabBarView(
                          controller: _controller,
                          children: <Widget>[
                            KeyedSubtree(
                              key: const PageStorageKey<String>('tab0'),
                              child: _RecentUpdate(),
                            ),
                            KeyedSubtree(
                              key: const PageStorageKey<String>('tab1'),
                              child: _MyFavorite(),
                            ),
                            KeyedSubtree(
                              key: const PageStorageKey<String>('tab2'),
                              child: DownloadsTab(),
                            ),
                          ],
                        ),
                      ),
                      Selector<
                        AudioPlayerNotifier,
                        ({bool running, bool resume})
                      >(
                        selector: (_, audio) => (
                          running: audio.playerRunning,
                          resume: audio.canResume,
                        ),
                        builder: (_, data, _) {
                          return Padding(
                            padding: EdgeInsets.only(
                              bottom: data.running
                                  ? 60.0 + bottomViewPadding
                                  : data.resume
                                  ? resumePlaybackHeight(context) +
                                        bottomViewPadding
                                  : 0,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                child: PlayerWidget(
                  playerKey: _playerKey,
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
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverAppBarDelegate(
    this._tabBar, {
    required this.brightness,
    required this.accentColor,
    required this.locale,
  });
  final TabBar _tabBar;
  final Brightness brightness;
  final Color accentColor;
  final Locale? locale;

  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  double get maxExtent => _tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final s = context.s;
    return Container(
      color: context.background,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: <Widget>[
          _tabBar,
          Spacer(),
          featureDiscoveryOverlay(
            context,
            featureId: playlistFeature,
            tapTarget: Icon(Icons.playlist_play),
            backgroundColor: Colors.cyan[500],
            title: s.featureDiscoveryPlaylist,
            description: s.featureDiscoveryPlaylistDes,
            buttonColor: Colors.cyan[600],
            child: _PlaylistButton(),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) {
    return oldDelegate.brightness != brightness ||
        oldDelegate.accentColor != accentColor ||
        oldDelegate.locale != locale ||
        oldDelegate._tabBar.controller != _tabBar.controller;
  }
}

class _PlaylistButton extends StatefulWidget {
  const _PlaylistButton();

  @override
  __PlaylistButtonState createState() => __PlaylistButtonState();
}

class __PlaylistButtonState extends State<_PlaylistButton> {
  late bool _loadPlay;

  Future<void> _getPlaylist() async {
    await context.read<AudioPlayerNotifier>().initPlaylist();
    if (mounted) {
      setState(() {
        _loadPlay = true;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPlay = false;
    _getPlaylist();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(100),
      clipBehavior: Clip.hardEdge,
      child: MyPopupMenuButton<int>(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
        ),
        elevation: 1,
        icon: Icon(Icons.playlist_play),
        color: context.priamryContainer,
        tooltip: s.menu,
        itemBuilder: (context) => [
          MyPopupMenuItem(
            height: 50,
            value: 1,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(10.0),
                  topRight: Radius.circular(10.0),
                ),
              ),
              child:
                  Selector<
                    AudioPlayerNotifier,
                    Tuple3<bool, EpisodeBrief?, int>
                  >(
                    selector: (_, audio) => Tuple3(
                      audio.playerRunning,
                      audio.episode,
                      audio.lastPosition,
                    ),
                    builder: (_, data, _) => !_loadPlay
                        ? SizedBox(height: 8.0)
                        : data.item1 || data.item2 == null
                        ? SizedBox(height: 8.0)
                        : InkWell(
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(10.0),
                              topRight: Radius.circular(10.0),
                            ),
                            onTap: () async {
                              final audio = context.read<AudioPlayerNotifier>();
                              final messenger = ScaffoldMessenger.of(context);
                              final failure =
                                  '${context.s.play}: ${context.s.statusFail}';
                              Navigator.pop<int>(context);
                              try {
                                await audio.playFromLastPosition();
                              } catch (_) {
                                if (messenger.mounted) {
                                  messenger.showSnackBar(
                                    SnackBar(content: Text(failure)),
                                  );
                                }
                              }
                            },
                            child: Column(
                              children: <Widget>[
                                Padding(
                                  padding: EdgeInsets.symmetric(vertical: 5),
                                ),
                                Stack(
                                  alignment: Alignment.center,
                                  children: <Widget>[
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundImage: resizedEpisodeAvatar(
                                        data.item2!,
                                        40,
                                        context,
                                      ),
                                    ),
                                    Container(
                                      height: 40.0,
                                      width: 40.0,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.black12,
                                      ),
                                      child: Icon(
                                        Icons.play_arrow,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                                Padding(
                                  padding: EdgeInsets.symmetric(vertical: 2),
                                ),
                                SizedBox(
                                  height: 70,
                                  width: 140,
                                  child: Column(
                                    children: <Widget>[
                                      Text(
                                        (data.item3 ~/ 1000).toTime,
                                        style: TextStyle(
                                          color: context.textColor,
                                        ),
                                      ),
                                      Text(
                                        data.item2!.title!,
                                        maxLines: 2,
                                        textAlign: TextAlign.center,
                                        overflow: TextOverflow.fade,
                                        style: TextStyle(
                                          color: context.textColor,
                                        ),
                                        // style: TextStyle(color: Colors.white),
                                      ),
                                    ],
                                  ),
                                ),
                                Divider(height: 1),
                              ],
                            ),
                          ),
                  ),
            ),
          ),
          PopupMenuItem(
            value: 0,
            child: Container(
              padding: EdgeInsets.only(left: 10),
              child: Row(
                children: <Widget>[
                  Icon(Icons.playlist_play),
                  Padding(padding: EdgeInsets.symmetric(horizontal: 5.0)),
                  Text(
                    s.homeMenuPlaylist,
                    style: TextStyle(color: context.textColor),
                  ),
                ],
              ),
            ),
          ),
          //PopupMenuDivider(
          //  height: 1,
          //),
          // PopupMenuItem(
          //   value: 2,
          //   child: Container(
          //     padding: EdgeInsets.only(left: 10),
          //     child: Row(
          //       children: <Widget>[
          //         Icon(Icons.history),
          //         Padding(
          //           padding: const EdgeInsets.symmetric(horizontal: 5.0),
          //         ),
          //         Text(s.settingsHistory),
          //       ],
          //     ),
          //   ),
          // ),
          // PopupMenuDivider(
          //   height: 1,
          // ),
        ],
        onSelected: (value) {
          if (value == 0) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => PlaylistHome()),
            );
          }
        },
      ),
    );
  }
}

class _RecentUpdate extends StatefulWidget {
  @override
  _RecentUpdateState createState() => _RecentUpdateState();
}

class _RecentUpdateState extends State<_RecentUpdate>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  //final GlobalKey<RefreshIndicatorState> _refreshIndicatorKey =
  //    GlobalKey<RefreshIndicatorState>();
  final _dbHelper = DBHelper();

  /// Episodes loaded first time.
  int _top = 90;

  /// Load more episodes when scroll to bottom.
  late bool _loadMore;

  /// For group fliter.
  String? _groupName;
  List<String?>? _group;
  Layout? _layout;
  bool? _hideListened;
  late bool _scroll;

  ///Selected episode list.
  List<EpisodeBrief>? _selectedEpisodes;

  ///Toggle for multi-select.
  bool? _multiSelect;

  late Future<void> _preferencesFuture;
  late Future<List<EpisodeBrief>> _episodesFuture;
  late Future<int> _updateCountFuture;
  Tuple2<bool, bool>? _lastRefreshState;

  @override
  void initState() {
    super.initState();
    _loadMore = false;
    _groupName = 'All';
    _group = [];
    _scroll = false;
    _multiSelect = false;
    _preferencesFuture = _loadPreferences();
    _episodesFuture = _getRssItem(_top, _group!, hideListened: _hideListened);
    _updateCountFuture = _getUpdateCounts(_group!);
  }

  Future<void> _loadPreferences() async {
    final results = await Future.wait<dynamic>([
      KeyValueStorage(recentLayoutKey).getInt(defaultValue: 1),
      KeyValueStorage(hideListenedKey).getBool(defaultValue: false),
    ]);
    final index = results[0] as int;
    _layout ??= Layout.values[index];
    _hideListened ??= results[1] as bool;
  }

  void _refreshEpisodes({bool refreshCounts = false}) {
    _episodesFuture = _getRssItem(_top, _group!, hideListened: _hideListened);
    if (refreshCounts) {
      _updateCountFuture = _getUpdateCounts(_group!);
    }
  }

  Future<void> _updateRssItem() async {
    final refreshWorker = context.read<RefreshWorker>();
    refreshWorker.start(_group);
    await Future.delayed(Duration(seconds: 1));
    Fluttertoast.showToast(
      msg: context.s.refreshStarted,
      gravity: ToastGravity.BOTTOM,
    );
  }

  Future<List<EpisodeBrief>> _getRssItem(
    int top,
    List<String?> group, {
    bool? hideListened,
  }) async {
    await _preferencesFuture;
    final effectiveHideListened = hideListened ?? _hideListened ?? false;

    List<EpisodeBrief> episodes;
    if (group.isEmpty) {
      episodes = await _dbHelper.getRecentRssItem(
        top,
        hideListened: effectiveHideListened,
      );
    } else {
      episodes = await _dbHelper.getGroupRssItem(
        top,
        group,
        hideListened: effectiveHideListened,
      );
    }
    return episodes;
  }

  Future<int> _getUpdateCounts(List<String?> group) async {
    var episodes = <EpisodeBrief>[];

    if (group.isEmpty) {
      episodes = await _dbHelper.getRecentNewRssItem();
    } else {
      episodes = await _dbHelper.getGroupNewRssItem(group);
    }
    return episodes.length;
  }

  /// Load more episodes.
  Future<void> _loadMoreEpisode() async {
    if (_loadMore || !mounted) return;
    setState(() {
      _loadMore = true;
      _top = _top + 30;
      _refreshEpisodes();
    });
    await _episodesFuture;
    if (mounted) {
      setState(() => _loadMore = false);
    }
  }

  /// Remove new mark.
  Future<void> _removeNewMark(List<String?> group) async {
    if (group.isEmpty) {
      await _dbHelper.removeAllNewMark();
    } else {
      await _dbHelper.removeGroupNewMark(group);
    }
  }

  Widget _switchGroupButton() {
    return Consumer<GroupList>(
      builder: (context, groupList, child) => PopupMenuButton<String>(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        elevation: 1,
        tooltip: context.s.groupFilter,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 20),
          height: 50,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(_groupName == 'All' ? context.s.all : _groupName!),
              Padding(padding: EdgeInsets.symmetric(horizontal: 5)),
              Icon(LineIcons.filter, size: 18),
            ],
          ),
        ),
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'All',
            child: Row(
              children: [
                Text(context.s.all),
                Spacer(),
                if (_groupName == 'All') DotIndicator(),
              ],
            ),
          ),
          ...groupList.groups.map<PopupMenuEntry<String>>(
            (e) => PopupMenuItem(
              value: e!.name,
              child: Row(
                children: [
                  Text(e.name!),
                  Spacer(),
                  if (e.name == _groupName) DotIndicator(),
                ],
              ),
            ),
          ),
        ],
        onSelected: (value) {
          if (value == 'All') {
            setState(() {
              _groupName = 'All';
              _group = [];
              _refreshEpisodes(refreshCounts: true);
            });
          } else {
            for (var group in groupList.groups) {
              if (group!.name == value) {
                setState(() {
                  _groupName = value;
                  _group = group.podcastList;
                  _refreshEpisodes(refreshCounts: true);
                });
              }
            }
          }
        },
      ),
    );
  }

  Widget _addNewButton() {
    //  final audio = context.read<AudioPlayerNotifier>();
    final s = context.s;
    return FutureBuilder<int>(
      future: _updateCountFuture,
      initialData: 0,
      builder: (context, snapshot) {
        return snapshot.data != 0
            ? Material(
                color: Colors.transparent,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: s.removeNewMark,
                      icon: SizedBox(
                        height: 20,
                        width: 20,
                        child: CustomPaint(
                          painter: RemoveNewFlagPainter(
                            context.textTheme.bodyLarge!.color,
                            Colors.red,
                          ),
                        ),
                      ),
                      onPressed: () async {
                        await _removeNewMark(_group!);
                        if (mounted) {
                          setState(() {
                            _refreshEpisodes(refreshCounts: true);
                          });
                        }
                      },
                    ),
                    //  IconButton(
                    //      tooltip: s.addNewEpisodeTooltip,
                    //      icon: SizedBox(
                    //          height: 15,
                    //          width: 20,
                    //          child: CustomPaint(
                    //              painter: AddToPlaylistPainter(
                    //                  context.textTheme.bodyText1.color,
                    //                  Colors.red))),
                    //      onPressed: () async {
                    //        await audio.addNewEpisode(_group);
                    //        if (mounted) {
                    //          setState(() {});
                    //        }
                    //        Fluttertoast.showToast(
                    //          msg: _groupName == 'All'
                    //              ? s.addNewEpisodeAll(snapshot.data)
                    //              : s.addEpisodeGroup(
                    //                  _groupName, snapshot.data),
                    //          gravity: ToastGravity.BOTTOM,
                    //        );
                    //      }),
                  ],
                ),
              )
            : Center();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = context.s;
    return Selector2<RefreshWorker, GroupList, Tuple2<bool, bool>>(
      selector: (_, refreshWorkder, groupWorker) =>
          Tuple2(refreshWorkder.created, groupWorker.created),
      builder: (_, data, _) {
        if (_lastRefreshState != null && _lastRefreshState != data) {
          _refreshEpisodes(refreshCounts: true);
        }
        _lastRefreshState = data;
        return FutureBuilder<List<EpisodeBrief>>(
          future: _episodesFuture,
          builder: (context, snapshot) {
            return (snapshot.hasData)
                ? snapshot.data!.isEmpty
                      ? Padding(
                          padding: EdgeInsets.only(top: 150),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: [
                              Icon(
                                LineIcons.alternateCloudDownload,
                                size: 80,
                                color: Colors.grey[500],
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                              ),
                              Text(
                                s.noEpisodeRecent,
                                style: TextStyle(color: Colors.grey[500]),
                              ),
                            ],
                          ),
                        )
                      : NotificationListener<ScrollNotification>(
                          onNotification: (scrollInfo) {
                            if (scrollInfo is ScrollStartNotification &&
                                mounted &&
                                !_scroll) {
                              setState(() => _scroll = true);
                            }
                            if (scrollInfo.metrics.pixels ==
                                    scrollInfo.metrics.maxScrollExtent &&
                                snapshot.data!.length == _top) {
                              if (!_loadMore) {
                                _loadMoreEpisode();
                              }
                            }
                            return true;
                          },
                          child: Stack(
                            children: [
                              ScrollConfiguration(
                                behavior: NoGrowBehavior(),
                                child: CustomScrollView(
                                  key: PageStorageKey<String>('update'),
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  slivers: <Widget>[
                                    SliverToBoxAdapter(
                                      child: SizedBox(height: 40),
                                    ),
                                    EpisodeGrid(
                                      episodes: snapshot.data,
                                      layout: _layout,
                                      initNum: _scroll ? 0 : 12,
                                      multiSelect: _multiSelect,
                                      openPodcast: true,
                                      selectedList: _selectedEpisodes ?? [],
                                      onSelect: (value) => setState(() {
                                        _selectedEpisodes = value;
                                      }),
                                    ),
                                    SliverList(
                                      delegate: SliverChildBuilderDelegate((
                                        context,
                                        index,
                                      ) {
                                        return _loadMore
                                            ? SizedBox(
                                                height: 2,
                                                child:
                                                    LinearProgressIndicator(),
                                              )
                                            : Center();
                                      }, childCount: 1),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                children: [
                                  if (!_multiSelect!)
                                    Container(
                                      height: 40,
                                      color: context.primaryColor,
                                      child: Material(
                                        color: Colors.transparent,
                                        child: Row(
                                          children: <Widget>[
                                            _switchGroupButton(),
                                            Spacer(),
                                            Material(
                                              color: Colors.transparent,
                                              child: IconButton(
                                                tooltip: context.s.refresh,
                                                icon: Icon(
                                                  LineIcons.alternateRedo,
                                                  size: 16,
                                                ),
                                                onPressed: () {
                                                  _updateRssItem();
                                                  Fluttertoast.showToast(
                                                    msg: s.refreshStarted,
                                                    gravity:
                                                        ToastGravity.BOTTOM,
                                                  );
                                                },
                                              ),
                                            ),
                                            _addNewButton(),
                                            Material(
                                              color: Colors.transparent,
                                              child: IconButton(
                                                tooltip: s.hideListenedSetting,
                                                icon: SizedBox(
                                                  width: 30,
                                                  height: 15,
                                                  child: HideListened(
                                                    hideListened:
                                                        _hideListened ?? false,
                                                  ),
                                                ),
                                                onPressed: () {
                                                  setState(() {
                                                    _hideListened =
                                                        !(_hideListened ?? false);
                                                    _refreshEpisodes();
                                                  });
                                                },
                                              ),
                                            ),
                                            Material(
                                              color: Colors.transparent,
                                              child: LayoutButton(
                                                layout: _layout,
                                                onPressed: (layout) =>
                                                    setState(() {
                                                      _layout = layout;
                                                    }),
                                              ),
                                            ),
                                            Material(
                                              color: Colors.transparent,
                                              child: IconButton(
                                                icon: SizedBox(
                                                  width: 20,
                                                  height: 10,
                                                  child: CustomPaint(
                                                    painter: MultiSelectPainter(
                                                      color:
                                                          context.accentColor,
                                                    ),
                                                  ),
                                                ),
                                                onPressed: () {
                                                  setState(() {
                                                    _selectedEpisodes = [];
                                                    _multiSelect = true;
                                                  });
                                                },
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  if (_multiSelect!)
                                    MultiSelectMenuBar(
                                      selectedList: _selectedEpisodes,
                                      onClose: (value) {
                                        setState(() {
                                          if (value) {
                                            _multiSelect = false;
                                          }
                                        });
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        )
                : Center();
          },
        );
      },
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class _MyFavorite extends StatefulWidget {
  @override
  _MyFavoriteState createState() => _MyFavoriteState();
}

class _MyFavoriteState extends State<_MyFavorite>
    with AutomaticKeepAliveClientMixin {
  final _dbHelper = DBHelper();
  late Future<void> _preferencesFuture;
  late Future<List<EpisodeBrief>> _likedFuture;
  bool? _lastEpisodeState;

  Future<void> _loadPreferences() async {
    final results = await Future.wait<dynamic>([
      KeyValueStorage(favLayoutKey).getInt(defaultValue: 1),
      KeyValueStorage(hideListenedKey).getBool(defaultValue: false),
    ]);
    final index = results[0] as int;
    _layout ??= Layout.values[index];
    _hideListened ??= results[1] as bool;
  }

  Future<List<EpisodeBrief>> _getLikedRssItem(
    int top,
    int? sortBy, {
    bool? hideListened,
  }) async {
    await _preferencesFuture;
    final effectiveHideListened = hideListened ?? _hideListened ?? false;
    return _dbHelper.getLikedRssItem(
      top,
      sortBy,
      hideListened: effectiveHideListened,
    );
  }

  void _refreshLiked() {
    _likedFuture = _getLikedRssItem(
      _top,
      _sortBy,
      hideListened: _hideListened,
    );
  }

  Future<void> _loadMoreEpisode() async {
    if (_loadMore || !mounted) return;
    setState(() {
      _loadMore = true;
      _top = _top + 30;
      _refreshLiked();
    });
    await _likedFuture;
    if (mounted) {
      setState(() => _loadMore = false);
    }
  }

  int _top = 90;
  late bool _loadMore;
  Layout? _layout;
  int? _sortBy;
  bool? _hideListened;

  ///Selected episode list.
  List<EpisodeBrief>? _selectedEpisodes;

  ///Toggle for multi-select.
  bool? _multiSelect;

  @override
  void initState() {
    super.initState();
    _loadMore = false;
    _sortBy = 0;
    _multiSelect = false;
    _preferencesFuture = _loadPreferences();
    _likedFuture = _getLikedRssItem(
      _top,
      _sortBy,
      hideListened: _hideListened,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = context.s;
    return Selector<AudioPlayerNotifier, bool>(
      selector: (_, audio) => audio.episodeState,
      builder: (context, episodeState, child) {
        if (_lastEpisodeState != null && _lastEpisodeState != episodeState) {
          _refreshLiked();
        }
        _lastEpisodeState = episodeState;
        return FutureBuilder<List<EpisodeBrief>>(
          future: _likedFuture,
          builder: (context, snapshot) {
            return (snapshot.hasData)
                ? snapshot.data!.isEmpty
                      ? Padding(
                          padding: EdgeInsets.only(top: 150),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: [
                              Icon(
                                LineIcons.heartbeat,
                                size: 80,
                                color: Colors.grey[500],
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                              ),
                              Text(
                                s.noEpisodeFavorite,
                                style: TextStyle(color: Colors.grey[500]),
                              ),
                            ],
                          ),
                        )
                      : NotificationListener<ScrollNotification>(
                          onNotification: (scrollInfo) {
                            if (scrollInfo.metrics.pixels ==
                                    scrollInfo.metrics.maxScrollExtent &&
                                snapshot.data!.length == _top) {
                              if (!_loadMore) {
                                _loadMoreEpisode();
                              }
                            }
                            return true;
                          },
                          child: Stack(
                            children: [
                              ScrollConfiguration(
                                behavior: NoGrowBehavior(),
                                child: CustomScrollView(
                                  key: PageStorageKey<String>('favorite'),
                                  slivers: <Widget>[
                                    SliverToBoxAdapter(
                                      child: SizedBox(height: 40),
                                    ),
                                    EpisodeGrid(
                                      episodes: snapshot.data,
                                      layout: _layout,
                                      initNum: 0,
                                      openPodcast: true,
                                      multiSelect: _multiSelect,
                                      selectedList: _selectedEpisodes ?? [],
                                      onSelect: (value) => setState(() {
                                        _selectedEpisodes = value;
                                      }),
                                    ),
                                    SliverList(
                                      delegate: SliverChildBuilderDelegate((
                                        context,
                                        index,
                                      ) {
                                        return _loadMore
                                            ? SizedBox(
                                                height: 2,
                                                child:
                                                    LinearProgressIndicator(),
                                              )
                                            : Center();
                                      }, childCount: 1),
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                children: [
                                  if (!_multiSelect!)
                                    Container(
                                      height: 40,
                                      color: context.primaryColor,
                                      child: Row(
                                        children: <Widget>[
                                          Material(
                                            color: Colors.transparent,
                                            child: PopupMenuButton<int>(
                                              shape: RoundedRectangleBorder(
                                                borderRadius: BorderRadius.all(
                                                  Radius.circular(10),
                                                ),
                                              ),
                                              elevation: 1,
                                              tooltip: s.homeSubMenuSortBy,
                                              child: Container(
                                                height: 50,
                                                padding: EdgeInsets.symmetric(
                                                  horizontal: 20,
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: <Widget>[
                                                    Text(s.homeSubMenuSortBy),
                                                    Padding(
                                                      padding:
                                                          EdgeInsets.symmetric(
                                                            horizontal: 5,
                                                          ),
                                                    ),
                                                    Icon(
                                                      LineIcons.hourglassStart,
                                                      size: 18,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              itemBuilder: (context) => [
                                                PopupMenuItem(
                                                  value: 0,
                                                  child: Row(
                                                    children: [
                                                      Text(s.updateDate),
                                                      Spacer(),
                                                      if (_sortBy == 0)
                                                        DotIndicator(),
                                                    ],
                                                  ),
                                                ),
                                                PopupMenuItem(
                                                  value: 1,
                                                  child: Row(
                                                    children: [
                                                      Text(s.likeDate),
                                                      Spacer(),
                                                      if (_sortBy == 1)
                                                        DotIndicator(),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                              onSelected: (value) {
                                                if (value == 0 && _sortBy != 0) {
                                                  setState(() {
                                                    _sortBy = 0;
                                                    _refreshLiked();
                                                  });
                                                } else if (value == 1 &&
                                                    _sortBy != 1) {
                                                  setState(() {
                                                    _sortBy = 1;
                                                    _refreshLiked();
                                                  });
                                                }
                                              },
                                            ),
                                          ),
                                          Spacer(),
                                          Material(
                                            color: Colors.transparent,
                                            child: IconButton(
                                              icon: SizedBox(
                                                width: 30,
                                                height: 15,
                                                child: HideListened(
                                                  hideListened:
                                                      _hideListened ?? false,
                                                ),
                                              ),
                                              onPressed: () {
                                                setState(() {
                                                  _hideListened =
                                                      !(_hideListened ?? false);
                                                  _refreshLiked();
                                                });
                                              },
                                            ),
                                          ),
                                          Material(
                                            color: Colors.transparent,
                                            child: LayoutButton(
                                              layout: _layout,
                                              onPressed: (layout) =>
                                                  setState(() {
                                                    _layout = layout;
                                                  }),
                                            ),
                                          ),
                                          Material(
                                            color: Colors.transparent,
                                            child: IconButton(
                                              icon: SizedBox(
                                                width: 20,
                                                height: 10,
                                                child: CustomPaint(
                                                  painter: MultiSelectPainter(
                                                    color: context.accentColor,
                                                  ),
                                                ),
                                              ),
                                              onPressed: () {
                                                setState(() {
                                                  _selectedEpisodes = [];
                                                  _multiSelect = true;
                                                });
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (_multiSelect!)
                                    MultiSelectMenuBar(
                                      selectedList: _selectedEpisodes,
                                      hideFavorite: true,
                                      onClose: (value) {
                                        setState(() {
                                          if (value) {
                                            _multiSelect = false;
                                          }
                                        });
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        )
                : Center();
          },
        );
      },
    );
  }

  @override
  bool get wantKeepAlive => true;
}

class DownloadsTab extends StatefulWidget {
  final DBHelper? dbHelper;
  const DownloadsTab({this.dbHelper, super.key});

  @override
  State<DownloadsTab> createState() => _DownloadsTabState();
}

class _DownloadsTabState extends State<DownloadsTab>
    with AutomaticKeepAliveClientMixin {
  Layout? _layout;
  DownloadSort? _sortBy;
  bool? _hideListened;
  late final DBHelper _dbHelper;
  late final Future<void> _preferences;
  late Future<List<EpisodeBrief>> _episodesFuture;
  String? _lastCompletedSignature;

  Future<void> _loadPreferences() async {
    final results = await Future.wait<dynamic>([
      KeyValueStorage(downloadLayoutKey).getInt(defaultValue: 1),
      KeyValueStorage(downloadSortKey).getInt(),
      KeyValueStorage(hideListenedKey).getBool(defaultValue: false),
    ]);
    final layout = results[0] as int;
    final sort = results[1] as int;
    final hideListened = results[2] as bool;
    _layout ??= layout >= 0 && layout < Layout.values.length
        ? Layout.values[layout]
        : Layout.two;
    _sortBy ??= DownloadSort.fromIndex(sort);
    _hideListened ??= hideListened;
  }

  Future<List<EpisodeBrief>> _getDownloadedEpisodes() async {
    await _preferences;
    if (!mounted) return [];
    return _dbHelper.getDownloadedEpisode(
      _sortBy!.index,
      hideListened: _hideListened!,
    );
  }

  void _setSort(DownloadSort sort) {
    setState(() {
      _sortBy = sort;
      _episodesFuture = _getDownloadedEpisodes();
    });
    KeyValueStorage(downloadSortKey).saveInt(sort.index);
  }

  @override
  void initState() {
    super.initState();
    _dbHelper = widget.dbHelper ?? DBHelper();
    _preferences = _loadPreferences();
    _episodesFuture = _getDownloadedEpisodes();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = context.s;
    return Selector<DownloadState, String>(
      selector: (_, downloader) => downloader.episodeTasks
          .where((task) => task.status == DownloadTaskStatus.complete)
          .map((task) => task.episode?.enclosureUrl ?? '')
          .join('|'),
      builder: (_, completedSignature, _) {
        if (_lastCompletedSignature != null &&
            _lastCompletedSignature != completedSignature) {
          _episodesFuture = _getDownloadedEpisodes();
        }
        _lastCompletedSignature = completedSignature;
        return FutureBuilder<List<EpisodeBrief>>(
          future: _episodesFuture,
        builder: (context, snapshot) {
          var episodes = snapshot.data ?? [];
          return ScrollConfiguration(
            behavior: NoGrowBehavior(),
            child: CustomScrollView(
              key: PageStorageKey<String>('download_list'),
              slivers: <Widget>[
                DownloadList(),
                SliverToBoxAdapter(
                  child: Container(
                    height: 40,
                    color: context.primaryColor,
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Padding(
                            padding: EdgeInsetsDirectional.only(
                              start: 20,
                              end: 8,
                            ),
                            child: Text(
                              s.downloaded,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        PopupMenuButton<DownloadSort>(
                          tooltip: s.homeSubMenuSortBy,
                          icon: Icon(Icons.sort),
                          initialValue: _sortBy ?? DownloadSort.newest,
                          onSelected: _setSort,
                          itemBuilder: (context) => [
                            for (final sort in [
                              DownloadSort.newest,
                              DownloadSort.oldest,
                              DownloadSort.title,
                              DownloadSort.podcast,
                            ])
                              CheckedPopupMenuItem(
                                value: sort,
                                checked:
                                    sort == (_sortBy ?? DownloadSort.newest),
                                child: Text(switch (sort) {
                                  DownloadSort.newest => s.newestFirst,
                                  DownloadSort.oldest => s.oldestFirst,
                                  DownloadSort.title => s.sortEpisodeTitle,
                                  DownloadSort.podcast => s.sortPodcastName,
                                  DownloadSort.size => s.size,
                                }),
                              ),
                          ],
                        ),
                        Material(
                          color: Colors.transparent,
                          child: IconButton(
                            icon: SizedBox(
                              width: 30,
                              height: 15,
                              child: HideListened(
                                hideListened: _hideListened ?? false,
                              ),
                            ),
                            onPressed: () {
                              setState(() {
                                _hideListened = !(_hideListened ?? false);
                                _episodesFuture = _getDownloadedEpisodes();
                              });
                            },
                          ),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: LayoutButton(
                            layout: _layout ?? Layout.one,
                            onPressed: (layout) => setState(() {
                              _layout = layout;
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                episodes.isEmpty
                    ? SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 110),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.start,
                            children: [
                              Icon(
                                LineIcons.download,
                                size: 80,
                                color: Colors.grey[500],
                              ),
                              Padding(
                                padding: EdgeInsets.symmetric(vertical: 10),
                              ),
                              Text(
                                s.noEpisodeDownload,
                                style: TextStyle(color: Colors.grey[500]),
                              ),
                            ],
                          ),
                        ),
                      )
                    : EpisodeGrid(
                        episodes: episodes,
                        layout: _layout,
                        openPodcast: true,
                        initNum: 0,
                      ),
              ],
            ),
          );
          },
        );
      },
    );
  }

  @override
  bool get wantKeepAlive => true;
}
