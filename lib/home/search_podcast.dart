import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' hide SearchDelegate;
import 'package:flutter_html/flutter_html.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:tsacdop/type/search_api/index_podcast.dart';
import 'package:tsacdop/util/cache_manager.dart';
import 'package:webfeed/webfeed.dart';

import '../environment.dart';
import '../local_storage/key_value_storage.dart';
import '../service/search_api.dart';
import '../state/audio_state.dart';
import '../state/podcast_group.dart';
import '../state/search_state.dart';
import '../type/episodebrief.dart';
import '../type/search_api/index_episode.dart';
import '../type/search_api/searchepisodes.dart';
import '../type/search_api/searchpodcast.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_search_delegate.dart';
import '../widgets/custom_widget.dart';
import '../widgets/image_cache_helper.dart';
import 'pocast_discovery.dart';

class MyHomePageDelegate extends SearchDelegate<int?> {
  @override
  final String? searchFieldLabel;
  MyHomePageDelegate({this.searchFieldLabel})
    : super(searchFieldLabel: searchFieldLabel);
  var _searchEngine;
  static Future _getRss(String url) async {
    try {
      final options = BaseOptions(
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 90),
      );
      final response = await Dio(options).get(url);
      return RssFeed.parse(response.data);
    } catch (e) {
      rethrow;
    }
  }

  RegExp rssExp = RegExp(r'^(https?):\/\/(.*)');

  Widget _invalidRss(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        context.s.searchInvalidRss,
        textAlign: TextAlign.center,
        style: context.textTheme.titleLarge?.copyWith(color: context.error),
      ),
    ),
  );

  @override
  void close(BuildContext context, int? result) {
    final searchState = context.read<SearchState>();
    final selectedPodcast = searchState.selectedPodcast;
    if (selectedPodcast != null) {
      searchState.clearSelect();
    } else {
      if (searchState.genre != null) {
        searchState.clearGenre();
      } else {
        searchState.clearList();
        super.close(context, result);
      }
    }
  }

  @override
  ThemeData appBarTheme(BuildContext context) => Theme.of(context);

  @override
  TextStyle get searchFieldStyle => TextStyle(fontSize: 20);

  @override
  Widget buildLeading(BuildContext context) {
    return PopScope<void>(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) close(context, null);
      },
      child: IconButton(
        tooltip: context.s.back,
        splashRadius: 20,
        icon: Icon(
          _getIconData(Theme.of(context).platform),
          color: context.textColor,
        ),
        onPressed: () {
          close(context, 1);
        },
      ),
    );
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return DiscoveryPage(
      onTap: (history) {
        query = history!;
        showResults(context);
      },
    );
  }

  @override
  List<Widget> buildActions(BuildContext context) {
    return <Widget>[
      if (query.isNotEmpty)
        IconButton(
          tooltip: context.s.clear,
          splashRadius: 20,
          icon: const Icon(Icons.clear),
          onPressed: () {
            query = '';
            showResults(context);
          },
        ),
      _SearchPopupMenu(
        onSelected: (searchEngine) {
          _searchEngine = searchEngine;
          showSuggestions(context);
          if (query != '') {
            showResults(context);
          }
        },
      ),
    ];
  }

  @override
  Widget buildResults(BuildContext context) {
    if (query.isEmpty) {
      return DiscoveryPage(
        onTap: (history) {
          query = history!;
          showResults(context);
        },
      );
    } else if (rssExp.stringMatch(query) != null) {
      return FutureBuilder<dynamic>(
        future: _getRss(rssExp.stringMatch(query)!),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _invalidRss(context);
          } else if (snapshot.hasData) {
            return RssResult(
              url: rssExp.stringMatch(query),
              rssFeed: snapshot.data,
            );
          } else {
            return Container(
              padding: EdgeInsets.only(top: 200),
              alignment: Alignment.topCenter,
              child: Platform.isIOS
                  ? CupertinoActivityIndicator()
                  : CircularProgressIndicator(),
            );
          }
        },
      );
    } else {
      switch (_searchEngine) {
        case SearchEngine.listenNotes:
          return _ListenNotesSearch(query: query);
        case SearchEngine.podcastIndex:
          return _PodcastIndexSearch(query: query);
        default:
          return Center();
      }
    }
  }

  static IconData? _getIconData(TargetPlatform platform) {
    switch (platform) {
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return Icons.arrow_back;
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return Icons.arrow_back_ios;
    }
  }
}

