import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_isolate/flutter_isolate.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tsacdop/type/podcastlocal.dart';
import 'package:webfeed/webfeed.dart';

import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';

enum RefreshState { none, fetch, error, artwork }

class RefreshItem {
  String title;
  RefreshState refreshState;
  bool artwork;
  RefreshItem(this.title, this.refreshState, {this.artwork = false});
}

class FeedCacheEntry {
  final String? etag;
  final String? lastModified;
  final String? contentLength;
  final String? bodyHash;

  const FeedCacheEntry({
    this.etag,
    this.lastModified,
    this.contentLength,
    this.bodyHash,
  });

  Map<String, Object?> toJson() => {
    if (etag != null) 'etag': etag,
    if (lastModified != null) 'lastModified': lastModified,
    if (contentLength != null) 'contentLength': contentLength,
    if (bodyHash != null) 'bodyHash': bodyHash,
  };

  factory FeedCacheEntry.fromJson(Map<String, dynamic> json) => FeedCacheEntry(
    etag: json['etag'] as String?,
    lastModified: json['lastModified'] as String?,
    contentLength: json['contentLength'] as String?,
    bodyHash: json['bodyHash'] as String?,
  );
}

enum FeedFetchStatus { unchanged, updated, error }

class FeedFetchResult {
  final FeedFetchStatus status;
  final RssFeed? feed;
  final FeedCacheEntry? cacheEntry;

  const FeedFetchResult(this.status, {this.feed, this.cacheEntry});
}

/// Lightweight persistent HTTP validator cache (ETag / Last-Modified / SHA-256)
/// stored as JSON in the app's temporary directory (zero DB schema changes).
class FeedHttpCache {
  final Map<String, FeedCacheEntry> _entries = <String, FeedCacheEntry>{};
  bool _loaded = false;
  bool _dirty = false;
  File? _cacheFile;

  FeedCacheEntry? operator [](String url) => _entries[url];

  void update(String url, FeedCacheEntry entry) {
    _entries[url] = entry;
    _dirty = true;
  }

  Future<void> load({File? file}) async {
    if (_loaded) return;
    _loaded = true;
    try {
      _cacheFile = file ?? await _resolveCacheFile();
      if (_cacheFile == null || !await _cacheFile!.exists()) return;
      final raw = await _cacheFile!.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        decoded.forEach((key, value) {
          if (value is Map<String, dynamic>) {
            _entries[key] = FeedCacheEntry.fromJson(value);
          }
        });
      }
    } catch (_) {
      // Cache is purely an optimization; ignore corrupt/unavailable files.
    }
  }

  Future<void> save() async {
    if (!_dirty) return;
    _dirty = false;
    try {
      final file = _cacheFile ??= await _resolveCacheFile();
      if (file == null) return;
      final payload = <String, Object?>{
        for (final entry in _entries.entries) entry.key: entry.value.toJson(),
      };
      await file.writeAsString(jsonEncode(payload));
    } catch (_) {
      // Ignore transient disk errors.
    }
  }

  static Future<File?> _resolveCacheFile() async {
    try {
      final dir = await getTemporaryDirectory();
      return File(p.join(dir.path, 'tsacdop_feed_http_cache.json'));
    } catch (_) {
      return null;
    }
  }
}

/// Parses RSS XML off the UI isolate when large enough to amortize isolate
/// messaging overhead.
Future<RssFeed> parseRssFeedInIsolate(String xmlString) {
  if (xmlString.length > 16384) {
    return Isolate.run(() => RssFeed.parse(xmlString));
  }
  return Future.value(RssFeed.parse(xmlString));
}

String computeFeedBodyHash(String body) =>
    sha256.convert(utf8.encode(body)).toString();

/// Shared pooled HTTP feed fetcher with conditional GET (`If-None-Match` /
/// `If-Modified-Since` -> `304 Not Modified`), SHA-256 body-hash skip, and
/// pure-Dart isolate XML parsing.
class FeedSyncClient {
  static const int defaultConcurrency = 6;

  final Dio _dio;
  final bool _ownsDio;
  final FeedHttpCache cache;

