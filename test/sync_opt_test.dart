import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tsacdop/local_storage/key_value_storage.dart';
import 'package:tsacdop/local_storage/sqflite_localpodcast.dart';
import 'package:tsacdop/service/opml_build.dart';
import 'package:tsacdop/state/download_state.dart';
import 'package:tsacdop/state/podcast_group.dart';
import 'package:tsacdop/state/refresh_podcast.dart';
import 'package:tsacdop/state/search_state.dart';
import 'package:tsacdop/type/episode_task.dart';
import 'package:tsacdop/type/episodebrief.dart';
import 'package:tsacdop/type/podcastlocal.dart';
import 'package:tsacdop/type/search_api/search_genre.dart';
import 'package:tsacdop/type/search_api/searchpodcast.dart';
import 'package:tsacdop/util/helpers.dart';
import 'package:webfeed/webfeed.dart';

class _TestPaths extends PathProviderPlatform {
  final String dir;
  _TestPaths(this.dir);

  @override
  Future<List<String>?> getExternalStoragePaths({
    StorageDirectory? type,
  }) async => [dir];

  @override
  Future<String?> getTemporaryPath() async => dir;

  @override
  Future<String?> getApplicationDocumentsPath() async => dir;
}

class _FakeDownloadDb extends DBHelper {
  final Map<String, EpisodeBrief> episodes;
  int lookupCount = 0;

  _FakeDownloadDb(this.episodes);

  @override
  Future<EpisodeBrief?> getRssItemWithUrl(String? url) async {
    lookupCount++;
    return episodes[url];
  }

  @override
  Future<bool> isDownloaded(String url) async => false;

  @override
  Future<int?> saveDownloaded(String url, String? id) async => 1;
}

class _FakeRefreshDb extends DBHelper {
  final List<PodcastLocal> podcasts;
  final List<String> updatedUrls = [];
  final List<String> clearedBatchIds = [];

  _FakeRefreshDb(this.podcasts);

  @override
  Future<List<PodcastLocal>> getPodcastLocalAll({
    bool updateOnly = false,
  }) async => podcasts;

  @override
  Future<List<PodcastLocal>> getPodcastLocal(
    List<String?> ids, {
    bool updateOnly = false,
  }) async => podcasts.where((p) => ids.contains(p.id)).toList();

  @override
  Future<int> updatePodcastRssFromFeed(
    PodcastLocal podcastLocal,
    RssFeed feed, {
    int removeMark = 0,
  }) async {
    updatedUrls.add(podcastLocal.rssUrl);
    return feed.items?.length ?? 0;
  }

  @override
  Future<void> clearPodcastUpdateCountsBatch(
    List<String> podcastIds, {
    int removeMark = 0,
  }) async {
    clearedBatchIds.addAll(podcastIds);
  }
}

class _FfiDB extends DBHelper {
  final Database db;
  int singleUrlLookups = 0;
  int singleDownloadedChecks = 0;
  int singleSaveDownloadedCalls = 0;

  _FfiDB(this.db);

  @override
  Future<Database> get database async => db;

  @override
  Future<EpisodeBrief?> getRssItemWithUrl(String? url) {
    singleUrlLookups++;
    return super.getRssItemWithUrl(url);
  }

  @override
  Future<bool> isDownloaded(String url) {
    singleDownloadedChecks++;
    return super.isDownloaded(url);
  }

  @override
  Future<int?> saveDownloaded(String url, String? id) {
    singleSaveDownloadedCalls++;
    return super.saveDownloaded(url, id);
  }
}