class RssResult extends StatefulWidget {
  const RssResult({this.url, this.rssFeed, super.key});
  final RssFeed? rssFeed;
  final String? url;
  @override
  _RssResultState createState() => _RssResultState();
}

class _RssResultState extends State<RssResult> {
  OnlinePodcast? _onlinePodcast;
  late int _loadItems;

  @override
  void initState() {
    var p = widget.rssFeed!;
    _loadItems = 10;
    _onlinePodcast = OnlinePodcast(
      rss: widget.url,
      title: p.title ?? widget.url,
      publisher: p.author ?? "",
      description: p.description ?? "No description for this podcast",
      image: p.itunes?.image?.href ?? p.image?.url ?? "",
      count: p.items!.length,
    );
    super.initState();
  }

  String _formatRssPubDate(BuildContext context, String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final trimmed = raw.trim();
    var parsed = DateTime.tryParse(trimmed);
    if (parsed == null) {
      try {
        parsed = HttpDate.parse(trimmed);
      } on FormatException {
        return trimmed;
      }
    }
    return parsed.millisecondsSinceEpoch.toDate(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final items = widget.rssFeed!.items ?? const <RssItem>[];
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Container(
            color: context.surfaceContainerLow,
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _onlinePodcast!.title!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 10),
                      SubscribeButton(_onlinePodcast),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CachedNetworkImage(
                    height: 104.0,
                    width: 104.0,
                    memCacheWidth: cacheDimension(context, 104),
                    cacheManager: CustomCacheManager(),
                    fit: BoxFit.cover,
                    alignment: Alignment.center,
                    imageUrl: _onlinePodcast!.image!,
                    progressIndicatorBuilder:
                        (context, url, downloadProgress) => Container(
                          height: 104,
                          width: 104,
                          alignment: Alignment.center,
                          color: context.surfaceContainerHighest,
                          child: SizedBox(
                            width: 40,
                            height: 2,
                            child: LinearProgressIndicator(
                              value: downloadProgress.progress,
                            ),
                          ),
                        ),
                    errorWidget: (context, url, error) => Container(
                      width: 104,
                      height: 104,
                      alignment: Alignment.center,
                      color: context.surfaceContainerHighest,
                      child: Icon(
                        Icons.podcasts,
                        color: context.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: context.surfaceContainerLow,
            child: TabBar(
              indicatorColor: context.accentColor,
              labelColor: context.textColor,
              unselectedLabelColor: context.onSurfaceVariant,
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.label,
              tabs: [
                Tab(text: s.homeToprightMenuAbout),
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(s.episode(2)),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: context.accentColor,
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Text(
                          _onlinePodcast!.count.toString(),
                          style: TextStyle(
                            color: context.onPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    Align(
                      alignment: Alignment.topLeft,
                      child: Html(
                        onLinkTap: (url, _, _) {
                          if (url != null) url.launchUrl;
                        },
                        style: {
                          'html': Style(
                            padding: HtmlPaddings.symmetric(horizontal: 16),
                          ),
                          'a': Style(
                            color: context.accentColor,
                            textDecoration: TextDecoration.none,
                          ),
                        },
                        shrinkWrap: true,
                        data: _onlinePodcast!.description,
                      ),
                    ),
                  ],
                ),
                ListView.builder(
                  itemCount: math.min(_loadItems + 1, items.length),
                  itemBuilder: (context, index) {
                    if (index == _loadItems && _loadItems < items.length) {
                      return Container(
                        padding: const EdgeInsets.only(top: 10.0, bottom: 20.0),
                        alignment: Alignment.center,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: context.accentColor),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(context.s.loadMore),
                          onPressed: () => setState(() => _loadItems += 10),
                        ),
                      );
                    }
                    final item = items[index];
                    final pubDateText = _formatRssPubDate(
                      context,
                      item.pubDate,
                    );
                    return ListTile(
                      title: Text(
                        item.title ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: pubDateText.isNotEmpty
                          ? Text(
                              pubDateText,
                              style: TextStyle(color: context.onSurfaceVariant),
                            )
                          : null,
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchPopupMenu extends StatefulWidget {
  final ValueChanged<SearchEngine?>? onSelected;
  const _SearchPopupMenu({this.onSelected});

  @override
  __SearchPopupMenuState createState() => __SearchPopupMenuState();
}

class __SearchPopupMenuState extends State<_SearchPopupMenu> {
  SearchEngine? _searchEngine;

  @override
  void initState() {
    super.initState();
    _searchEngine = SearchEngine.podcastIndex;
    _getSearchEngine();
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<SearchEngine>(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      elevation: 2,
      color: context.surfaceContainerHigh,
      icon: SizedBox(
        height: 25,
        width: 25,
        child: CircleAvatar(
          backgroundImage: _searchEngine == SearchEngine.podcastIndex
              ? const AssetImage('assets/podcastindex_logo.png')
              : const AssetImage('assets/listennotes_logo.png'),
          maxRadius: 25,
        ),
      ),
      onSelected: (searchEngine) {
        widget.onSelected?.call(searchEngine);
        setState(() {
          _searchEngine = searchEngine;
        });
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: SearchEngine.podcastIndex,
          child: Row(
            children: <Widget>[
              const Expanded(child: Text('Podcastindex')),
              if (_searchEngine == SearchEngine.podcastIndex)
                const DotIndicator(),
            ],
          ),
        ),
        if (environment['apiKey'] != '')
          PopupMenuItem(
            value: SearchEngine.listenNotes,
            child: Row(
              children: <Widget>[
                const Expanded(child: Text('ListenNotes')),
                if (_searchEngine == SearchEngine.listenNotes)
                  const DotIndicator(),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _getSearchEngine() async {
    final storage = KeyValueStorage(searchEngineKey);
    final index = await storage.getInt();
    if (!mounted) return;
    final resolvedIndex = index.clamp(0, SearchEngine.values.length - 1);
    setState(() => _searchEngine = SearchEngine.values[resolvedIndex]);
    widget.onSelected?.call(_searchEngine);
  }
}

class _ListenNotesSearch extends StatefulWidget {
  final String query;
  const _ListenNotesSearch({required this.query});

  @override
  __ListenNotesSearchState createState() => __ListenNotesSearchState();
}

class __ListenNotesSearchState extends State<_ListenNotesSearch> {
  final List<OnlinePodcast> _podcastList = [];
  int? _nextOffset = 0;
  int? _offset;
  bool _loading = false;
  bool _loadError = false;
  late Future<List<OnlinePodcast>> _searchFuture;

  @override
  void initState() {
    super.initState();
    _searchFuture = _getListenNotesList(widget.query, _nextOffset);
  }

  Future<void> _saveHistory(String query) async {
    final storage = KeyValueStorage(searchHistoryKey);
    final history = await storage.getStringList();
    if (!history.contains(query)) {
      if (history.length >= 6) {
        history.removeLast();
      }
      history.insert(0, query);
      await storage.saveStringList(history);
    }
  }

  Future<List<OnlinePodcast>> _getListenNotesList(
    String searchText,
    int? nextOffset,
  ) async {
    if (nextOffset == 0) _saveHistory(searchText);
    final searchEngine = ListenNotesSearch();
    SearchPodcast<dynamic>? searchResult;
    try {
      searchResult = await searchEngine.searchPodcasts(
        searchText: searchText,
        nextOffset: nextOffset,
      );
    } catch (e) {
      _loadError = true;
      _loading = false;
      return [];
    }
    if (searchResult == null) {
      _loadError = true;
      _loading = false;
      return [];
    }
    _offset = searchResult.nextOffset;
    var searchList = <OnlinePodcast>[
      ...?searchResult.results?.cast<OnlinePodcast>(),
    ];
    _podcastList.addAll(searchList);
    _loading = false;
    return _podcastList;
  }

  @override
  Widget build(BuildContext context) {
    return PodcastSlideup(
      searchEngine: SearchEngine.listenNotes,
      child: FutureBuilder<List<OnlinePodcast>>(
        future: _searchFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return Container(
              padding: EdgeInsets.only(top: 200),
              alignment: Alignment.topCenter,
              child: Platform.isIOS
                  ? CupertinoActivityIndicator()
                  : CircularProgressIndicator(),
            );
          }
          if (snapshot.data!.isEmpty) {
            if (_loadError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Network error.',
                    style: context.textTheme.titleLarge?.copyWith(
                      color: context.error,
                    ),
                  ),
                ),
              );
            } else {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No result.',
                    style: context.textTheme.titleLarge?.copyWith(
                      color: context.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }
          }
          var content = snapshot.data!;
          return CustomScrollView(
            slivers: [
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  return SearchResult(onlinePodcast: content[index]);
                }, childCount: content.length),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Center(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: context.accentColor),
                        disabledForegroundColor: context.accentColor.withValues(
                          alpha: 0.38,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _loading
                          ? null
                          : () => setState(() {
                              _loading = true;
                              _nextOffset = _offset;
                              _searchFuture = _getListenNotesList(
                                widget.query,
                                _nextOffset,
                              );
                            }),
                      child: _loading
                          ? SizedBox(
                              height: 18,
                              width: 18,
                              child: Platform.isIOS
                                  ? const CupertinoActivityIndicator()
                                  : const CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                            )
                          : Text(context.s.loadMore),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                    child: Text(
                      'Powered by ListenNotes',
                      style: GoogleFonts.quicksand(
                        color: context.onSurfaceVariant,
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PodcastIndexSearch extends StatefulWidget {
  final String? query;
  const _PodcastIndexSearch({this.query});

  @override
  __PodcastIndexSearchState createState() => __PodcastIndexSearchState();
}

class __PodcastIndexSearchState extends State<_PodcastIndexSearch> {
  late int _limit;
  late bool _loading;
  late bool _loadError;
  late Future<List<OnlinePodcast?>> _searchFuture;
  List<OnlinePodcast?> _podcastList = [];
  final _searchEngine = PodcastsIndexSearch();

  Future<void> _saveHistory(String query) async {
    final storage = KeyValueStorage(searchHistoryKey);
    final history = await (storage.getStringList() as FutureOr<List<String?>>);
    if (!history.contains(query)) {
      if (history.length >= 6) {
        history.removeLast();
      }
      history.insert(0, query);
      await storage.saveStringList(history);
    }
  }

  @override
  void initState() {
    super.initState();
    _loading = false;
    _loadError = false;
    _limit = 10;
    final query = widget.query ?? '';
    _searchFuture = query.isEmpty
        ? Future.value(const <OnlinePodcast?>[])
        : _getPodcatsIndexList(query, limit: _limit);
  }

  Future<List<OnlinePodcast?>> _getPodcatsIndexList(
    String searchText, {
    int? limit,
  }) async {
    if (_limit == 10) _saveHistory(searchText);
    PodcastIndexSearchResult<dynamic> searchResult;
    try {
      searchResult = await _searchEngine.searchPodcasts(
        searchText: searchText,
        limit: limit,
      );
    } catch (e) {
      _loadError = true;
      _loading = false;
      return [];
    }
    var list = searchResult.feeds?.cast() ?? const [];
    _podcastList = <OnlinePodcast?>[
      for (var podcast in list) podcast.toOnlinePodcast,
    ];
    _loading = false;
    return _podcastList;
  }

  @override
  Widget build(BuildContext context) {
    final query = widget.query ?? '';
    return PodcastSlideup(
      searchEngine: SearchEngine.podcastIndex,
      child: FutureBuilder<List<OnlinePodcast?>>(
        future: _searchFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return Center(
              child: Platform.isIOS
                  ? const CupertinoActivityIndicator()
                  : const CircularProgressIndicator(),
            );
          }
          final content = snapshot.data!;
          if (content.isEmpty) {
            if (_loadError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Network error.',
                    style: context.textTheme.titleLarge?.copyWith(
                      color: context.error,
                    ),
                  ),
                ),
              );
            } else {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'No result found.',
                    style: context.textTheme.titleLarge?.copyWith(
                      color: context.onSurfaceVariant,
                    ),
                  ),
                ),
              );
            }
          }
          return CustomScrollView(
            slivers: [
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  return SearchResult(onlinePodcast: content[index]);
                }, childCount: content.length),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Center(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: context.accentColor),
                        disabledForegroundColor: context.accentColor.withValues(
                          alpha: 0.38,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _loading || query.isEmpty
                          ? null
                          : () => setState(() {
                              _loading = true;
                              _limit += 10;
                              _searchFuture = _getPodcatsIndexList(
                                query,
                                limit: _limit,
                              );
                            }),
                      child: _loading
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(context.s.loadMore),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Center(
                    child: Text(
                      'Powered by PODCASTINDEX',
                      style: GoogleFonts.quicksand(
                        color: context.onSurfaceVariant,
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class SearchResult extends StatelessWidget {
  final OnlinePodcast? onlinePodcast;
  const SearchResult({this.onlinePodcast, super.key});

  @override
  Widget build(BuildContext context) {
    final searchState = context.read<SearchState>();
    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          onTap: () {
            searchState.selectedPodcast = onlinePodcast;
          },
          leading: ClipRRect(
            borderRadius: BorderRadius.circular(25.0),
            child: CachedNetworkImage(
              height: 50.0,
              width: 50.0,
              memCacheWidth: cacheDimension(context, 50),
              fit: BoxFit.cover,
              alignment: Alignment.center,
              imageUrl: onlinePodcast!.image ?? '',
              progressIndicatorBuilder: (context, url, downloadProgress) =>
                  Container(
                    height: 50,
                    width: 50,
                    alignment: Alignment.center,
                    color: context.surfaceContainerHighest,
                    child: SizedBox(
                      width: 20,
                      height: 2,
                      child: LinearProgressIndicator(
                        value: downloadProgress.progress,
                      ),
                    ),
                  ),
              errorWidget: (context, url, error) => Container(
                width: 50,
                height: 50,
                alignment: Alignment.center,
                color: context.surfaceContainerHighest,
                child: Icon(
                  Icons.podcasts,
                  color: context.onSurfaceVariant,
                ),
              ),
            ),
          ),
          title: Text(
            onlinePodcast!.title ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          subtitle: Text(
            onlinePodcast!.publisher ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.onSurfaceVariant,
            ),
          ),
          trailing: SubscribeButton(onlinePodcast),
        ),
      ],
    );
  }
}

/// Search podcast detail widget
class SearchResultDetail extends StatefulWidget {
  const SearchResultDetail(
    this.onlinePodcast, {
    this.maxHeight,
    this.isSubscribed,
    this.searchEngine,
    super.key,
  });
  final OnlinePodcast onlinePodcast;
  final double? maxHeight;
  final bool? isSubscribed;
  final SearchEngine? searchEngine;
  @override
  _SearchResultDetailState createState() => _SearchResultDetailState();
}

enum SlideDirection { up, down }

class _SearchResultDetailState extends State<SearchResultDetail>
    with SingleTickerProviderStateMixin {
  late double _maxHeight;
  late double _minHeight;
  late double _currentHeight;
  double _dragStartDy = 0;
  double _dragStartHeight = 0;
  double _move = 0;
  SlideDirection _slideDirection = SlideDirection.up;

  late AnimationController _controller;
  late Animation<double> _animation;

  /// Search offset.
  int? _nextEpisdoeDate = DateTime.now().millisecondsSinceEpoch;

  /// Search result.
  final List<OnlineEpisode> _episodeList = [];

  late Future<List<OnlineEpisode>> _searchFuture;

  /// Episodes list load more.
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _searchFuture = widget.searchEngine == SearchEngine.listenNotes
        ? _getListenNotesEpisodes(
            id: widget.onlinePodcast.id,
            nextEpisodeDate: _nextEpisdoeDate,
          )
        : _getIndexEpisodes(id: widget.onlinePodcast.rss);
    _maxHeight = math.max(widget.maxHeight ?? 500.0, 200.0);
    _minHeight = (_maxHeight * 0.55).clamp(180.0, _maxHeight);
    _currentHeight = _minHeight;
    _controller =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 220),
        )..addListener(() {
          if (mounted) {
            setState(() {
              _currentHeight = _animation.value.clamp(0.0, _maxHeight);
            });
          }
        });
    _animateTo(from: 0.0, to: _minHeight);
  }

  @override
  void didUpdateWidget(covariant SearchResultDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    final updatedMax = math.max(widget.maxHeight ?? 500.0, 200.0);
    if (updatedMax != _maxHeight) {
      _maxHeight = updatedMax;
      _minHeight = (_maxHeight * 0.55).clamp(180.0, _maxHeight);
      _currentHeight = _currentHeight.clamp(0.0, _maxHeight);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _animateTo({
    required double from,
    required double to,
    VoidCallback? onComplete,
  }) {
    final clampedFrom = from.clamp(0.0, _maxHeight);
    final clampedTo = to.clamp(0.0, _maxHeight);
    _animation = Tween<double>(begin: clampedFrom, end: clampedTo).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _controller.forward(from: 0.0).whenCompleteOrCancel(() {
      if (mounted && onComplete != null) {
        onComplete();
      }
    });
  }

  Future<List<OnlineEpisode>> _getListenNotesEpisodes({
    String? id,
    int? nextEpisodeDate,
  }) async {
    final searchEngine = ListenNotesSearch();
    final searchResult = await searchEngine.fetchEpisode(
      id: id,
      nextEpisodeDate: nextEpisodeDate,
    );
    if (searchResult == null) {
      _loading = false;
      return _episodeList;
    }
    _nextEpisdoeDate = searchResult.nextEpisodeDate;
    _episodeList.addAll(
      searchResult.episodes?.whereType<OnlineEpisode>() ?? const [],
    );
    _loading = false;
    return List<OnlineEpisode>.from(_episodeList);
  }

  Future<List<OnlineEpisode>> _getIndexEpisodes({String? id}) async {
    if (id == null || id.isEmpty) {
      _loading = false;
      return _episodeList;
    }
    final searchEngine = PodcastsIndexSearch();
    final searchResult = await searchEngine.fetchEpisode(rssUrl: id);
    final episodes =
        searchResult.items?.whereType<IndexEpisode>() ?? const <IndexEpisode>[];
    for (final episode in episodes) {
      _episodeList.add(episode.toOnlineEpisode);
    }
    _loading = false;
    return List<OnlineEpisode>.from(_episodeList);
  }

  void _start(DragStartDetails event) {
    _controller.stop();
    _dragStartDy = event.globalPosition.dy;
    _dragStartHeight = _currentHeight;
    _move = 0;
  }

  void _update(DragUpdateDetails event) {
    _move = _dragStartDy - event.globalPosition.dy;
    _slideDirection = _move >= 0 ? SlideDirection.up : SlideDirection.down;
    setState(() {
      _currentHeight = (_dragStartHeight + _move).clamp(0.0, _maxHeight);
    });
  }

  void _end() {
    if (_slideDirection == SlideDirection.up) {
      final target = _move > 24 ? _maxHeight : _minHeight;
      _animateTo(from: _currentHeight, to: target);
    } else {
      if (_currentHeight < _minHeight * 0.65) {
        _animateTo(
          from: _currentHeight,
          to: 0.0,
          onComplete: () => context.read<SearchState>().clearSelect(),
        );
      } else if (_move < -50 && _currentHeight > _minHeight) {
        _animateTo(from: _currentHeight, to: _minHeight);
      } else {
        final target = _currentHeight > (_minHeight + _maxHeight) / 2
            ? _maxHeight
            : _minHeight;
        _animateTo(from: _currentHeight, to: target);
      }
    }
  }

  Widget _episodesList() {
    final isExpanded = _currentHeight >= _maxHeight - 2;
    return FutureBuilder<List<OnlineEpisode>>(
      future: _searchFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.s.updateFailed,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.onSurfaceVariant,
                ),
              ),
            ),
          );
        }
        if (snapshot.hasData) {
          final content = snapshot.data!;
          final canLoadMore = widget.searchEngine == SearchEngine.listenNotes;
          return ListView.builder(
            physics: isExpanded ? null : const NeverScrollableScrollPhysics(),
            itemCount: content.length + (canLoadMore ? 1 : 0),
            itemBuilder: (context, index) {
              if (index == content.length) {
                return Container(
                  padding: const EdgeInsets.only(top: 10.0, bottom: 24.0),
                  alignment: Alignment.center,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: context.accentColor),
                      disabledForegroundColor: context.accentColor.withValues(
                        alpha: 0.38,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _loading
                        ? null
                        : () {
                            setState(() {
                              _loading = true;
                              _searchFuture = _getListenNotesEpisodes(
                                id: widget.onlinePodcast.id,
                                nextEpisodeDate: _nextEpisdoeDate,
                              );
                            });
                          },
                    child: _loading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(context.s.loadMore),
                  ),
                );
              }
              final episode = content[index];
              final duration = episode.length ?? 0;
              final published = episode.pubDate?.toDate(context) ?? '';
              return ListTile(
                title: Text(
                  episode.title ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                tileColor: Colors.transparent,
                subtitle: Text(
                  duration == 0
                      ? published
                      : '${duration.toTime} · $published',
                  style: TextStyle(
                    color: context.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                trailing: Selector<AudioPlayerNotifier, EpisodeBrief?>(
                  selector: (_, audio) => audio.episode,
                  builder: (_, currentEpisode, _) {
                    if (currentEpisode != null &&
                        currentEpisode.enclosureUrl == episode.audio) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: SizedBox(
                          width: 20,
                          height: 15,
                          child: WaveLoader(color: context.accentColor),
                        ),
                      );
                    }
                    return TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: context.accentColor,
                        overlayColor: context.accentColor.withValues(
                          alpha: 0.12,
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      child: Text(context.s.play.toUpperCase()),
                      onPressed: () {
                        context.read<AudioPlayerNotifier>().episodeLoad(
                          episode.toEpisode,
                          fromSearch: true,
                        );
                      },
                    );
                  },
                ),
              );
            },
          );
        }
        return const Center(child: CircularProgressIndicator());
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final interval = widget.onlinePodcast.interval?.toInterval(context) ?? '';
    final latestPublication =
        widget.onlinePodcast.latestPubDate?.toDate(context) ?? '';
    final metadata = [
      if (interval.isNotEmpty) interval,
      if (latestPublication.isNotEmpty) latestPublication,
    ].join(' · ');
    final imageUrl = widget.onlinePodcast.image;
    final sheetHeight = _currentHeight.clamp(0.0, _maxHeight);
    final isExpanded = sheetHeight >= _maxHeight - 2;
    return GestureDetector(
      onVerticalDragStart: _start,
      onVerticalDragUpdate: _update,
      onVerticalDragEnd: (_) => _end(),
      child: SizedBox(
        height: sheetHeight,
        child: Material(
          color: context.surfaceContainerLow,
          elevation: 8,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: DefaultTabController(
            length: 2,
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxHeight < 24) {
                  return const SizedBox.shrink();
                }
                return Column(
                  children: [
                    // Drag handle + close button
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                      child: Row(
                        children: [
                          const SizedBox(width: 40),
                          Expanded(
                            child: Center(
                              child: Container(
                                width: 36,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: context.outlineVariant,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: MaterialLocalizations.of(
                              context,
                            ).closeButtonTooltip,
                            visualDensity: VisualDensity.compact,
                            icon: Icon(
                              Icons.close,
                              size: 20,
                              color: context.onSurfaceVariant,
                            ),
                            onPressed: () =>
                                context.read<SearchState>().clearSelect(),
                          ),
                        ],
                      ),
                    ),
                    Flexible(
                      flex: 0,
                      child: SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 0, 16, 12),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          widget.onlinePodcast.title ?? '',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style:
                                              context.textTheme.headlineSmall,
                                        ),
                                        if (metadata.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            metadata,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: context.textTheme.bodySmall
                                                ?.copyWith(
                                                  color:
                                                      context.onSurfaceVariant,
                                                ),
                                          ),
                                        ],
                                        const SizedBox(height: 10),
                                        SubscribeButton(widget.onlinePodcast),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child:
                                        imageUrl != null && imageUrl.isNotEmpty
                                        ? CachedNetworkImage(
                                            height: 96.0,
                                            width: 96.0,
                                            memCacheWidth: cacheDimension(
                                              context,
                                              96,
                                            ),
                                            fit: BoxFit.cover,
                                            alignment: Alignment.center,
                                            imageUrl: imageUrl,
                                            fadeInDuration: Duration.zero,
                                            placeholderFadeInDuration:
                                                Duration.zero,
                                            progressIndicatorBuilder:
                                                (
                                                  context,
                                                  url,
                                                  downloadProgress,
                                                ) => Container(
                                                  height: 96,
                                                  width: 96,
                                                  alignment: Alignment.center,
                                                  color: context
                                                      .surfaceContainerHighest,
                                                  child: SizedBox(
                                                    width: 36,
                                                    height: 2,
                                                    child:
                                                        LinearProgressIndicator(
                                                          value:
                                                              downloadProgress
                                                                  .progress,
                                                        ),
                                                  ),
                                                ),
                                            errorWidget:
                                                (context, url, error) =>
                                                    Container(
                                                      width: 96,
                                                      height: 96,
                                                      alignment:
                                                          Alignment.center,
                                                      color: context
                                                          .surfaceContainerHighest,
                                                      child: Icon(
                                                        Icons.podcasts,
                                                        color: context
                                                            .onSurfaceVariant,
                                                      ),
                                                    ),
                                          )
                                        : Container(
                                            width: 96,
                                            height: 96,
                                            alignment: Alignment.center,
                                            color:
                                                context.surfaceContainerHighest,
                                            child: Icon(
                                              Icons.podcasts,
                                              color: context.onSurfaceVariant,
                                            ),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                            TabBar(
                              indicatorColor: context.accentColor,
                              labelColor: context.textColor,
                              unselectedLabelColor: context.onSurfaceVariant,
                              indicatorWeight: 3,
                              indicatorSize: TabBarIndicatorSize.label,
                              tabs: [
                                Tab(text: s.homeToprightMenuAbout),
                                Tab(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(s.episode(2)),
                                      if ((widget.onlinePodcast.count ?? 0) >
                                          0) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: context.accentColor,
                                            borderRadius: BorderRadius.circular(
                                              100,
                                            ),
                                          ),
                                          child: Text(
                                            widget.onlinePodcast.count
                                                .toString(),
                                            style: TextStyle(
                                              color: context.onPrimary,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: Container(
                        color: context.background,
                        child: TabBarView(
                          children: [
                            ListView(
                              physics: isExpanded
                                  ? null
                                  : const NeverScrollableScrollPhysics(),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              children: [
                                Html(
                                  onLinkTap: (url, _, _) {
                                    if (url != null) url.launchUrl;
                                  },
                                  style: {
                                    'html': Style(
                                      padding: HtmlPaddings.symmetric(
                                        horizontal: 16,
                                      ),
                                    ),
                                    'a': Style(color: context.accentColor),
                                  },
                                  shrinkWrap: true,
                                  data: widget.onlinePodcast.description ?? '',
                                ),
                              ],
                            ),
                            _episodesList(),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class SubscribeButton extends StatelessWidget {
  const SubscribeButton(this.onlinePodcast, {super.key});
  final OnlinePodcast? onlinePodcast;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    void subscribePodcast(OnlinePodcast podcast) {
      final item = SubscribeItem(
        podcast.rss,
        podcast.title,
        imgUrl: podcast.image,
        group: 'Home',
      );
      context.read<GroupList>().setSubscribeItem(item);
      context.read<SearchState>().addPodcast(podcast);
    }

    return Selector<SearchState, bool>(
      selector: (_, searchState) => searchState.isSubscribed(onlinePodcast),
      builder: (context, subscribed, _) {
        if (!subscribed) {
          return OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: context.accentColor,
              side: BorderSide(color: context.accentColor),
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: const StadiumBorder(),
            ),
            onPressed: onlinePodcast == null
                ? null
                : () {
                    Fluttertoast.showToast(
                      msg: s.podcastSubscribed,
                      gravity: ToastGravity.BOTTOM,
                    );
                    subscribePodcast(onlinePodcast!);
                  },
            child: Text(
              s.subscribe,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          );
        }
        return FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            disabledBackgroundColor: context.surfaceContainerHighest,
            disabledForegroundColor: context.onSurfaceVariant,
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Icons.check, size: 15),
          label: Text(
            s.subscribe,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          onPressed: null,
        );
      },
    );
  }
}

class PodcastSlideup extends StatelessWidget {
  const PodcastSlideup({this.child, this.searchEngine, super.key});
  final Widget? child;
  final SearchEngine? searchEngine;

  @override
  Widget build(BuildContext context) {
    return Consumer<SearchState>(
      builder: (_, searchState, _) {
        final selectedPodcast = searchState.selectedPodcast;
        final subscribed = searchState.subscribedList;
        return Stack(
          alignment: Alignment.bottomCenter,
          children: [
            child!,
            if (selectedPodcast != null)
              Positioned.fill(
                child: GestureDetector(
                  onTap: searchState.clearSelect,
                  child: Container(color: Colors.black54),
                ),
              ),
            if (selectedPodcast != null)
              LayoutBuilder(
                builder: (context, constraints) => SearchResultDetail(
                  selectedPodcast,
                  maxHeight: constraints.maxHeight,
                  isSubscribed: subscribed.contains(selectedPodcast),
                  searchEngine: searchEngine,
                ),
              ),
          ],
        );
      },
    );
  }
}

class PodcastAvatar extends StatelessWidget {
  const PodcastAvatar(this.podcast, {super.key});
  final OnlinePodcast podcast;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      width: 56,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28.0),
        child: CachedNetworkImage(
          height: 56.0,
          width: 56.0,
          memCacheWidth: cacheDimension(context, 56),
          fit: BoxFit.cover,
          alignment: Alignment.center,
          imageUrl: podcast.image ?? '',
          cacheManager: CustomCacheManager(),
          placeholderFadeInDuration: Duration.zero,
          progressIndicatorBuilder: (context, url, downloadProgress) =>
              Container(
                height: 56,
                width: 56,
                alignment: Alignment.center,
                color: context.surfaceContainerHighest,
                child: SizedBox(
                  width: 20,
                  height: 2,
                  child: LinearProgressIndicator(
                    value: downloadProgress.progress,
                  ),
                ),
              ),
          errorWidget: (context, url, error) => Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            color: context.surfaceContainerHighest,
            child: Icon(Icons.podcasts, color: context.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}