  FeedSyncClient({Dio? dio, FeedHttpCache? cache})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 20),
              validateStatus: (status) =>
                  status != null && (status == 304 || (status >= 200 && status < 300)),
            ),
          ),
      _ownsDio = dio == null,
      cache = cache ?? FeedHttpCache();

  /// Performs a conditional HTTP GET, returning [FeedFetchStatus.unchanged] on
  /// `304 Not Modified` or identical body hash without running XML parsing.
  Future<FeedFetchResult> fetchAndParse(String rssUrl) async {
    final cached = cache[rssUrl];
    final headers = <String, String>{};
    if (cached?.etag != null && cached!.etag!.isNotEmpty) {
      headers['If-None-Match'] = cached.etag!;
    }
    if (cached?.lastModified != null && cached!.lastModified!.isNotEmpty) {
      headers['If-Modified-Since'] = cached.lastModified!;
    }
    try {
      final response = await _dio.get<String>(
        rssUrl,
        options: Options(
          headers: headers.isEmpty ? null : headers,
          responseType: ResponseType.plain,
          validateStatus: (status) =>
              status != null && (status == 304 || (status >= 200 && status < 300)),
        ),
      );
      if (response.statusCode == 304) {
        return const FeedFetchResult(FeedFetchStatus.unchanged);
      }
      final body = response.data;
      if (body == null || body.isEmpty) {
        return const FeedFetchResult(FeedFetchStatus.error);
      }
      final bodyHash = computeFeedBodyHash(body);
      final newEntry = FeedCacheEntry(
        etag: response.headers.value('etag') ?? cached?.etag,
        lastModified:
            response.headers.value('last-modified') ?? cached?.lastModified,
        contentLength: response.headers.value('content-length'),
        bodyHash: bodyHash,
      );
      cache.update(rssUrl, newEntry);
      if (cached?.bodyHash != null && cached!.bodyHash == bodyHash) {
        return FeedFetchResult(
          FeedFetchStatus.unchanged,
          cacheEntry: newEntry,
        );
      }
      final feed = await parseRssFeedInIsolate(body);
      return FeedFetchResult(
        FeedFetchStatus.updated,
        feed: feed,
        cacheEntry: newEntry,
      );
    } catch (e) {
      developer.log(e.toString(), name: 'FeedSyncClient.fetchAndParse');
      return const FeedFetchResult(FeedFetchStatus.error);
    }
  }

  /// Lightweight conditional HEAD probe used when delegating persistence to
  /// legacy [DBHelper.updatePodcastRss]. Returns `true` only when the server
  /// positively confirms the feed is unchanged.
  Future<bool> isUnchangedViaHead(String rssUrl) async {
    final cached = cache[rssUrl];
    final headers = <String, String>{};
    if (cached?.etag != null && cached!.etag!.isNotEmpty) {
      headers['If-None-Match'] = cached.etag!;
    }
    if (cached?.lastModified != null && cached!.lastModified!.isNotEmpty) {
      headers['If-Modified-Since'] = cached.lastModified!;
    }
    try {
      final response = await _dio.head<void>(
        rssUrl,
        options: Options(
          headers: headers.isEmpty ? null : headers,
          sendTimeout: const Duration(seconds: 6),
          receiveTimeout: const Duration(seconds: 6),
          validateStatus: (status) =>
              status != null && (status == 304 || (status >= 200 && status < 300)),
        ),
      );
      if (response.statusCode == 304) {
        return true;
      }
      final etag = response.headers.value('etag');
      final lastModified = response.headers.value('last-modified');
      final contentLength = response.headers.value('content-length');
      final unchangedByEtag =
          cached?.etag != null &&
          etag != null &&
          etag.isNotEmpty &&
          etag == cached!.etag;
      final unchangedByModified =
          cached?.lastModified != null &&
          lastModified != null &&
          lastModified.isNotEmpty &&
          lastModified == cached!.lastModified &&
          (cached.contentLength == null ||
              contentLength == null ||
              contentLength == cached.contentLength);
      if (etag != null || lastModified != null) {
        cache.update(
          rssUrl,
          FeedCacheEntry(
            etag: etag ?? cached?.etag,
            lastModified: lastModified ?? cached?.lastModified,
            contentLength: contentLength ?? cached?.contentLength,
            bodyHash: cached?.bodyHash,
          ),
        );
      }
      return unchangedByEtag || unchangedByModified;
    } catch (_) {
      return false;
    }
  }

  void close() {
    if (_ownsDio) {
      _dio.close();
    }
  }
}

