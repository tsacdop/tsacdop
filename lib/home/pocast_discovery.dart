import 'dart:async';

import 'package:flutter/material.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';

import '../environment.dart';
import '../local_storage/key_value_storage.dart';
import '../service/search_api.dart';
import '../state/search_state.dart';
import '../type/search_api/search_genre.dart';
import '../type/search_api/searchpodcast.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';
import 'search_podcast.dart';

class DiscoveryPage extends StatefulWidget {
  const DiscoveryPage({this.onTap, super.key});
  final ValueChanged<String?>? onTap;
  @override
  DiscoveryPageState createState() => DiscoveryPageState();
}

class DiscoveryPageState extends State<DiscoveryPage> {
  Genre? _selectedGenre;
  Genre? get selectedGenre => _selectedGenre;
  final List<OnlinePodcast> _podcastList = [];
  late Future<List<OnlinePodcast>> _searchTopPodcast;
  late Future<bool> _getIfHideDiscovery;
  late Future<List<String?>?> _historyFuture;

  @override
  void initState() {
    super.initState();
    _searchTopPodcast = _getTopPodcasts(page: 1);
    _getIfHideDiscovery = _getHideDiscovery();
    _historyFuture = _getSearchHistory();
  }

  void _retryTopPodcasts() {
    setState(() {
      _podcastList.clear();
      _searchTopPodcast = _getTopPodcasts(page: 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _getIfHideDiscovery,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(
            child: SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          );
        } else if (snapshot.data! || environment['apiKey'] == '') {
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _historyList(),
                  SizedBox(
                    height: 150,
                    child: Center(
                      child: Icon(
                        Icons.search,
                        size: 72,
                        color: context.onSurfaceVariant.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 48,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          LineIcons.microphone,
                          size: 28,
                          color: context.accentColor,
                        ),
                        const SizedBox(width: 44),
                        Icon(
                          LineIcons.broadcastTower,
                          size: 28,
                          color: context.colorScheme.secondary,
                        ),
                        const SizedBox(width: 44),
                        Icon(
                          LineIcons.rssSquare,
                          size: 28,
                          color: context.colorScheme.tertiary,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(36, 20, 36, 20),
                    child: Center(
                      child: Text(
                        context.s.searchHelper,
                        textAlign: TextAlign.center,
                        style: context.textTheme.titleMedium?.copyWith(
                          color: context.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        } else {
          return PodcastSlideup(
            searchEngine: SearchEngine.listenNotes,
            child: Selector<SearchState, Genre?>(
              selector: (_, searchState) => searchState.genre,
              builder: (_, genre, _) => IndexedStack(
                index: genre == null ? 0 : 1,
                children: [
                  SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _historyList(),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text(
                              'Top Podcasts',
                              style: context.textTheme.titleLarge?.copyWith(
                                color: context.accentColor,
                              ),
                            ),
                          ),
                          FutureBuilder<List<OnlinePodcast>>(
                            future: _searchTopPodcast,
                            builder: (context, snapshot) {
                              if (snapshot.hasError) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 16,
                                  ),
                                  child: Material(
                                    color: context.primaryColor,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      side: BorderSide(
                                        color: context.outlineVariant
                                            .withValues(alpha: 0.5),
                                      ),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.wifi_off_rounded,
                                            color: context.onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Text(
                                              context.s.updateFailed,
                                              style: context
                                                  .textTheme
                                                  .bodyMedium
                                                  ?.copyWith(
                                                    color: context
                                                        .onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: _retryTopPodcasts,
                                            child: Text(context.s.refresh),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }
                              if (snapshot.hasData && snapshot.data!.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              final isLoading = !snapshot.hasData;
                              return SizedBox(
                                height: 224,
                                child: ScrollConfiguration(
                                  behavior: NoGrowBehavior(),
                                  child: ListView.separated(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    addAutomaticKeepAlives: true,
                                    scrollDirection: Axis.horizontal,
                                    itemCount: isLoading
                                        ? 4
                                        : snapshot.data!.length,
                                    separatorBuilder: (_, _) =>
                                        const SizedBox(width: 12),
                                    itemBuilder: (context, index) {
                                      if (isLoading) {
                                        return _loadTopPodcasts();
                                      }
                                      final podcast = snapshot.data![index];
                                      return _podcastCard(
                                        podcast,
                                        onTap: () {
                                          context
                                                  .read<SearchState>()
                                                  .selectedPodcast =
                                              podcast;
                                          widget.onTap?.call('');
                                        },
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                            child: Text(
                              'Categories',
                              style: context.textTheme.titleLarge?.copyWith(
                                color: context.accentColor,
                              ),
                            ),
                          ),
                          Column(
                            children: genres
                                .map<Widget>(
                                  (e) => ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    onTap: () {
                                      widget.onTap?.call('');
                                      context.read<SearchState>().setGenre = e;
                                    },
                                    title: Text(
                                      e.name!,
                                      style: context.textTheme.titleMedium,
                                    ),
                                    trailing: Icon(
                                      Icons.chevron_right,
                                      color: context.onSurfaceVariant,
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                          SizedBox(
                            height: 44,
                            child: Center(
                              child: Image(
                                image: context.brightness == Brightness.light
                                    ? const AssetImage('assets/listennotes.png')
                                    : const AssetImage(
                                        'assets/listennotes_light.png',
                                      ),
                                height: 15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  genre == null
                      ? const SizedBox.shrink()
                      : _TopPodcastList(genre: genre),
                ],
              ),
            ),
          );
        }
      },
    );
  }

  Widget _loadTopPodcasts() => Material(
    color: context.primaryColor,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: context.outlineVariant.withValues(alpha: 0.4)),
    ),
    clipBehavior: Clip.antiAlias,
    child: SizedBox(
      width: 140,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const SizedBox(height: 4),
            Container(
              height: 56,
              width: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.surfaceContainerHighest,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 96,
                  height: 12,
                  decoration: BoxDecoration(
                    color: context.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 64,
                  height: 12,
                  decoration: BoxDecoration(
                    color: context.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
            Container(
              height: 32,
              width: 96,
              decoration: BoxDecoration(
                color: context.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _historyList() => FutureBuilder<List<String?>?>(
    future: _historyFuture,
    initialData: const [],
    builder: (context, snapshot) {
      if (snapshot.hasData && snapshot.data!.isNotEmpty) {
        final history = snapshot.data!.whereType<String>().where(
          (e) => e.isNotEmpty,
        );
        if (history.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ...history.map<Widget>(
                (e) => ActionChip(
                  avatar: Icon(
                    Icons.history,
                    size: 16,
                    color: context.onSurfaceVariant,
                  ),
                  label: Text(
                    e,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: context.onSurface),
                  ),
                  backgroundColor: context.surfaceContainerHigh,
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  onPressed: () => widget.onTap?.call(e),
                ),
              ),
              ActionChip(
                avatar: Icon(
                  Icons.delete_outline_rounded,
                  size: 16,
                  color: context.onSurfaceVariant,
                ),
                label: Text(
                  context.s.clear,
                  style: TextStyle(color: context.onSurfaceVariant),
                ),
                backgroundColor: context.surfaceContainerLow,
                side: BorderSide(
                  color: context.outlineVariant.withValues(alpha: 0.6),
                ),
                shape: const StadiumBorder(),
                onPressed: () async {
                  await KeyValueStorage(searchHistoryKey).clearList();
                  if (mounted) {
                    setState(() {
                      _historyFuture = _getSearchHistory();
                    });
                  }
                },
              ),
            ],
          ),
        );
      }
      return const SizedBox.shrink();
    },
  );

  Widget _podcastCard(OnlinePodcast podcast, {VoidCallback? onTap}) {
    return Material(
      color: context.primaryColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: context.outlineVariant.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 140,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox(height: 2),
                PodcastAvatar(podcast),
                const SizedBox(height: 8),
                Expanded(
                  child: Center(
                    child: Text(
                      podcast.title ?? '',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SubscribeButton(podcast),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<List<String?>?> _getSearchHistory() {
    final storage = KeyValueStorage(searchHistoryKey);
    return storage.getStringList();
  }

  void backToHome() {
    setState(() {
      _selectedGenre = null;
    });
  }

  Future<List<OnlinePodcast>> _getTopPodcasts({int? page}) async {
    if (environment['apiKey'] == '') return [];
    final searchEngine = ListenNotesSearch();
    final searchResult = await searchEngine.fetchBestPodcast(
      genre: '',
      page: page,
    );
    if (searchResult?.podcasts == null) {
      throw StateError('Failed to fetch top podcasts');
    }
    final podcastTopList = [
      for (final p in searchResult!.podcasts!) p.toOnlinePodcast,
    ];
    _podcastList.addAll(podcastTopList.cast());
    return List<OnlinePodcast>.from(_podcastList);
  }

  Future<bool> _getHideDiscovery() async {
    final storage = KeyValueStorage(hidePodcastDiscoveryKey);
    return await storage.getBool(defaultValue: false);
  }
}

class _TopPodcastList extends StatefulWidget {
  final Genre? genre;
  const _TopPodcastList({this.genre});

  @override
  __TopPodcastListState createState() => __TopPodcastListState();
}

class __TopPodcastListState extends State<_TopPodcastList> {
  final List<OnlinePodcast> _podcastList = [];
  Future<List<OnlinePodcast>>? _searchFuture;
  bool _loading = false;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _page = 1;
    if (widget.genre != null) {
      _searchFuture = _getTopPodcasts(genre: widget.genre!, page: _page);
    }
  }

  void _retry() {
    if (widget.genre == null) return;
    setState(() {
      _loading = false;
      _page = 1;
      _podcastList.clear();
      _searchFuture = _getTopPodcasts(genre: widget.genre!, page: _page);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: FutureBuilder<List<OnlinePodcast>>(
        future: _searchFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.wifi_off_rounded,
                      size: 48,
                      color: context.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      context.s.updateFailed,
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodyLarge?.copyWith(
                        color: context.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.tonal(
                      onPressed: _retry,
                      child: Text(context.s.refresh),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final content = snapshot.data!;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
                  child: Text(
                    widget.genre!.name!,
                    style: context.textTheme.titleLarge?.copyWith(
                      color: context.accentColor,
                    ),
                  ),
                ),
              ),
              SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  return SearchResult(onlinePodcast: content[index]);
                }, childCount: content.length),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 10.0, bottom: 24.0),
                  child: Center(
                    child: LoadMoreButton(
                      loading: _loading,
                      onPressed: () => setState(() {
                        _loading = true;
                        _page++;
                        _searchFuture = _getTopPodcasts(
                          genre: widget.genre!,
                          page: _page,
                        );
                      }),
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

  Future<List<OnlinePodcast>> _getTopPodcasts({
    required Genre genre,
    int? page,
  }) async {
    final searchEngine = ListenNotesSearch();
    try {
      final searchResult = await searchEngine.fetchBestPodcast(
        genre: genre.id,
        page: page,
      );
      if (searchResult?.podcasts == null) {
        throw StateError('Failed to fetch podcasts');
      }
      final podcastTopList = [
        for (final p in searchResult!.podcasts!)
          if (p != null) p.toOnlinePodcast,
      ];
      _podcastList.addAll(podcastTopList.cast());
      return List<OnlinePodcast>.from(_podcastList);
    } finally {
      _loading = false;
    }
  }
}