String _sampleRss({int itemCount = 3, String title = 'Test Feed'}) {
  final items = StringBuffer();
  for (var i = 0; i < itemCount; i++) {
    items.writeln('''
      <item>
        <title>Episode $i</title>
        <pubDate>Mon, 01 Jan 2024 00:00:00 +0000</pubDate>
        <description>Description for episode $i ${'x' * 80}</description>
        <enclosure url="https://example.com/ep-$i.mp3" length="12345" type="audio/mpeg" />
      </item>
    ''');
  }
  return '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>$title</title>
    <link>https://example.com</link>
    <description>Sample podcast</description>
    $items
  </channel>
</rss>''';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  group('processArtworkBytes & isolate color extraction', () {
    test('resizes oversized images and extracts dominant [R, G, B]', () async {
      final large = img.Image(width: 600, height: 600);
      img.fill(large, color: img.ColorRgb8(30, 120, 210));
      final rawPng = img.encodePng(large, level: 1);

      final processed = await Isolate.run(() => processArtworkBytes(rawPng));
      expect(processed, isNotNull);
      final decoded = img.decodePng(processed!.pngBytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 300);
      expect(decoded.height, 300);

      final rgb = jsonDecode(processed.primaryColor) as List<dynamic>;
      expect(rgb, hasLength(3));
      expect((rgb[0] as num).toInt(), closeTo(30, 12));
      expect((rgb[1] as num).toInt(), closeTo(120, 12));
      expect((rgb[2] as num).toInt(), closeTo(210, 12));
    });

    test('keeps images <= 300px without upscaling', () async {
      final small = img.Image(width: 120, height: 120);
      img.fill(small, color: img.ColorRgb8(200, 60, 40));
      final rawPng = img.encodePng(small, level: 1);

      final processed = await processArtworkBytes(rawPng);
      expect(processed, isNotNull);
      final decoded = img.decodePng(processed!.pngBytes);
      expect(decoded!.width, 120);
      expect(decoded.height, 120);
    });
  });

  group('FeedSyncClient, FeedHttpCache & bounded concurrency', () {
    HttpOverrides? previousHttpOverrides;

    setUp(() {
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });

    tearDown(() {
      HttpOverrides.global = previousHttpOverrides;
    });

    test('handles 304 Not Modified, body-hash skip, and HEAD probe', () async {
      var etagMode = true;
      var feedXml = _sampleRss(itemCount: 250, title: 'Large Feed');
      var getCount = 0;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) {
        if (req.method == 'HEAD') {
          if (req.headers.value('if-none-match') == '"v1"') {
            req.response.statusCode = HttpStatus.notModified;
          } else {
            req.response.statusCode = HttpStatus.ok;
            req.response.headers.set('etag', '"v1"');
          }
          req.response.close();
          return;
        }
        getCount++;
        if (etagMode && req.headers.value('if-none-match') == '"v1"') {
          req.response.statusCode = HttpStatus.notModified;
          req.response.close();
          return;
        }
        req.response.statusCode = HttpStatus.ok;
        if (etagMode) {
          req.response.headers.set('etag', '"v1"');
        }
        req.response.write(feedXml);
        req.response.close();
      });

      final url = 'http://127.0.0.1:${server.port}/feed.xml';
      final tempDir = await Directory.systemTemp.createTemp('tsacdop-cache-');
      addTearDown(() => tempDir.delete(recursive: true));
      final cacheFile = File('${tempDir.path}/cache.json');

      final cache = FeedHttpCache();
      await cache.load(file: cacheFile);
      final client = FeedSyncClient(cache: cache);
      addTearDown(client.close);

      // First GET parses large feed off-main isolate.
      final first = await client.fetchAndParse(url);
      expect(first.status, FeedFetchStatus.updated);
      expect(first.feed?.title, 'Large Feed');
      expect(first.feed?.items, hasLength(250));
      expect(getCount, 1);

      // Persist & reload cache into a new instance.
      await cache.save();
      final reloaded = FeedHttpCache();
      await reloaded.load(file: cacheFile);
      final client2 = FeedSyncClient(cache: reloaded);
      addTearDown(client2.close);

      // Second GET receives 304 Not Modified -> unchanged without parsing.
      final second = await client2.fetchAndParse(url);
      expect(second.status, FeedFetchStatus.unchanged);
      expect(second.feed, isNull);

      // HEAD probe also detects unchanged feed.
      expect(await client2.isUnchangedViaHead(url), isTrue);

      // Even without ETag/304, identical body hash skips XML parse.
      etagMode = false;
      final third = await client2.fetchAndParse(url);
      expect(third.status, FeedFetchStatus.unchanged);
      expect(third.feed, isNull);

      // Changed body triggers updated parse.
      feedXml = _sampleRss(itemCount: 4, title: 'Updated Feed');
      final fourth = await client2.fetchAndParse(url);
      expect(fourth.status, FeedFetchStatus.updated);
      expect(fourth.feed?.title, 'Updated Feed');
      expect(fourth.feed?.items, hasLength(4));
    });

    test('runBoundedConcurrency caps active workers', () async {
      var active = 0;
      var maxActive = 0;
      final completed = <int>[];
      await runBoundedConcurrency(
        List.generate(20, (i) => i),
        (item) async {
          active++;
          if (active > maxActive) maxActive = active;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          completed.add(item);
          active--;
        },
        concurrency: 4,
      );
      expect(completed, hasLength(20));
      expect(maxActive, lessThanOrEqualTo(4));
      expect(maxActive, greaterThan(1));
    });

    test('RefreshWorker uses conditional GET, updatePodcastRssFromFeed, and clearPodcastUpdateCountsBatch', () async {
      SharedPreferences.setMockInitialValues({});
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) {
        if (req.uri.path == '/unchanged' &&
            req.headers.value('if-none-match') == '"same"') {
          req.response.statusCode = HttpStatus.notModified;
        } else {
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.set('etag', '"new"');
          req.response.write(_sampleRss(itemCount: 3, title: 'Changed Feed'));
        }
        req.response.close();
      });

      final unchangedUrl = 'http://127.0.0.1:${server.port}/unchanged';
      final changedUrl = 'http://127.0.0.1:${server.port}/changed';
      final cache = FeedHttpCache()
        ..update(unchangedUrl, const FeedCacheEntry(etag: '"same"'));
      final db = _FakeRefreshDb([
        PodcastLocal('Unchanged', '', unchangedUrl, '', '', 'p1', '', '', '', []),
        PodcastLocal('Changed', '', changedUrl, '', '', 'p2', '', '', '', []),
      ]);
      final worker = RefreshWorker(dbHelper: db, httpCache: cache);
      final done = Completer<void>();
      worker.addListener(() {
        if (worker.complete && !done.isCompleted) {
          done.complete();
        }
      });

      await worker.start([]);
      await done.future.timeout(const Duration(seconds: 5));

      expect(db.clearedBatchIds, ['p1']);
      expect(db.updatedUrls, [changedUrl]);
      expect(worker.created, isFalse);
      worker.dispose();
    });
  });

  group('SearchState O(1) index and notification deduplication', () {
    test('isSubscribed matches OnlinePodcast.== (by id) despite title diff', () {
      final state = SearchState();
      var notifications = 0;
      state.addListener(() => notifications++);

      final a = OnlinePodcast(id: 'pod-1', title: 'Original Title');
      final aDifferentTitle = OnlinePodcast(id: 'pod-1', title: 'Other Title');
      final b = OnlinePodcast(id: 'pod-2', title: 'Second');

      state.addPodcast(a);
      expect(notifications, 1);
      expect(state.isSubscribed(a), isTrue);
      expect(state.isSubscribed(aDifferentTitle), isTrue);
      expect(state.isSubscribed(b), isFalse);

      // Duplicate add does not duplicate list or fire redundant notifications.
      state.addPodcast(aDifferentTitle);
      expect(state.subscribedList, hasLength(1));
      expect(notifications, 1);

      // No-op clearSelect / clearGenre / setGenre do not notify.
      state.clearSelect();
      state.clearGenre();
      expect(notifications, 1);

      final genre = Genre(id: '127', name: 'Tech');
      state.setGenre = genre;
      state.setGenre = genre;
      expect(notifications, 2);

      state.clearList();
      expect(state.isSubscribed(a), isFalse);
      state.dispose();
    });
  });

  group('GroupList O(1) reverse index & delGroup', () {
    test('getPodcastGroup returns accurate groups and stays fresh across edits', () async {
      SharedPreferences.setMockInitialValues({});
      final groupList = GroupList();
      final p1 = const PodcastLocal('P1', '', 'https://p1', '', '', 'id1', '', '', '', []);
      final p2 = const PodcastLocal('P2', '', 'https://p2', '', '', 'id2', '', '', '', []);
      final home = PodcastGroup('Home', podcastList: ['id1'], podcasts: [p1]);
      final tech = PodcastGroup('Tech', podcastList: ['id1', 'id2'], podcasts: [p1, p2]);

      await groupList.addGroup(home);
      await groupList.addGroup(tech);

      expect(groupList.getPodcastGroup('id1').map((g) => g?.name), ['Home', 'Tech']);
      expect(groupList.getPodcastGroup('id2').map((g) => g?.name), ['Tech']);
      expect(groupList.getPodcastGroup('missing'), isEmpty);

      await groupList.delGroup(tech);
      expect(groupList.getPodcastGroup('id1').map((g) => g?.name), ['Home']);
      expect(groupList.getPodcastGroup('id2').map((g) => g?.name), ['Home']);
      expect(home.podcasts, hasLength(2));
      groupList.dispose();
    });
  });

  group('DownloadState load storm guard, O(1) index & startTasks', () {
    const channel = MethodChannel('vn.hunghd/downloader');
    late Directory tempDir;
    late PathProviderPlatform originalPaths;

    setUpAll(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => null);
      if (!FlutterDownloader.initialized) {
        await FlutterDownloader.initialize();
      }
    });

    setUp(() async {
      SharedPreferences.setMockInitialValues({autoDeleteKey: -1});
      tempDir = await Directory.systemTemp.createTemp('tsacdop-dl-opt-');
      originalPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TestPaths(tempDir.path);
    });

    tearDown(() async {
      PathProviderPlatform.instance = originalPaths;
      await tempDir.delete(recursive: true);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('multiple addListener calls only load tasks once and batch startTasks notifies once', () async {
      var loadTasksCalls = 0;
      var enqueueCalls = 0;
      final tasks = <Map<String, Object?>>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'loadTasks':
                loadTasksCalls++;
                return tasks.map(Map<String, Object?>.of).toList();
              case 'enqueue':
                final id = 'task-${++enqueueCalls}';
                tasks.add({
                  'task_id': id,
                  'status': DownloadTaskStatus.enqueued.index,
                  'progress': 0,
                  'url': call.arguments['url'],
                  'file_name': call.arguments['file_name'],
                  'saved_dir': call.arguments['saved_dir'],
                  'time_created': 1000,
                });
                return id;
              default:
                return null;
            }
          });

      final ep1 = const EpisodeBrief(
        'Ep 1',
        'https://example.com/1.mp3',
        100,
        1000,
        'Show',
        null,
        0,
        0,
        '',
        0,
      );
      final ep2 = const EpisodeBrief(
        'Ep 2',
        'https://example.com/2.mp3',
        100,
        1000,
        'Show',
        null,
        0,
        0,
        '',
        0,
      );
      final db = _FakeDownloadDb({ep1.enclosureUrl: ep1, ep2.enclosureUrl: ep2});
      final state = DownloadState(dbHelper: db);
      addTearDown(state.dispose);

      // Attach 10 listeners (simulating 10 DownloadButton widgets mounting).
      var notifications = 0;
      for (var i = 0; i < 10; i++) {
        state.addListener(() {
          if (i == 0) notifications++;
        });
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(loadTasksCalls, 1);

      // Batch startTasks loads tasks once and notifies once for multiple episodes.
      notifications = 0;
      await state.startTasks([ep1, ep2, ep1]);
      expect(loadTasksCalls, 2);
      expect(enqueueCalls, 2);
      expect(notifications, 1);
      expect(state.episodeToTask(ep1).taskId, 'task-1');
      expect(state.episodeToTask(ep2).taskId, 'task-2');

      // Direct external list mutation stays synced with O(1) lookup.
      final ep3 = const EpisodeBrief(
        'Ep 3',
        'https://example.com/3.mp3',
        100,
        1000,
        'Show',
        null,
        0,
        0,
        '',
        0,
      );
      state.episodeTasks.add(EpisodeTask(ep3, 'external-3'));
      expect(state.episodeToTask(ep3).taskId, 'external-3');

      // Identical progress callback does not fire redundant notifications.
      notifications = 0;
      downloadCallback('task-1', DownloadTaskStatus.running.index, 25);
      downloadCallback('task-1', DownloadTaskStatus.running.index, 25);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(notifications, 1);
    });
  });

  group('OPML parse & build and formateDate', () {
    test('round-trips Tsacdop Feed Groups and parses generic OPML', () {
      final p1 = const PodcastLocal('Show A', '', 'https://a.example/rss', '', '', '1', '', '', '', []);
      final p2 = const PodcastLocal('Show B', '', 'https://b.example/rss', '', '', '2', '', '', '', []);
      final backup = PodcastsBackup([
        PodcastGroup('Home', podcastList: ['1'], podcasts: [p1]),
        PodcastGroup('News', podcastList: ['2'], podcasts: [p2]),
      ]);

      final xmlString = backup.omplBuilder().toXmlString();
      expect(xmlString, contains('<opml version="2.0">'));
      expect(xmlString, isNot(contains('<ompl')));
      final parsed = PodcastsBackup.parseOPML(xmlString);
      expect(parsed.keys, containsAll(['Home', 'News']));
      expect(parsed['Home']!.single.xmlUrl, 'https://a.example/rss');
      expect(parsed['News']!.single.xmlUrl, 'https://b.example/rss');

      const legacyOpml = '''<?xml version="1.0" encoding="UTF-8"?>
<ompl version="1.0">
  <head><title>Tsacdop Feed Groups</title></head>
  <body>
    <outline text="Home" title="Home">
      <outline type="rss" text="Legacy" title="Legacy" xmlUrl="https://legacy.example/feed" />
    </outline>
  </body>
</ompl>''';
      final legacyParsed = PodcastsBackup.parseOPML(legacyOpml);
      expect(legacyParsed['Home']!.single.xmlUrl, 'https://legacy.example/feed');

      const genericOpml = '''<?xml version="1.0" encoding="UTF-8"?>
<opml version="1.0">
  <head><title>Other App</title></head>
  <body>
    <outline text="Feed 1" xmlUrl="https://other.example/feed" />
  </body>
</opml>''';
      final genericParsed = PodcastsBackup.parseOPML(genericOpml);
      expect(genericParsed['Home']!.single.xmlUrl, 'https://other.example/feed');

      const titlelessOpml = '''<?xml version="1.0" encoding="UTF-8"?>
<opml version="2.0">
  <head />
  <body>
    <outline text="Feed 2" xmlUrl="https://notitle.example/feed" />
  </body>
</opml>''';
      final titlelessParsed = PodcastsBackup.parseOPML(titlelessOpml);
      expect(
        titlelessParsed['Home']!.single.xmlUrl,
        'https://notitle.example/feed',
      );
    });

    test('formateDate returns consistent formatted string', () {
      final ts = DateTime(2024, 6, 15).millisecondsSinceEpoch;
      final first = formateDate(ts);
      final second = formateDate(ts);
      expect(first, isNotEmpty);
      expect(second, first);
    });
  });

  group('Wave 2 real SQLite batch DB wiring', () {
    const channel = MethodChannel('vn.hunghd/downloader');
    HttpOverrides? previousHttpOverrides;
    late Directory tempDir;
    late PathProviderPlatform originalPaths;

    setUpAll(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => null);
      if (!FlutterDownloader.initialized) {
        await FlutterDownloader.initialize();
      }
    });

    setUp(() async {
      previousHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({autoDeleteKey: -1});
      tempDir = await Directory.systemTemp.createTemp('tsacdop-wave2-');
      originalPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _TestPaths(tempDir.path);
    });

    tearDown(() async {
      HttpOverrides.global = previousHttpOverrides;
      PathProviderPlatform.instance = originalPaths;
      await tempDir.delete(recursive: true);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('RefreshWorker & DownloadState use batch SQLite helpers end-to-end', () async {
      final probe = DBHelper();
      final rawDb = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 8,
          onConfigure: DBHelper.configureDatabaseForTest,
          onCreate: probe.onCreateForTest,
        ),
      );
      addTearDown(rawDb.close);
      final db = _FfiDB(rawDb);

      var requestCount = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) {
        requestCount++;
        if (req.headers.value('if-none-match') == '"etag-w2"') {
          req.response.statusCode = HttpStatus.notModified;
        } else {
          req.response.statusCode = HttpStatus.ok;
          req.response.headers.set('etag', '"etag-w2"');
          req.response.write(_sampleRss(itemCount: 3, title: 'Wave 2 Show'));
        }
        req.response.close();
      });

      final rssUrl = 'http://127.0.0.1:${server.port}/wave2.xml';
      final podcast = PodcastLocal(
        'Wave 2 Show',
        '',
        rssUrl,
        '[0, 150, 136]',
        'Author',
        'pod-w2',
        '',
        '',
        '',
        const [],
      );
      await db.savePodcastLocal(podcast);

      final cache = FeedHttpCache();
      final worker = RefreshWorker(dbHelper: db, httpCache: cache);
      addTearDown(worker.dispose);

      // 1st refresh: fetches feed, parses, and batch-writes 3 new episodes.
      var done = Completer<void>();
      void onWorker() {
        if (worker.complete && !done.isCompleted) done.complete();
      }
      worker.addListener(onWorker);
      await worker.start([]);
      await done.future.timeout(const Duration(seconds: 5));

      var saved = await db.getPodcastLocal(['pod-w2']);
      expect(saved.single.episodeCount, 3);
      expect(saved.single.updateCount, 3);
      expect(await db.getPodcastUpdateCounts('pod-w2'), 3);

      // 2nd refresh: hits 304 Not Modified -> batch clears update_count & is_new.
      done = Completer<void>();
      await worker.start([]);
      await done.future.timeout(const Duration(seconds: 5));
      worker.removeListener(onWorker);

      saved = await db.getPodcastLocal(['pod-w2']);
      expect(saved.single.episodeCount, 3);
      expect(saved.single.updateCount, 0);
      expect(await db.getPodcastUpdateCounts('pod-w2'), 0);
      expect(requestCount, 2);

      // DownloadState batch startTasks & _loadTasks use SQLite batch helpers
      // without falling back to N+1 single-row queries.
      final tasks = <Map<String, Object?>>[];
      var enqueued = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case 'loadTasks':
                return tasks.map(Map<String, Object?>.of).toList();
              case 'enqueue':
                final id = 'w2-task-${++enqueued}';
                tasks.add({
                  'task_id': id,
                  'status': DownloadTaskStatus.enqueued.index,
                  'progress': 0,
                  'url': call.arguments['url'],
                  'file_name': call.arguments['file_name'],
                  'saved_dir': call.arguments['saved_dir'],
                  'time_created': 1000,
                });
                return id;
              default:
                return null;
            }
          });

      final episodes = await db.getRssItem('pod-w2', 10, reverse: false);
      expect(episodes, hasLength(3));

      final downloadState = DownloadState(dbHelper: db);
      addTearDown(downloadState.dispose);
      await downloadState.startTasks(episodes);
      expect(enqueued, 3);
      expect(db.singleDownloadedChecks, 0);
      expect(db.singleSaveDownloadedCalls, 0);

      // Mount listener to trigger _loadTasks() -> uses getRssItemsWithUrls batch.
      final loaded = Completer<void>();
      downloadState.addListener(() {
        if (downloadState.episodeTasks.length == 3 && !loaded.isCompleted) {
          loaded.complete();
        }
      });
      await loaded.future.timeout(const Duration(seconds: 5));
      expect(db.singleUrlLookups, 0);
      expect(downloadState.episodeTasks, hasLength(3));
    });

    test('failed XML parse does not poison FeedHttpCache', () async {
      var serveBroken = true;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.set('etag', '"broken-etag"');
        req.response.write(
          serveBroken ? '<html>502 gateway</html>' : _sampleRss(itemCount: 2),
        );
        req.response.close();
      });

      final url = 'http://127.0.0.1:${server.port}/flaky.xml';
      final cache = FeedHttpCache();
      final client = FeedSyncClient(cache: cache);
      addTearDown(client.close);

      final failed = await client.fetchAndParse(url);
      expect(failed.status, FeedFetchStatus.error);
      expect(cache[url], isNull);

      serveBroken = false;
      final recovered = await client.fetchAndParse(url);
      expect(recovered.status, FeedFetchStatus.updated);
      expect(recovered.feed?.items, hasLength(2));
      expect(cache[url]?.etag, '"broken-etag"');
    });

    test('concurrent duplicate subscribes deduplicate without phantom UUIDs', () async {
      final probe = DBHelper();
      final rawDb = await databaseFactoryFfiNoIsolate.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 8,
          onConfigure: DBHelper.configureDatabaseForTest,
          onCreate: probe.onCreateForTest,
        ),
      );
      addTearDown(rawDb.close);
      final db = _FfiDB(rawDb);

      final smallArt = img.Image(width: 64, height: 64);
      img.fill(smallArt, color: img.ColorRgb8(40, 140, 200));
      final artBytes = img.encodePng(smallArt, level: 1);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((req) {
        if (req.uri.path == '/art.png') {
          req.response.statusCode = HttpStatus.ok;
          req.response.add(artBytes);
        } else {
          req.response.statusCode = HttpStatus.ok;
          req.response.write('''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>Dup Show</title>
    <link>https://example.com</link>
    <description>Desc</description>
    <itunes:image href="http://127.0.0.1:${server.port}/art.png" />
    <item>
      <title>Ep 1</title>
      <pubDate>Mon, 01 Jan 2024 00:00:00 +0000</pubDate>
      <enclosure url="https://example.com/dup-1.mp3" length="100" type="audio/mpeg" />
    </item>
  </channel>
</rss>''');
        }
        req.response.close();
      });

      final groupList = GroupList(dbHelper: db);
      addTearDown(groupList.dispose);
      await groupList.addGroup(PodcastGroup('Home'));

      final rssUrl = 'http://127.0.0.1:${server.port}/dup.xml';
      final done = Completer<void>();
      groupList.addListener(() {
        if (!groupList.created &&
            groupList.groups.any((g) => g!.name == 'Tech') &&
            !done.isCompleted) {
          done.complete();
        }
      });

      // Fire two concurrent subscribes for the exact same RSS URL (different groups).
      await Future.wait([
        groupList.setSubscribeItem(SubscribeItem(rssUrl, 'Dup Show', group: 'Home')),
        groupList.setSubscribeItem(SubscribeItem(rssUrl, 'Dup Show', group: 'Tech')),
      ]);
      await done.future.timeout(const Duration(seconds: 5));

      final savedPods = await db.getPodcastLocalAll();
      expect(savedPods, hasLength(1));
      final homeGroup = groupList.groups.firstWhere((g) => g!.name == 'Home')!;
      final techGroup = groupList.groups.firstWhere((g) => g!.name == 'Tech')!;
      expect(homeGroup.podcastList, [savedPods.single.id]);
      expect(techGroup.podcastList, [savedPods.single.id]);
    });
  });
}