/// Runs [worker] over [items] with at most [concurrency] active futures.
Future<void> runBoundedConcurrency<T>(
  List<T> items,
  Future<void> Function(T item) worker, {
  int concurrency = FeedSyncClient.defaultConcurrency,
}) async {
  if (items.isEmpty) return;
  final workerCount = items.length < concurrency ? items.length : concurrency;
  var nextIndex = 0;

  Future<void> runWorker() async {
    while (true) {
      final index = nextIndex++;
      if (index >= items.length) return;
      await worker(items[index]);
    }
  }

  await Future.wait([for (var i = 0; i < workerCount; i++) runWorker()]);
}

class RefreshWorker extends ChangeNotifier {
  FlutterIsolate? refreshIsolate;
  ReceivePort? _receivePort;
  ReceivePort get receivePort => _receivePort ??= ReceivePort();
  set receivePort(ReceivePort port) => _receivePort = port;
  late SendPort refreshSendPort;

  RefreshItem _currentRefreshItem = RefreshItem('', RefreshState.none);
  bool _complete = false;
  RefreshItem get currentRefreshItem => _currentRefreshItem;
  bool get complete => _complete;

  bool _created = false;
  bool get created => _created;

  bool _disposed = false;
  final DBHelper _dbHelper;
  final FeedHttpCache _httpCache;

  RefreshWorker({DBHelper? dbHelper, FeedHttpCache? httpCache})
    : _dbHelper = dbHelper ?? DBHelper(),
      _httpCache = httpCache ?? FeedHttpCache();

  Future<void> start(List<String?>? podcasts) async {
    if (_created || _disposed) return;
    _created = true;
    _complete = false;
    final targetPodcasts = podcasts ?? const <String?>[];
    if (targetPodcasts.isEmpty) {
      final refreshstorage = KeyValueStorage(refreshdateKey);
      await refreshstorage.saveInt(DateTime.now().millisecondsSinceEpoch);
    }
    if (_disposed) return;
    notifyListeners();
    unawaited(_refreshAll(targetPodcasts));
  }

  Future<void> _refreshAll(List<String?> podcasts) async {
    final client = FeedSyncClient(cache: _httpCache);
    try {
      await _httpCache.load();
      final List<PodcastLocal> podcastList = podcasts.isEmpty
          ? await _dbHelper.getPodcastLocalAll(updateOnly: true)
          : await _dbHelper.getPodcastLocal(podcasts, updateOnly: true);

      await runBoundedConcurrency(podcastList, (podcastLocal) async {
        if (_disposed) return;
        _currentRefreshItem = RefreshItem(
          podcastLocal.title ?? '',
          RefreshState.fetch,
        );
        notifyListeners();

        // Skip full download/parse/DB writes when conditional HEAD confirms
        // the feed has not changed since the last refresh.
        if (await client.isUnchangedViaHead(podcastLocal.rssUrl)) {
          await _dbHelper.removePodcastNewMark(podcastLocal.id);
          return;
        }
        final updateCount = await _dbHelper.updatePodcastRss(podcastLocal);
        developer.log('Refresh ${podcastLocal.title}$updateCount');
      });

      await _httpCache.save();
    } catch (e) {
      developer.log(e.toString(), name: 'RefreshWorker._refreshAll');
    } finally {
      client.close();
      if (!_disposed) {
        _currentRefreshItem = RefreshItem('', RefreshState.none);
        refreshIsolate?.kill();
        refreshIsolate = null;
        _receivePort?.close();
        _receivePort = null;
        _created = false;
        _complete = true;
        notifyListeners();
        _complete = false;
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    refreshIsolate?.kill();
    refreshIsolate = null;
    _receivePort?.close();
    _receivePort = null;
    super.dispose();
  }
}

Future<void> refreshIsolateEntryPoint(SendPort sendPort) async {
  var refreshReceivePort = ReceivePort();
  sendPort.send(refreshReceivePort.sendPort);
  var dbHelper = DBHelper();

  Future<void> refreshAll(List<String> podcasts) async {
    List<PodcastLocal> podcastList;
    if (podcasts.isEmpty) {
      podcastList = await dbHelper.getPodcastLocalAll(updateOnly: true);
    } else {
      podcastList = await dbHelper.getPodcastLocal(podcasts, updateOnly: true);
    }
    await runBoundedConcurrency(podcastList, (podcastLocal) async {
      sendPort.send([podcastLocal.title, 1]);
      var updateCount = await dbHelper.updatePodcastRss(podcastLocal);
      developer.log('Refresh ${podcastLocal.title}$updateCount');
    });
    sendPort.send("done");
  }

  refreshReceivePort.distinct().listen((message) {
    if (message is List<dynamic>) {
      refreshAll(message as List<String>);
    }
  });
}
