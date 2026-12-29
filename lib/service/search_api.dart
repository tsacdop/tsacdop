import 'dart:convert';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';

import '../environment.dart';
import '../type/search_api/index_episode.dart';
import '../type/search_api/index_podcast.dart';
import '../type/search_api/itunes_podcast.dart';
import '../type/search_api/search_top_podcast.dart';
import '../type/search_api/searchepisodes.dart';
import '../type/search_api/searchpodcast.dart';
import '../util/app_info.dart';

const podcastIndexApi = {
  "podcastIndexApiKey": "XXWQEGULBJABVHZUM8NF",
  "podcastIndexApiSecret": "KZ2uy4upvq4t3e\$m\$3r2TeFS2fEpFTAaF92xcNdX",
};

enum SearchEngine { podcastIndex, listenNotes }

final Dio _sharedSearchDio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 90),
    headers: const {'Accept': 'application/json'},
  ),
);

const int _isolateJsonThresholdBytes = 32 * 1024;

Future<Map<String, dynamic>> _decodeJsonMap(dynamic data) async {
  if (data is Map<String, dynamic>) return data;
  if (data is Map) return Map<String, dynamic>.from(data);
  final raw = data is String ? data : data.toString();
  if (raw.length > _isolateJsonThresholdBytes) {
    return Isolate.run(() => jsonDecode(raw) as Map<String, dynamic>);
  }
  return jsonDecode(raw) as Map<String, dynamic>;
}

class _TtlCacheEntry<T> {
  final T value;
  final DateTime expiresAt;
  const _TtlCacheEntry(this.value, this.expiresAt);
}

class ListenNotesSearch {
  static const Duration _bestCacheTtl = Duration(seconds: 60);
  static const int _maxBestCacheEntries = 32;
  static final Map<String, _TtlCacheEntry<SearchTopPodcast<dynamic>>>
  _bestCache = {};

  final _dio = _sharedSearchDio;
  final _baseUrl = "https://listen-api.listennotes.com/api/v2/";
  final _apiKey = environment['apiKey'];
  bool get _validApi => _apiKey != '';

  Future<SearchPodcast<dynamic>?> searchPodcasts({
    String? searchText,
    int? nextOffset,
  }) async {
    if (!_validApi) return null;
    final url =
        "${_baseUrl}search?q="
        "${Uri.encodeComponent(searchText!)}&sort_by_date=0&type=podcast&offset=$nextOffset";
    final response = await _dio.get<dynamic>(
      url,
      options: Options(
        headers: {'X-ListenAPI-Key': "$_apiKey", 'Accept': "application/json"},
      ),
    );
    final searchResultMap = await _decodeJsonMap(response.data);
    return SearchPodcast.fromJson(searchResultMap);
  }

  Future<SearchEpisodes<dynamic>?> fetchEpisode({
    String? id,
    int? nextEpisodeDate,
  }) async {
    if (!_validApi) return null;
    final url = "${_baseUrl}podcasts/$id?next_episode_pub_date=$nextEpisodeDate";
    final response = await _dio.get<dynamic>(
      url,
      options: Options(
        headers: {'X-ListenAPI-Key': "$_apiKey", 'Accept': "application/json"},
      ),
    );
    final searchResultMap = await _decodeJsonMap(response.data);
    return SearchEpisodes.fromJson(searchResultMap);
  }

  Future<SearchTopPodcast<dynamic>?> fetchBestPodcast({
    String? genre,
    int? page,
    String region = 'us',
  }) async {
    if (!_validApi) return null;
    final url =
        "${_baseUrl}best_podcasts?genre_id=$genre&page=$page&region=$region";
    final now = DateTime.now();
    final cached = _bestCache[url];
    if (cached != null && now.isBefore(cached.expiresAt)) {
      return cached.value;
    }
    final response = await _dio.get<dynamic>(
      url,
      options: Options(
        headers: {'X-ListenAPI-Key': "$_apiKey", 'Accept': "application/json"},
      ),
    );
    final searchResultMap = await _decodeJsonMap(response.data);
    final searchResult = SearchTopPodcast.fromJson(searchResultMap);
    if (_bestCache.length >= _maxBestCacheEntries) {
      _bestCache.remove(_bestCache.keys.first);
    }
    _bestCache[url] = _TtlCacheEntry(searchResult, now.add(_bestCacheTtl));
    return searchResult;
  }
}

class ItunesSearch {
  Future<ItunesSearchResult<dynamic>> searchPodcasts({
    required String searchText,
    int? limit,
  }) async {
    final url =
        "https://itunes.apple.com/search?term="
        "${Uri.encodeComponent(searchText)}&media=podcast&entity=podcast&limit=$limit";
    final response = await _sharedSearchDio.get<dynamic>(
      url,
      options: Options(headers: const {'Accept': "application/json"}),
    );
    final searchResultMap = await _decodeJsonMap(response.data);
    return ItunesSearchResult.fromJson(searchResultMap);
  }
}

class PodcastsIndexSearch {
  static String? _cachedAppVersion;

  final _dio = _sharedSearchDio;
  final _baseUrl = 'https://api.podcastindex.org';

  Future<Map<String, String>> _initSearch() async {
    final unixTime = (DateTime.now().millisecondsSinceEpoch / 1000)
        .round()
        .toString();
    final apiKey = podcastIndexApi['podcastIndexApiKey']!;
    final apiSecret = podcastIndexApi['podcastIndexApiSecret']!;
    final digest = sha1.convert(utf8.encode('$apiKey$apiSecret$unixTime'));
    final version = _cachedAppVersion ??= await AppInfo.version;

    return <String, String>{
      "X-Auth-Date": unixTime,
      "X-Auth-Key": apiKey,
      "Authorization": digest.toString(),
      "User-Agent": "Tsacdop/$version",
    };
  }

  Future<PodcastIndexSearchResult<dynamic>> searchPodcasts({
    required String searchText,
    int? limit = 99,
  }) async {
    final url =
        "$_baseUrl/api/1.0/search/byterm"
        "?q=${Uri.encodeComponent(searchText)}&max=$limit&fulltext=true";
    final headers = await _initSearch();
    final response = await _dio.get<dynamic>(
      url,
      options: Options(headers: headers),
    );
    final searchResultMap = await _decodeJsonMap(response.data);
    return PodcastIndexSearchResult.fromJson(searchResultMap);
  }

  Future<IndexEpisodeResult<dynamic>> fetchEpisode({String? rssUrl}) async {
    final url = "$_baseUrl/api/1.0/episodes/byfeedurl?url=$rssUrl";
    final headers = await _initSearch();
    final response = await _dio.get<dynamic>(
      url,
      options: Options(headers: headers),
    );
    final searchResultMap = await _decodeJsonMap(response.data);
    return IndexEpisodeResult.fromJson(searchResultMap);
  }
}
