import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tsacdop/local_storage/download_storage.dart';
import 'package:tsacdop/local_storage/key_value_storage.dart';
import 'package:tsacdop/local_storage/sqflite_localpodcast.dart';
import 'package:tsacdop/state/podcast_group.dart';
import 'package:tsacdop/type/episodebrief.dart';
import 'package:tsacdop/type/media_cache.dart';
import 'package:tsacdop/type/play_histroy.dart';
import 'package:tsacdop/type/playlist.dart';
import 'package:tsacdop/type/podcastlocal.dart';
import 'package:webfeed/webfeed.dart';

class _TestDBHelper extends DBHelper {
  final Database db;
  int singleUrlQueries = 0;
  _TestDBHelper(this.db);

  @override
  Future<Database> get database async => db;

  @override
  Future<EpisodeBrief?> getRssItemWithUrl(String? url) {
    singleUrlQueries++;
    return super.getRssItemWithUrl(url);
  }
}

class _InMemoryMockDB extends DBHelper {
  final Map<String, EpisodeBrief> items;
  _InMemoryMockDB(this.items);

  @override
  Future<EpisodeBrief?> getRssItemWithUrl(String? url) async => items[url];
}

RssFeed _buildSyntheticFeed(
  int count, {
  String prefix = 'https://example.com/ep',
  int startIndex = 0,
  bool includeMissingEnclosure = false,
  bool includeXimalaya = false,
}) {
  final buffer = StringBuffer(
    '<?xml version="1.0" encoding="UTF-8"?>'
    '<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">'
    '<channel><title>Bench Pod</title>',
  );
  for (var i = startIndex; i < startIndex + count; i++) {
    final day = (i % 28) + 1;
    final dayStr = day.toString().padLeft(2, '0');
    final hourStr = (i % 24).toString().padLeft(2, '0');
    final minStr = (i % 60).toString().padLeft(2, '0');
    buffer.write('<item>');
    buffer.write('<title>Episode $i</title>');
    buffer.write('<description>Description for episode $i</description>');
    buffer.write('<pubDate>Mon, $dayStr Jan 2024 $hourStr:$minStr:00 +0000</pubDate>');
    buffer.write('<itunes:duration>00:30:00</itunes:duration>');
    if (!(includeMissingEnclosure && i == startIndex + 1)) {
      final url = (includeXimalaya && i == startIndex)
          ? 'https://audio.ximalaya.com/track?url=https://cdn.example.com/xm_$i.mp3'
          : '$prefix$i.mp3';
      buffer.write('<enclosure url="$url" length="${1000 + i}" type="audio/mpeg" />');
    }
    buffer.write('</item>');
  }
  buffer.write('</channel></rss>');
  return RssFeed.parse(buffer.toString());
}

void main() {
  sqfliteFfiInit();

  group('SQLite schema, PRAGMAs, and non-destructive migrations', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tsacdop-db-opt-');
    });

    tearDown(() async {
      await tempDir.delete(recursive: true);
    });

    test('configures WAL/PRAGMAs and creates all v8 indexes on file DB', () async {
      final dbPath = p.join(tempDir.path, 'fresh_v8.db');
      final probe = DBHelper();
      final db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 8,
          onConfigure: DBHelper.configureDatabaseForTest,
          onCreate: probe.onCreateForTest,
          onUpgrade: probe.onUpgradeForTest,
        ),
      );
      addTearDown(db.close);

      final journal = await db.rawQuery('PRAGMA journal_mode');
      expect(
        (journal.first.values.first as String).toLowerCase(),
        'wal',
      );
      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index'",
      );
      final indexNames = {for (final r in indexes) r['name'] as String};
      expect(
        indexNames,
        containsAll([
          'podcast_search',
          'episode_search',
          'idx_podcast_add_date',
          'idx_episodes_feed_ms',
          'idx_episodes_ms',
          'idx_episodes_is_new_ms',
          'idx_episodes_feed_is_new',
          'idx_episodes_liked_ms',
          'idx_episodes_liked_date',
          'idx_episodes_media_id',
          'idx_episodes_downloaded',
          'idx_play_history_url_listen',
          'idx_play_history_url_date',
          'idx_play_history_add_date',
          'idx_subscribe_history_add_date',
        ]),
      );
    });

    test('upgrades v1 -> v8 cleanly preserving all user data', () async {
      final dbPath = p.join(tempDir.path, 'upgrade_v1.db');
      final v1Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute(
              """CREATE TABLE PodcastLocal(id TEXT PRIMARY KEY,title TEXT,
                imageUrl TEXT,rssUrl TEXT UNIQUE, primaryColor TEXT, author TEXT,
                description TEXT, add_date INTEGER, imagePath TEXT, provider TEXT, link TEXT,
                background_image TEXT DEFAULT '', hosts TEXT DEFAULT '',update_count INTEGER DEFAULT 0,
                episode_count INTEGER DEFAULT 0)""",
            );
            await db.execute(
              """CREATE TABLE Episodes(id INTEGER PRIMARY KEY,title TEXT,
                enclosure_url TEXT UNIQUE, enclosure_length INTEGER, pubDate TEXT,
                description TEXT, feed_id TEXT, feed_link TEXT, milliseconds INTEGER,
                duration INTEGER DEFAULT 0, explicit INTEGER DEFAULT 0, liked INTEGER DEFAULT 0,
                liked_date INTEGER DEFAULT 0, downloaded TEXT DEFAULT 'ND',
                download_date INTEGER DEFAULT 0, media_id TEXT, is_new INTEGER DEFAULT 0)""",
            );
            await db.execute(
              """CREATE TABLE PlayHistory(id INTEGER PRIMARY KEY, title TEXT, enclosure_url TEXT,
                seconds REAL, seek_value REAL, add_date INTEGER, listen_time INTEGER DEFAULT 0)""",
            );
            await db.execute(
              """CREATE TABLE SubscribeHistory(id TEXT PRIMARY KEY, title TEXT, rss_url TEXT UNIQUE,
                add_date INTEGER, remove_date INTEGER DEFAULT 0, status INTEGER DEFAULT 0)""",
            );
            await db.insert('PodcastLocal', {
              'id': 'pod-1',
              'title': 'Legacy Pod',
              'rssUrl': 'https://example.com/rss.xml',
              'add_date': 1000,
              'imagePath': '',
            });
            await db.insert('Episodes', {
              'title': 'Legacy Ep',
              'enclosure_url': 'https://example.com/1.mp3',
              'feed_id': 'pod-1',
              'milliseconds': 2000,
              'media_id': 'https://example.com/1.mp3',
            });
          },
        ),
      );
      await v1Db.close();

      final probe = DBHelper();
      final v8Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 8,
          onConfigure: DBHelper.configureDatabaseForTest,
          onCreate: probe.onCreateForTest,
          onUpgrade: probe.onUpgradeForTest,
        ),
      );
      addTearDown(v8Db.close);

      final helper = _TestDBHelper(v8Db);
      final podcasts = await helper.getPodcastLocalAll();
      expect(podcasts, hasLength(1));
      expect(podcasts.first.id, 'pod-1');
      expect(podcasts.first.funding, isEmpty);
      expect(await helper.getHideNewMark('pod-1'), isFalse);

      final ep = await helper.getRssItemWithUrl('https://example.com/1.mp3');
      expect(ep, isNotNull);
      expect(ep!.title, 'Legacy Ep');
      expect(ep.chapterLink, '');
      expect(ep.episodeImage, '');
    });

    test(
      'upgrades v8 -> v9 with guid column and deduplicates refreshed episodes with rotating URLs',
      () async {
        final dbPath = p.join(tempDir.path, 'upgrade_v9_dedup.db');
        final probe = DBHelper();
        final v8Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 8,
            onConfigure: DBHelper.configureDatabaseForTest,
            onCreate: (db, version) async {
              // Simulate an existing v8 database without guid column.
              await db.execute(
                """CREATE TABLE PodcastLocal(id TEXT PRIMARY KEY,title TEXT,
                  imageUrl TEXT,rssUrl TEXT UNIQUE, primaryColor TEXT, author TEXT,
                  description TEXT, add_date INTEGER, imagePath TEXT, provider TEXT, link TEXT,
                  background_image TEXT DEFAULT '', hosts TEXT DEFAULT '',update_count INTEGER DEFAULT 0,
                  episode_count INTEGER DEFAULT 0, skip_seconds INTEGER DEFAULT 0,
                  auto_download INTEGER DEFAULT 0, skip_seconds_end INTEGER DEFAULT 0,
                  never_update INTEGER DEFAULT 0, funding TEXT DEFAULT '[]',
                  hide_new_mark INTEGER DEFAULT 0 )""",
              );
              await db.execute(
                """CREATE TABLE Episodes(id INTEGER PRIMARY KEY,title TEXT,
                  enclosure_url TEXT UNIQUE, enclosure_length INTEGER, pubDate TEXT,
                  description TEXT, feed_id TEXT, feed_link TEXT, milliseconds INTEGER,
                  duration INTEGER DEFAULT 0, explicit INTEGER DEFAULT 0, liked INTEGER DEFAULT 0,
                  liked_date INTEGER DEFAULT 0, downloaded TEXT DEFAULT 'ND',
                  download_date INTEGER DEFAULT 0, media_id TEXT, is_new INTEGER DEFAULT 0,
                  chapter_link TEXT DEFAULT '', hosts TEXT DEFAULT '', episode_image TEXT DEFAULT '')""",
              );
              await db.execute(
                """CREATE TABLE PlayHistory(id INTEGER PRIMARY KEY, title TEXT, enclosure_url TEXT,
                  seconds REAL, seek_value REAL, add_date INTEGER, listen_time INTEGER DEFAULT 0)""",
              );
              await db.execute(
                """CREATE TABLE SubscribeHistory(id TEXT PRIMARY KEY, title TEXT, rss_url TEXT UNIQUE,
                  add_date INTEGER, remove_date INTEGER DEFAULT 0, status INTEGER DEFAULT 0)""",
              );
            },
          ),
        );
        await v8Db.insert('PodcastLocal', {
          'id': 'pod-dup',
          'title': 'Patreon Pod',
          'rssUrl': 'https://patreon.example/rss',
          'add_date': 1000,
          'imagePath': '',
        });
        await v8Db.insert('Episodes', {
          'title': 'Episode One',
          'enclosure_url': 'https://cdn.example/ep1.mp3?token=old1',
          'pubDate': 'Mon, 01 Jan 2024 10:00:00 +0000',
          'feed_id': 'pod-dup',
          'milliseconds': DateTime.utc(2024, 1, 1, 10).millisecondsSinceEpoch,
          'media_id': 'https://cdn.example/ep1.mp3?token=old1',
        });
        await v8Db.close();

        final v9Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 9,
            onConfigure: DBHelper.configureDatabaseForTest,
            onCreate: probe.onCreateForTest,
            onUpgrade: probe.onUpgradeForTest,
          ),
        );
        addTearDown(v9Db.close);
        final helper = _TestDBHelper(v9Db);
        const pod = PodcastLocal(
          'Patreon Pod',
          '',
          'https://patreon.example/rss',
          '',
          '',
          'pod-dup',
          '',
          '',
          '',
          [],
        );

        // Refresh 1: Episode One has rotated URL + guid (matches legacy row by
        // title+pubDate and backfills guid), Episode Two is genuinely new.
        final feed1 = RssFeed.parse('''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel><title>Patreon Pod</title>
  <item>
    <title>Episode One</title>
    <guid>guid-ep-1</guid>
    <pubDate>Mon, 01 Jan 2024 10:00:00 +0000</pubDate>
    <enclosure url="https://cdn.example/ep1.mp3?token=rotated2" length="1000" type="audio/mpeg" />
  </item>
  <item>
    <title>Episode Two</title>
    <guid>guid-ep-2</guid>
    <pubDate>Tue, 02 Jan 2024 10:00:00 +0000</pubDate>
    <enclosure url="https://cdn.example/ep2.mp3?token=aaa" length="2000" type="audio/mpeg" />
  </item>
  <item>
    <title>Episode No Guid</title>
    <pubDate>Wed, 03 Jan 2024 10:00:00 +0000</pubDate>
    <enclosure url="https://cdn.example/ep3.mp3?ts=100" length="3000" type="audio/mpeg" />
  </item>
</channel></rss>''');

        final added1 = await helper.updatePodcastRssFromFeed(pod, feed1);
        expect(added1, 2);

        // Refresh 2: All 3 episodes rotate URLs; Episode One even tweaks its
        // title (caught via backfilled guid), Episode No Guid keeps title+pubDate.
        final feed2 = RssFeed.parse('''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel><title>Patreon Pod</title>
  <item>
    <title>Episode One (Remastered)</title>
    <guid>guid-ep-1</guid>
    <pubDate>Mon, 01 Jan 2024 10:00:00 +0000</pubDate>
    <enclosure url="https://cdn.example/ep1.mp3?token=rotated3" length="1000" type="audio/mpeg" />
  </item>
  <item>
    <title>Episode Two</title>
    <guid>guid-ep-2</guid>
    <pubDate>Tue, 02 Jan 2024 10:00:00 +0000</pubDate>
    <enclosure url="https://cdn.example/ep2.mp3?token=bbb" length="2000" type="audio/mpeg" />
  </item>
  <item>
    <title>Episode No Guid</title>
    <pubDate>Wed, 03 Jan 2024 10:00:00 +0000</pubDate>
    <enclosure url="https://cdn.example/ep3.mp3?ts=200" length="3000" type="audio/mpeg" />
  </item>
</channel></rss>''');

        final added2 = await helper.updatePodcastRssFromFeed(pod, feed2);
        expect(added2, 0);

        final episodes = await helper.getRssItem('pod-dup', -1);
        expect(episodes, hasLength(3));
      },
    );

    test('upgrades broken v7 (missing hide_new_mark) -> v8 safely', () async {
      final dbPath = p.join(tempDir.path, 'broken_v7.db');
      final v7Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 7,
          onCreate: (db, version) async {
            await db.execute(
              """CREATE TABLE PodcastLocal(id TEXT PRIMARY KEY,title TEXT,
                imageUrl TEXT,rssUrl TEXT UNIQUE, primaryColor TEXT, author TEXT,
                description TEXT, add_date INTEGER, imagePath TEXT, provider TEXT, link TEXT,
                background_image TEXT DEFAULT '', hosts TEXT DEFAULT '',update_count INTEGER DEFAULT 0,
                episode_count INTEGER DEFAULT 0, skip_seconds INTEGER DEFAULT 0,
                auto_download INTEGER DEFAULT 0, skip_seconds_end INTEGER DEFAULT 0,
                never_update INTEGER DEFAULT 0, funding TEXT DEFAULT '[]')""",
            );
            await db.execute(
              """CREATE TABLE Episodes(id INTEGER PRIMARY KEY,title TEXT,
                enclosure_url TEXT UNIQUE, enclosure_length INTEGER, pubDate TEXT,
                description TEXT, feed_id TEXT, feed_link TEXT, milliseconds INTEGER,
                duration INTEGER DEFAULT 0, explicit INTEGER DEFAULT 0, liked INTEGER DEFAULT 0,
                liked_date INTEGER DEFAULT 0, downloaded TEXT DEFAULT 'ND',
                download_date INTEGER DEFAULT 0, media_id TEXT, is_new INTEGER DEFAULT 0,
                chapter_link TEXT DEFAULT '', hosts TEXT DEFAULT '', episode_image TEXT DEFAULT '')""",
            );
            await db.execute(
              """CREATE TABLE PlayHistory(id INTEGER PRIMARY KEY, title TEXT, enclosure_url TEXT,
                seconds REAL, seek_value REAL, add_date INTEGER, listen_time INTEGER DEFAULT 0)""",
            );
            await db.execute(
              """CREATE TABLE SubscribeHistory(id TEXT PRIMARY KEY, title TEXT, rss_url TEXT UNIQUE,
                add_date INTEGER, remove_date INTEGER DEFAULT 0, status INTEGER DEFAULT 0)""",
            );
          },
        ),
      );
      await v7Db.close();

      final probe = DBHelper();
      final v8Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 8,
          onConfigure: DBHelper.configureDatabaseForTest,
          onCreate: probe.onCreateForTest,
          onUpgrade: probe.onUpgradeForTest,
        ),
      );
      addTearDown(v8Db.close);

      final cols = await v8Db.rawQuery('PRAGMA table_info(PodcastLocal)');
      expect(cols.any((c) => c['name'] == 'hide_new_mark'), isTrue);
    });
  });

  group('DBHelper query plans, batching, and additive helpers', () {
    late Database db;
    late _TestDBHelper helper;

    setUp(() async {
      final probe = DBHelper();
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 8,
          onConfigure: DBHelper.configureDatabaseForTest,
          onCreate: probe.onCreateForTest,
          onUpgrade: probe.onUpgradeForTest,
        ),
      );
      helper = _TestDBHelper(db);
    });

    tearDown(() async => db.close());

    test('EXPLAIN QUERY PLAN uses indexes and avoids GROUP BY temp B-tree', () async {
      final plan = await db.rawQuery(
        """EXPLAIN QUERY PLAN
        SELECT E.title, E.enclosure_url FROM Episodes E
        INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.feed_id = ?
          AND NOT EXISTS (
            SELECT 1 FROM PlayHistory H
            WHERE H.enclosure_url = E.enclosure_url AND H.listen_time > 0
          )
        ORDER BY E.milliseconds DESC LIMIT 20""",
        ['pod-1'],
      );
      final details = plan.map((r) => r['detail'].toString()).join('\n');
      expect(details, contains('idx_episodes_feed_ms'));
      expect(details, contains('idx_play_history_url_listen'));
      expect(details, isNot(contains('TEMP B-TREE')));
    });

    test('getPodcastLocal preserves input order and funding per podcast', () async {
      for (final (id, funding, neverUpdate) in [
        ('p1', ['https://donate.example.com/1'], false),
        ('p2', <String>[], true),
        ('p3', ['https://donate.example.com/3'], false),
      ]) {
        await helper.savePodcastLocal(
          PodcastLocal(
            'Pod $id',
            'https://img/$id.png',
            'https://rss/$id.xml',
            '[10, 20, 30]',
            'Author',
            id,
            '',
            '',
            '',
            funding,
          ),
        );
        if (neverUpdate) {
          await helper.saveNeverUpdate(id, boo: true);
        }
      }

      final ordered = await helper.getPodcastLocal(['p3', null, 'p1', 'missing', 'p2']);
      expect(ordered.map((p) => p.id).toList(), ['p3', 'p1', 'p2']);
      expect(ordered[0].funding, ['https://donate.example.com/3']);
      expect(ordered[1].funding, ['https://donate.example.com/1']);
      expect(ordered[2].funding, isEmpty);

      final updateOnly = await helper.getPodcastLocal(['p3', 'p2', 'p1'], updateOnly: true);
      expect(updateOnly.map((p) => p.id).toList(), ['p3', 'p1']);

      final all = await helper.getPodcastLocalAll();
      final byId = {for (final p in all) p.id!: p};
      expect(byId['p1']!.funding, ['https://donate.example.com/1']);
      expect(byId['p2']!.funding, isEmpty);
      expect(byId['p3']!.funding, ['https://donate.example.com/3']);
    });

    test('savePodcastRss, updatePodcastRssFromFeed & clearPodcastUpdateCountsBatch', () async {
      final podcast = PodcastLocal(
        'Feed Pod',
        'https://img/feed.png',
        'https://rss/feed.xml',
        '[50, 100, 150]',
        'Author',
        'feed-1',
        '',
        '',
        '',
        const [],
      );
      await helper.savePodcastLocal(podcast);

      final initialFeed = _buildSyntheticFeed(
        10,
        includeMissingEnclosure: true,
        includeXimalaya: true,
      );
      final totalItems = await helper.savePodcastRss(initialFeed, 'feed-1');
      expect(totalItems, 10);
      // 1 item had no enclosure so 9 rows inserted; Ximalaya URL normalized.
      expect(await helper.getPodcastCounts('feed-1'), 9);
      final xm = await helper.getRssItemWithUrl('https://cdn.example.com/xm_0.mp3');
      expect(xm, isNotNull);

      // Update with 3 new episodes + existing 9.
      final updatedFeed = _buildSyntheticFeed(12, startIndex: 0);
      final added = await helper.updatePodcastRssFromFeed(podcast, updatedFeed);
      // Items 1, 10, 11 are genuinely new; item 0 (same title + pubDate,
      // different enclosure URL) is deduplicated instead of duplicated.
      expect(added, 3);
      expect(await helper.getPodcastUpdateCounts('feed-1'), 3);

      // Skipping unchanged feed with removeMark=1 keeps is_new but resets update_count.
      await helper.clearPodcastUpdateCountsBatch(['feed-1'], removeMark: 1);
      expect(await helper.getPodcastUpdateCounts('feed-1'), 3);
      final podRows = await helper.getPodcastLocal(['feed-1']);
      expect(podRows.single.updateCount, 0);

      // removeMark=0 clears both update_count and is_new.
      await helper.clearPodcastUpdateCountsBatch(['feed-1'], removeMark: 0);
      expect(await helper.getPodcastUpdateCounts('feed-1'), 0);
    });

    test('batch read/write helpers match single-item APIs exactly', () async {
      for (final id in ['f1', 'f2']) {
        await helper.savePodcastLocal(
          PodcastLocal(
            'Pod $id',
            'https://img/$id.png',
            'https://rss/$id.xml',
            '[10, 20, 30]',
            'Author',
            id,
            '',
            '',
            '',
            const [],
          ),
        );
      }

      for (var i = 0; i < 6; i++) {
        final feedId = i < 4 ? 'f1' : 'f2';
        await db.insert('Episodes', {
          'title': 'Ep $i',
          'enclosure_url': 'https://example.com/ep$i.mp3',
          'enclosure_length': 1000 + i,
          'feed_id': feedId,
          'milliseconds': (i + 1) * 1000,
          'duration': 600,
          'explicit': 0,
          'liked': 0,
          'downloaded': 'ND',
          'download_date': 0,
          'media_id': 'https://example.com/ep$i.mp3',
          'is_new': i.isEven ? 1 : 0,
        });
      }

      // getPodcastUpdateCountsBatch
      final newCounts = await helper.getPodcastUpdateCountsBatch(['f1', 'f2', 'f3']);
      expect(newCounts, {'f1': 2, 'f2': 1, 'f3': 0});

      // getRssItemsTopBatch
      final tops = await helper.getRssItemsTopBatch(['f1', 'f2', 'f3'], limitPerFeed: 2);
      expect(tops['f1']!.map((e) => e.title).toList(), ['Ep 3', 'Ep 2']);
      expect(tops['f2']!.map((e) => e.title).toList(), ['Ep 5', 'Ep 4']);
      expect(tops['f3'], isEmpty);

      // getRssItemsWithUrls
      final urls = [
        'https://example.com/ep0.mp3',
        'https://example.com/ep5.mp3',
        'https://example.com/missing.mp3',
      ];
      final fetched = await helper.getRssItemsWithUrls(urls);
      expect(fetched.keys, containsAll(['https://example.com/ep0.mp3', 'https://example.com/ep5.mp3']));
      expect(fetched.containsKey('https://example.com/missing.mp3'), isFalse);

      // saveDownloadedBatch + saveMediaId + getDownloadedUrls
      await helper.saveDownloadedBatch({
        'https://example.com/ep0.mp3': 'task-0',
        'https://example.com/ep1.mp3': 'task-1',
      });
      await helper.saveMediaId('https://example.com/ep0.mp3', 'file:///ep0.mp3', 'task-0', 5000);
      final downloaded = await helper.getDownloadedUrls([
        'https://example.com/ep0.mp3',
        'https://example.com/ep1.mp3',
      ]);
      expect(downloaded, {'https://example.com/ep0.mp3'});

      // setLikedBatch, saveHistoriesBatch, getEpisodeStates, markNotListenedBatch
      await helper.setLikedBatch(['https://example.com/ep0.mp3', 'https://example.com/ep2.mp3'], true);
      await helper.saveHistoriesBatch([
        PlayHistory('Ep 0', 'https://example.com/ep0.mp3', 120, 1.0),
        PlayHistory('Ep 1', 'https://example.com/ep1.mp3', 30, 0.2),
        PlayHistory('Local', 'file:///ignored.mp3', 60, 1.0),
      ]);

      final states = await helper.getEpisodeStates([
        'https://example.com/ep0.mp3',
        'https://example.com/ep1.mp3',
        'https://example.com/ep2.mp3',
      ]);
      expect(states['https://example.com/ep0.mp3'], (listened: 1, liked: true, downloaded: true));
      expect(states['https://example.com/ep1.mp3'], (listened: 0, liked: false, downloaded: false));
      expect(states['https://example.com/ep2.mp3'], (listened: 0, liked: true, downloaded: false));

      await helper.markNotListenedBatch(['https://example.com/ep0.mp3']);
      expect(await helper.isListened('https://example.com/ep0.mp3'), 0);

      await helper.setLikedBatch(['https://example.com/ep2.mp3'], false);
      expect(await helper.isLiked('https://example.com/ep2.mp3'), isFalse);
    });

    test('getListenMinsByDays matches listenMins(days - i) exactly', () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      for (var d = 1; d <= 7; d++) {
        final ts = today.subtract(Duration(days: d)).add(const Duration(hours: 12));
        await db.insert('PlayHistory', {
          'title': 'Day $d',
          'enclosure_url': 'https://example.com/d$d.mp3',
          'seconds': d * 120.0,
          'seek_value': 1.0,
          'add_date': ts.millisecondsSinceEpoch,
          'listen_time': 1,
        });
      }

      final batch = await helper.getListenMinsByDays(7);
      final single = <double>[
        for (var i = 0; i < 7; i++) await helper.listenMins(7 - i),
      ];
      expect(batch, single);
      expect(batch, [14.0, 12.0, 10.0, 8.0, 6.0, 4.0, 2.0]);
    });

    test('getOutdatedEpisode returns deduplicated union without duplicate rows', () async {
      await helper.savePodcastLocal(
        PodcastLocal('Pod', '', 'https://rss/p.xml', '[0,0,0]', '', 'p', '', '', '', const []),
      );
      await db.insert('Episodes', {
        'title': 'Both Old And Played',
        'enclosure_url': 'https://example.com/both.mp3',
        'enclosure_length': 100,
        'feed_id': 'p',
        'milliseconds': 2000,
        'duration': 60,
        'explicit': 0,
        'downloaded': 't1',
        'download_date': 100,
        'media_id': 'file:///both.mp3',
        'is_new': 0,
      });
      await db.insert('Episodes', {
        'title': 'Recent Played',
        'enclosure_url': 'https://example.com/played.mp3',
        'enclosure_length': 100,
        'feed_id': 'p',
        'milliseconds': 3000,
        'duration': 60,
        'explicit': 0,
        'downloaded': 't2',
        'download_date': 999999,
        'media_id': 'file:///played.mp3',
        'is_new': 0,
      });
      await db.insert('PlayHistory', {
        'title': 'Both Old And Played',
        'enclosure_url': 'https://example.com/both.mp3',
        'seconds': 60,
        'seek_value': 1.0,
        'add_date': 1000,
        'listen_time': 1,
      });
      await db.insert('PlayHistory', {
        'title': 'Recent Played',
        'enclosure_url': 'https://example.com/played.mp3',
        'seconds': 60,
        'seek_value': 1.0,
        'add_date': 2000,
        'listen_time': 1,
      });

      final outdatedOnly = await helper.getOutdatedEpisode(500, deletePlayed: false);
      expect(outdatedOnly.map((e) => e.enclosureUrl).toList(), [
        'https://example.com/both.mp3',
      ]);

      final outdatedAndPlayed = await helper.getOutdatedEpisode(500, deletePlayed: true);
      expect(outdatedAndPlayed.map((e) => e.enclosureUrl).toList(), [
        'https://example.com/played.mp3',
        'https://example.com/both.mp3',
      ]);
    });

    test('Playlist.getPlaylist batches on SQLite DB and falls back on mock DB', () async {
      await helper.savePodcastLocal(
        PodcastLocal('Pod', '', 'https://rss/p.xml', '[0,0,0]', '', 'p', '', '', '', const []),
      );
      final urls = <String>[];
      for (var i = 0; i < 5; i++) {
        final url = 'https://example.com/pl_$i.mp3';
        urls.add(url);
        await db.insert('Episodes', {
          'title': 'PL $i',
          'enclosure_url': url,
          'enclosure_length': 100,
          'feed_id': 'p',
          'milliseconds': i * 1000,
          'duration': 60,
          'explicit': 0,
          'media_id': url,
          'is_new': 0,
        });
      }

      final sqlPlaylist = Playlist(
        'Queue',
        episodeList: [...urls, 'https://example.com/missing.mp3'],
        dbHelper: helper,
      );
      await sqlPlaylist.getPlaylist();
      expect(sqlPlaylist.episodes.map((e) => e!.enclosureUrl).toList(), urls);
      expect(sqlPlaylist.episodeList, urls);
      // Used SQL batch path, NOT N+1 getRssItemWithUrl!
      expect(helper.singleUrlQueries, 0);

      // In-memory mock subclass that doesn't override database falls back cleanly.
      const mockEp = EpisodeBrief(
        'Mock',
        'https://example.com/mock.mp3',
        10,
        100,
        'Pod',
        null,
        60,
        0,
        '',
        0,
      );
      final mockPlaylist = Playlist(
        'MockQ',
        episodeList: ['https://example.com/mock.mp3', 'https://example.com/nope.mp3'],
        dbHelper: _InMemoryMockDB({'https://example.com/mock.mp3': mockEp}),
      );
      await mockPlaylist.getPlaylist();
      expect(mockPlaylist.episodes, [mockEp]);
      expect(mockPlaylist.episodeList, ['https://example.com/mock.mp3']);
    });
  });

  group('KeyValueStorage cache invalidation & defensive copies', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('caches parsed values, returns defensive copies, and invalidates on mock reset', () async {
      await KeyValueStorage.warmUp();
      final menuStorage = KeyValueStorage(episodePopupMenuKey);
      final menu1 = await menuStorage.getMenu();
      expect(menu1, [0, 1, 2, 13, 14, 15]);
      // Mutating caller list must not corrupt cache.
      menu1.add(99);
      final menu2 = await menuStorage.getMenu();
      expect(menu2, [0, 1, 2, 13, 14, 15]);

      await menuStorage.saveMenu([0, 1, 2]);
      expect(await menuStorage.getMenu(), [0, 1, 2]);

      // Resetting SharedPreferences invalidates cache automatically.
      SharedPreferences.setMockInitialValues({});
      expect(await menuStorage.getMenu(), [0, 1, 2, 13, 14, 15]);
    });

    test('groups and playlists caches reflect updates and prevent aliasing', () async {
      final groupStorage = KeyValueStorage(groupsKey);
      final g1 = await groupStorage.getGroups();
      expect(g1, hasLength(1));
      g1!.first.podcastList.add('mutated');
      final g2 = await groupStorage.getGroups();
      expect(g2!.first.podcastList, isEmpty);

      await groupStorage.saveGroup([
        GroupEntity('Tech', 'g-tech', '#112233', ['pod-a']),
      ]);
      final g3 = await groupStorage.getGroups();
      expect(g3!.single.name, 'Tech');
      expect(g3.single.podcastList, ['pod-a']);

      final playlistStorage = KeyValueStorage(playlistsAllKey);
      await playlistStorage.savePlaylists([
        PlaylistEntity('Queue', 'q1', false, ['https://example.com/1.mp3']),
      ]);
      final p1 = await playlistStorage.getPlaylists();
      expect(p1!.single.episodeList, ['https://example.com/1.mp3']);
      p1.single.episodeList.clear();
      final p2 = await playlistStorage.getPlaylists();
      expect(p2!.single.episodeList, ['https://example.com/1.mp3']);
    });
  });

  group('Avatar & color caches in EpisodeBrief / PodcastLocal', () {
    late Directory tempDir;

    setUp(() async {
      invalidateLocalFileExistsCache();
      tempDir = await Directory.systemTemp.createTemp('tsacdop-avatar-');
    });

    tearDown(() async {
      invalidateLocalFileExistsCache();
      await tempDir.delete(recursive: true);
    });

    test('avatarImage caches local file existence and supports invalidation', () async {
      final file = File(p.join(tempDir.path, 'cover.png'));
      await file.writeAsBytes([1, 2, 3]);

      final episode = EpisodeBrief(
        'Ep',
        'https://example.com/1.mp3',
        100,
        1000,
        'Pod',
        '[20, 80, 140]',
        60,
        0,
        file.path,
        0,
        episodeImage: 'https://example.com/art.jpg',
      );
      expect(episode.avatarImage, isA<FileImage>());

      await file.delete();
      invalidateLocalFileExistsCache(file.path);
      expect(episode.avatarImage, isA<CachedNetworkImageProvider>());

      final podcast = PodcastLocal(
        'Pod',
        '',
        'https://rss/p.xml',
        '[20, 80, 140]',
        '',
        'id',
        '',
        '',
        '',
        const [],
      );
      expect(podcast.avatarImage, same(backupAvatarImage));
    });

    testWidgets('cardColor and backgroudColor derive consistent faithful podcast tints', (tester) async {
      late Color epCard;
      late Color epBg;
      late Color podCard;
      late Color taupeCard;

      final episode = EpisodeBrief(
        'Ep',
        'https://example.com/1.mp3',
        100,
        1000,
        'Pod',
        '[20, 80, 140]',
        60,
        0,
        '',
        0,
      );
      final podcast = PodcastLocal(
        'Pod',
        '',
        'https://rss/p.xml',
        '[20, 80, 140]',
        '',
        'id',
        '',
        '',
        '',
        const [],
      );
      final taupePodcast = PodcastLocal(
        'Taupe',
        '',
        'https://rss/t.xml',
        '[110, 102, 95]',
        '',
        'id2',
        '',
        '',
        '',
        const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: Builder(
            builder: (context) {
              epCard = episode.cardColor(context);
              epBg = episode.backgroudColor(context);
              podCard = podcast.cardColor(context);
              taupeCard = taupePodcast.cardColor(context);
              return const SizedBox();
            },
          ),
        ),
      );

      expect(epCard, podCard);
      expect(epCard, isNot(equals(taupeCard)));
      // Blue seed stays distinctly cool/blue, while neutral taupe stays low-saturation.
      expect(epCard.b, greaterThan(epCard.r));
      expect(HSLColor.fromColor(taupeCard).saturation, lessThan(0.15));
      expect(epBg, const Color.fromRGBO(20, 80, 140, 1));
    });
  });

  test('measureDownloadStorage batches >32 files across nested directories', () async {
    final dir1 = await Directory.systemTemp.createTemp('tsacdop-dl1-');
    final dir2 = await Directory.systemTemp.createTemp('tsacdop-dl2-');
    addTearDown(() async {
      await dir1.delete(recursive: true);
      await dir2.delete(recursive: true);
    });

    var expectedBytes = 0;
    for (var i = 0; i < 75; i++) {
      final target = i.isEven ? dir1 : dir2;
      final bytes = List<int>.filled(i + 1, 1);
      expectedBytes += bytes.length;
      await File(p.join(target.path, 'ep_$i.mp3')).writeAsBytes(bytes);
    }

    final result = await measureDownloadStorage([dir1, dir2]);
    expect(result, (bytes: expectedBytes, files: 75));
  });
}
