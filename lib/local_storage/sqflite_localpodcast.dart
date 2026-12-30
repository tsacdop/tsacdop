import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:webfeed/webfeed.dart';

import '../type/download_sort.dart';
import '../type/episodebrief.dart';
import '../type/media_cache.dart';
import '../type/play_histroy.dart';
import '../type/podcastlocal.dart';
import '../type/sub_history.dart';

enum Filter { downloaded, liked, search, all }

const localFolderId = "46e48103-06c7-4fe1-a0b1-68aa7205b7f0";

const int _sqlChunkSize = 900;

const String _notListenedPredicate =
    'NOT EXISTS (SELECT 1 FROM PlayHistory H '
    'WHERE H.enclosure_url = E.enclosure_url AND H.listen_time > 0)';

const String _listenedPredicate =
    'EXISTS (SELECT 1 FROM PlayHistory H '
    'WHERE H.enclosure_url = E.enclosure_url AND H.listen_time > 0)';

class DBHelper {
  static Database? _sharedDb;
  static Future<Database>? _sharedDbFuture;

  static final Dio _rssDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 20),
    ),
  );

  static final RegExp _yyyyRegExp = RegExp(r'[1-2][0-9]{3}');
  static final RegExp _hhmmRegExp = RegExp(r'[0-2][0-9]\:[0-5][0-9]');
  static final RegExp _ddmmmRegExp = RegExp(r'[0-3][0-9]\s[A-Z][a-z]{2}');
  static final RegExp _mmDdRegExp = RegExp(
    r'([1-2][0-9]{3}\-[0-1]|\s)[0-9]\-[0-3][0-9]',
  );

  static final DateFormat _rfc822WithDayFormat = DateFormat(
    'EEE, dd MMM yyyy HH:mm:ss Z',
    'en_US',
  );
  static final DateFormat _rfc822NoDayFormat = DateFormat(
    'dd MMM yyyy HH:mm:ss Z',
    'en_US',
  );
  static final DateFormat _rfc822NoSecFormat = DateFormat(
    'EEE, dd MMM yyyy HH:mm Z',
    'en_US',
  );
  static final DateFormat _ddMmmYyyyHmFormat = DateFormat(
    'dd MMM yyyy HH:mm',
    'en_US',
  );
  static final DateFormat _yyyyMmDdHmFormat = DateFormat(
    'yyyy-MM-dd HH:mm',
    'en_US',
  );

  Database? _db;
  bool _probingSubclassDatabase = false;

  Future<Database> get database async {
    if (runtimeType == DBHelper) {
      final shared = _sharedDb;
      if (shared != null && shared.isOpen) return shared;
      if (shared != null && !shared.isOpen) {
        _sharedDb = null;
        _sharedDbFuture = null;
      }
      _sharedDbFuture ??= initDb()
          .then((db) {
            _sharedDb = db;
            return db;
          })
          .catchError((Object error, StackTrace stackTrace) {
            _sharedDbFuture = null;
            Error.throwWithStackTrace(error, stackTrace);
          });
      return _sharedDbFuture!;
    }
    if (_probingSubclassDatabase) {
      throw UnsupportedError('DBHelper subclass does not override database');
    }
    if (_db != null && _db!.isOpen) return _db!;
    _db = await initDb();
    return _db!;
  }

  /// Returns a [Database] for SQL batch queries when this instance is either
  /// [DBHelper] itself or a subclass overriding [database]. Returns `null` for
  /// in-memory mock subclasses that only override individual query methods.
  Future<Database?> _databaseForBatch() async {
    if (runtimeType == DBHelper) return database;
    _probingSubclassDatabase = true;
    try {
      return await database;
    } on UnsupportedError {
      return null;
    } finally {
      _probingSubclassDatabase = false;
    }
  }

  Future<Database> initDb() async {
    final documentsDirectory = await getDatabasesPath();
    final path = join(documentsDirectory, "podcasts.db");
    final theDb = await openDatabase(
      path,
      version: 9,
      onConfigure: _onConfigure,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return theDb;
  }

  static Future<void> _onConfigure(Database db) async {
    const pragmas = [
      'PRAGMA journal_mode = WAL',
      'PRAGMA synchronous = NORMAL',
      'PRAGMA temp_store = MEMORY',
      'PRAGMA cache_size = -8000',
      'PRAGMA busy_timeout = 5000',
    ];
    for (final pragma in pragmas) {
      try {
        await db.rawQuery(pragma);
      } catch (_) {
        // Ignore platform-specific PRAGMA rejections (e.g. :memory: WAL).
      }
    }
  }

  @visibleForTesting
  static Future<void> configureDatabaseForTest(Database db) => _onConfigure(db);

  @visibleForTesting
  Future<void> onCreateForTest(Database db, int version) =>
      _onCreate(db, version);

  @visibleForTesting
  Future<void> onUpgradeForTest(Database db, int oldVersion, int newVersion) =>
      _onUpgrade(db, oldVersion, newVersion);

  Future<void> _onCreate(Database db, int version) async {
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
        chapter_link TEXT DEFAULT '', hosts TEXT DEFAULT '', episode_image TEXT DEFAULT '',
        guid TEXT DEFAULT '')""",
    );
    await db.execute(
      """CREATE TABLE PlayHistory(id INTEGER PRIMARY KEY, title TEXT, enclosure_url TEXT,
        seconds REAL, seek_value REAL, add_date INTEGER, listen_time INTEGER DEFAULT 0)""",
    );
    await db.execute(
      """CREATE TABLE SubscribeHistory(id TEXT PRIMARY KEY, title TEXT, rss_url TEXT UNIQUE,
        add_date INTEGER, remove_date INTEGER DEFAULT 0, status INTEGER DEFAULT 0)""",
    );
    await _createIndexes(db);
    await _ensureGuidIndex(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) await _v2Update(db);
    if (oldVersion < 3) await _v3Update(db);
    if (oldVersion < 4) await _v4Update(db);
    if (oldVersion < 5) await _v5Update(db);
    if (oldVersion < 6) await _v6Update(db);
    if (oldVersion < 7) await _v7Update(db);
    if (oldVersion < 8) await _v8Update(db);
    if (oldVersion < 9 && newVersion >= 9) await _v9Update(db);
  }

  Future<void> _v2Update(Database db) async {
    await db.execute(
      "ALTER TABLE PodcastLocal ADD skip_seconds INTEGER DEFAULT 0 ",
    );
  }

  Future<void> _v3Update(Database db) async {
    await db.execute(
      "ALTER TABLE PodcastLocal ADD auto_download INTEGER DEFAULT 0",
    );
  }

  Future<void> _v4Update(Database db) async {
    await db.execute(
      "ALTER TABLE PodcastLocal ADD skip_seconds_end INTEGER DEFAULT 0 ",
    );
    await db.execute(
      "ALTER TABLE PodcastLocal ADD never_update INTEGER DEFAULT 0 ",
    );
  }

  Future<void> _v5Update(Database db) async {
    await db.execute("ALTER TABLE PodcastLocal ADD funding TEXT DEFAULT '[]' ");
  }

  Future<void> _v6Update(Database db) async {
    await db.execute("ALTER TABLE Episodes ADD chapter_link TEXT DEFAULT '' ");
    await db.execute("ALTER TABLE Episodes ADD hosts TEXT DEFAULT '' ");
    await db.execute("ALTER TABLE Episodes ADD episode_image TEXT DEFAULT '' ");
    await db.execute(
      """CREATE INDEX IF NOT EXISTS podcast_search ON PodcastLocal (id, rssUrl)""",
    );
    await db.execute(
      """CREATE INDEX IF NOT EXISTS episode_search ON Episodes (enclosure_url, feed_id)""",
    );
  }

  Future<void> _v7Update(Database db) async {
    final cols = await db.rawQuery('PRAGMA table_info(PodcastLocal)');
    final hasHideNewMark = cols.any((c) => c['name'] == 'hide_new_mark');
    if (!hasHideNewMark) {
      await db.execute(
        "ALTER TABLE PodcastLocal ADD hide_new_mark INTEGER DEFAULT 0",
      );
    }
  }

  Future<void> _v8Update(Database db) async {
    // Repair any database upgraded from v1-v5 -> v7 by older builds that skipped _v7Update.
    await _v7Update(db);
    await _createIndexes(db);
  }

  Future<void> _v9Update(Database db) async {
    final cols = await db.rawQuery('PRAGMA table_info(Episodes)');
    final hasGuid = cols.any((c) => c['name'] == 'guid');
    if (!hasGuid) {
      await db.execute("ALTER TABLE Episodes ADD guid TEXT DEFAULT ''");
    }
    await _ensureGuidIndex(db);
  }

  Future<void> _ensureGuidIndex(Database db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_episodes_feed_guid ON Episodes (feed_id, guid)',
    );
  }

  Future<void> _createIndexes(Database db) async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS podcast_search ON PodcastLocal (id, rssUrl)',
      'CREATE INDEX IF NOT EXISTS episode_search ON Episodes (enclosure_url, feed_id)',
      'CREATE INDEX IF NOT EXISTS idx_podcast_add_date ON PodcastLocal (add_date DESC)',
      'CREATE INDEX IF NOT EXISTS idx_episodes_feed_ms ON Episodes (feed_id, milliseconds DESC)',
      'CREATE INDEX IF NOT EXISTS idx_episodes_ms ON Episodes (milliseconds DESC)',
      'CREATE INDEX IF NOT EXISTS idx_episodes_is_new_ms ON Episodes (is_new, milliseconds DESC) WHERE is_new = 1',
      'CREATE INDEX IF NOT EXISTS idx_episodes_feed_is_new ON Episodes (feed_id, is_new, milliseconds ASC) WHERE is_new = 1',
      'CREATE INDEX IF NOT EXISTS idx_episodes_liked_ms ON Episodes (liked, milliseconds DESC) WHERE liked = 1',
      'CREATE INDEX IF NOT EXISTS idx_episodes_liked_date ON Episodes (liked, liked_date DESC) WHERE liked = 1',
      'CREATE INDEX IF NOT EXISTS idx_episodes_media_id ON Episodes (media_id)',
      'CREATE INDEX IF NOT EXISTS idx_episodes_downloaded ON Episodes (download_date DESC, enclosure_url ASC) WHERE enclosure_url != media_id',
      'CREATE INDEX IF NOT EXISTS idx_play_history_url_listen ON PlayHistory (enclosure_url, listen_time)',
      'CREATE INDEX IF NOT EXISTS idx_play_history_url_date ON PlayHistory (enclosure_url, add_date DESC)',
      'CREATE INDEX IF NOT EXISTS idx_play_history_add_date ON PlayHistory (add_date DESC)',
      'CREATE INDEX IF NOT EXISTS idx_subscribe_history_add_date ON SubscribeHistory (add_date DESC)',
    ];
    for (final sql in statements) {
      await db.execute(sql);
    }
  }

  static String _placeholders(int count) => List.filled(count, '?').join(',');

  static Iterable<List<T>> _chunked<T>(List<T> items) sync* {
    for (var i = 0; i < items.length; i += _sqlChunkSize) {
      final end = (i + _sqlChunkSize < items.length)
          ? i + _sqlChunkSize
          : items.length;
      yield items.sublist(i, end);
    }
  }

  static List<String> _decodeFunding(Object? raw) {
    if (raw == null) return <String>[];
    final str = raw as String;
    if (str.isEmpty || str == '[]') return <String>[];
    return List<String>.from(jsonDecode(str));
  }

  static EpisodeBrief _episodeFromListRow(
    Map<dynamic, dynamic> row, {
    bool includeMediaId = false,
    bool includeDownloadDate = false,
  }) {
    return EpisodeBrief(
      row['title'] as String?,
      row['enclosure_url'] as String,
      row['enclosure_length'] as int?,
      row['milliseconds'] as int?,
      row['feed_title'] as String?,
      row['primaryColor'] as String?,
      row['duration'] as int?,
      row['explicit'] as int?,
      row['imagePath'] as String?,
      row['is_new'] as int?,
      mediaId: includeMediaId ? row['media_id'] as String? : null,
      downloadDate: includeDownloadDate
          ? (row['download_date'] as int? ?? 0)
          : 0,
    );
  }

  static EpisodeBrief _episodeFromDetailRow(
    Map<dynamic, dynamic> row, {
    bool includeDownloaded = true,
  }) {
    return EpisodeBrief(
      row['title'] as String?,
      row['enclosure_url'] as String,
      row['enclosure_length'] as int?,
      row['milliseconds'] as int?,
      row['feed_title'] as String?,
      row['primaryColor'] as String?,
      row['duration'] as int?,
      row['explicit'] as int?,
      row['imagePath'] as String?,
      row['is_new'] as int?,
      mediaId: row['media_id'] as String?,
      downloaded: includeDownloaded ? row['downloaded'] as String? : null,
      skipSecondsStart: row['skip_seconds'] as int?,
      skipSecondsEnd: row['skip_seconds_end'] as int?,
      episodeImage: row['episode_image'] as String?,
      chapterLink: row['chapter_link'] as String?,
    );
  }

  Future<List<PodcastLocal>> getPodcastLocal(
    List<String?> podcasts, {
    bool updateOnly = false,
  }) async {
    if (podcasts.isEmpty) return <PodcastLocal>[];
    final uniqueIds = <String>[];
    final seen = <String>{};
    for (final s in podcasts) {
      if (s != null && seen.add(s)) {
        uniqueIds.add(s);
      }
    }
    if (uniqueIds.isEmpty) return <PodcastLocal>[];

    final dbClient = await database;
    final byId = <String, PodcastLocal>{};
    final updateClause = updateOnly ? ' AND never_update = 0' : '';

    for (final chunk in _chunked(uniqueIds)) {
      final list = await dbClient.rawQuery(
        """SELECT id, title, imageUrl, rssUrl, primaryColor, author, imagePath, provider,
          link, update_count, episode_count, funding FROM PodcastLocal
          WHERE id IN (${_placeholders(chunk.length)})$updateClause""",
        chunk,
      );
      for (final row in list) {
        final id = row['id'] as String?;
        if (id == null) continue;
        byId[id] = PodcastLocal(
          row['title'] as String?,
          row['imageUrl'] as String?,
          row['rssUrl'] as String,
          row['primaryColor'] as String?,
          row['author'] as String?,
          id,
          row['imagePath'] as String?,
          row['provider'] as String?,
          row['link'] as String?,
          _decodeFunding(row['funding']),
          updateCount: row['update_count'] as int?,
          episodeCount: row['episode_count'] as int?,
        );
      }
    }

    final podcastLocal = <PodcastLocal>[];
    for (final s in podcasts) {
      if (s == null) continue;
      final item = byId[s];
      if (item != null) podcastLocal.add(item);
    }
    return podcastLocal;
  }

  Future<List<PodcastLocal>> getPodcastLocalAll({
    bool updateOnly = false,
  }) async {
    final dbClient = await database;

    final List<Map<String, Object?>> list;
    if (updateOnly) {
      list = await dbClient.rawQuery(
        """SELECT id, title, imageUrl, rssUrl, primaryColor, author, imagePath,
         provider, link, funding FROM PodcastLocal WHERE never_update = 0 AND id != ?
         ORDER BY add_date DESC""",
        [localFolderId],
      );
    } else {
      list = await dbClient.rawQuery(
        """SELECT id, title, imageUrl, rssUrl, primaryColor, author, imagePath,
         provider, link, funding FROM PodcastLocal WHERE id != ?
         ORDER BY add_date DESC""",
        [localFolderId],
      );
    }

    return [
      for (final i in list)
        PodcastLocal(
          i['title'] as String?,
          i['imageUrl'] as String?,
          i['rssUrl'] as String,
          i['primaryColor'] as String?,
          i['author'] as String?,
          i['id'] as String?,
          i['imagePath'] as String?,
          i['provider'] as String?,
          i['link'] as String?,
          _decodeFunding(i['funding']),
        ),
    ];
  }

  Future<PodcastLocal?> getPodcastWithUrl(String? url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT P.id, P.title, P.imageUrl, P.rssUrl, P.primaryColor, P.author, P.imagePath,
         P.provider, P.link, P.update_count, P.episode_count, P.funding FROM PodcastLocal P INNER JOIN
         Episodes E ON P.id = E.feed_id WHERE E.enclosure_url = ? LIMIT 1""",
      [url],
    );
    if (list.isNotEmpty) {
      final first = list.first;
      return PodcastLocal(
        first['title'] as String?,
        first['imageUrl'] as String?,
        first['rssUrl'] as String,
        first['primaryColor'] as String?,
        first['author'] as String?,
        first['id'] as String?,
        first['imagePath'] as String?,
        first['provider'] as String?,
        first['link'] as String?,
        _decodeFunding(first['funding']),
        updateCount: first['update_count'] as int?,
        episodeCount: first['episode_count'] as int?,
      );
    }
    return null;
  }

  Future<int?> getPodcastCounts(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT episode_count FROM PodcastLocal WHERE id = ?',
      [id],
    );
    if (list.isNotEmpty) return list.first['episode_count'] as int?;
    return 0;
  }

  Future<void> removePodcastNewMark(String? id) async {
    final dbClient = await database;
    await dbClient.rawUpdate(
      "UPDATE Episodes SET is_new = 0 WHERE feed_id = ? AND is_new = 1",
      [id],
    );
  }

  Future<bool> getNeverUpdate(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT never_update FROM PodcastLocal WHERE id = ?',
      [id],
    );
    if (list.isNotEmpty) return list.first['never_update'] == 1;
    return false;
  }

  Future<int> saveNeverUpdate(String? id, {required bool boo}) async {
    final dbClient = await database;
    return await dbClient.rawUpdate(
      "UPDATE PodcastLocal SET never_update = ? WHERE id = ?",
      [boo ? 1 : 0, id],
    );
  }

  Future<bool> getHideNewMark(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT hide_new_mark FROM PodcastLocal WHERE id = ?',
      [id],
    );
    if (list.isNotEmpty) return list.first['hide_new_mark'] == 1;
    return false;
  }

  Future<int> saveHideNewMark(String? id, {required bool boo}) async {
    final dbClient = await database;
    return await dbClient.rawUpdate(
      "UPDATE PodcastLocal SET hide_new_mark = ? WHERE id = ?",
      [boo ? 1 : 0, id],
    );
  }

  Future<int?> getPodcastUpdateCounts(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT count(*) as count FROM Episodes WHERE feed_id = ? AND is_new = 1',
      [id],
    );
    if (list.isNotEmpty) return list.first['count'] as int?;
    return 0;
  }

  /// Batch count of `is_new = 1` episodes per feed ID.
  Future<Map<String, int>> getPodcastUpdateCountsBatch(
    List<String> feedIds,
  ) async {
    if (feedIds.isEmpty) return <String, int>{};
    final uniqueIds = feedIds.toSet().toList(growable: false);
    final counts = <String, int>{for (final id in uniqueIds) id: 0};
    final dbClient = await database;
    for (final chunk in _chunked(uniqueIds)) {
      final rows = await dbClient.rawQuery(
        'SELECT feed_id, COUNT(*) AS count FROM Episodes '
        'WHERE feed_id IN (${_placeholders(chunk.length)}) AND is_new = 1 '
        'GROUP BY feed_id',
        chunk,
      );
      for (final row in rows) {
        final feedId = row['feed_id'] as String?;
        final count = row['count'];
        if (feedId != null && count is num) {
          counts[feedId] = count.toInt();
        }
      }
    }
    return counts;
  }

  Future<int?> getSkipSecondsStart(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT skip_seconds FROM PodcastLocal WHERE id = ?',
      [id],
    );
    if (list.isNotEmpty) return list.first['skip_seconds'] as int?;
    return 0;
  }

  Future<int> saveSkipSecondsStart(String? id, int? seconds) async {
    final dbClient = await database;
    return await dbClient.rawUpdate(
      "UPDATE PodcastLocal SET skip_seconds = ? WHERE id = ?",
      [seconds, id],
    );
  }

  Future<int?> getSkipSecondsEnd(String id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT skip_seconds_end FROM PodcastLocal WHERE id = ?',
      [id],
    );
    if (list.isNotEmpty) return list.first['skip_seconds_end'] as int?;
    return 0;
  }

  Future<int> saveSkipSecondsEnd(String? id, int seconds) async {
    final dbClient = await database;
    return await dbClient.rawUpdate(
      "UPDATE PodcastLocal SET skip_seconds_end = ? WHERE id = ?",
      [seconds, id],
    );
  }

  Future<bool> getAutoDownload(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT auto_download FROM PodcastLocal WHERE id = ?',
      [id],
    );
    if (list.isNotEmpty) return list.first['auto_download'] == 1;
    return false;
  }

  Future<int> saveAutoDownload(String? id, {required bool boo}) async {
    final dbClient = await database;
    return await dbClient.rawUpdate(
      "UPDATE PodcastLocal SET auto_download = ? WHERE id = ?",
      [boo ? 1 : 0, id],
    );
  }

  Future<String?> checkPodcast(String? url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT id FROM PodcastLocal WHERE rssUrl = ?',
      [url],
    );
    if (list.isEmpty) return '';
    return list.first['id'] as String?;
  }

  Future savePodcastLocal(PodcastLocal podcastLocal) async {
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    final dbClient = await database;
    final encodedFunding = podcastLocal.funding.isEmpty
        ? '[]'
        : jsonEncode(podcastLocal.funding);
    await dbClient.transaction((txn) async {
      await txn.rawInsert(
        """INSERT OR IGNORE INTO PodcastLocal (id, title, imageUrl, rssUrl,
          primaryColor, author, description, add_date, imagePath, provider, link, funding)
          VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
        [
          podcastLocal.id,
          podcastLocal.title,
          podcastLocal.imageUrl,
          podcastLocal.rssUrl,
          podcastLocal.primaryColor,
          podcastLocal.author,
          podcastLocal.description,
          milliseconds,
          podcastLocal.imagePath,
          podcastLocal.provider,
          podcastLocal.link,
          encodedFunding,
        ],
      );
      if (podcastLocal.id != localFolderId) {
        await txn.rawInsert(
          """REPLACE INTO SubscribeHistory(id, title, rss_url, add_date) VALUES (?, ?, ?, ?)""",
          [
            podcastLocal.id,
            podcastLocal.title,
            podcastLocal.rssUrl,
            milliseconds,
          ],
        );
      }
    });
    invalidateLocalFileExistsCache(podcastLocal.imagePath);
  }

  Future<int> updatePodcastImage({String? id, String? filePath}) async {
    final dbClient = await database;
    final updated = await dbClient.rawUpdate(
      "UPDATE PodcastLocal SET imagePath = ? WHERE id = ?",
      [filePath, id],
    );
    invalidateLocalFileExistsCache(filePath);
    return updated;
  }

  Future<int> saveFiresideData(List<String?> list) async {
    final dbClient = await database;
    return await dbClient.rawUpdate(
      'UPDATE PodcastLocal SET background_image = ? , hosts = ? WHERE id = ?',
      [list[1], list[2], list[0]],
    );
  }

  Future<List<String?>> getFiresideData(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT background_image, hosts FROM PodcastLocal WHERE id = ?',
      [id],
    );
    if (list.isNotEmpty) {
      return <String?>[
        list.first['background_image'] as String?,
        list.first['hosts'] as String?,
      ];
    }
    return ['', ''];
  }

  Future<void> delPodcastLocal(String? id) async {
    final dbClient = await database;
    final podcastRows = await dbClient.rawQuery(
      'SELECT imagePath FROM PodcastLocal WHERE id = ?',
      [id],
    );
    final downloadedRows = await dbClient.rawQuery(
      """SELECT downloaded FROM Episodes WHERE feed_id = ? AND downloaded != 'ND'""",
      [id],
    );
    for (final i in downloadedRows) {
      await FlutterDownloader.remove(
        taskId: i['downloaded'] as String,
        shouldDeleteContent: true,
      );
    }
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    await dbClient.transaction((txn) async {
      await txn.rawDelete('DELETE FROM PodcastLocal WHERE id = ?', [id]);
      await txn.rawDelete('DELETE FROM Episodes WHERE feed_id = ?', [id]);
      await txn.rawUpdate(
        """UPDATE SubscribeHistory SET remove_date = ?, status = ? WHERE id = ?""",
        [milliseconds, 1, id],
      );
    });
    if (podcastRows.isNotEmpty) {
      invalidateLocalFileExistsCache(podcastRows.first['imagePath'] as String?);
    }
  }

  Future<void> saveHistory(PlayHistory history) async {
    final url = history.url;
    if (url == null || url.startsWith('file://')) return;
    final dbClient = await database;
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    await dbClient.transaction((txn) async {
      final recent = await txn.rawQuery(
        'SELECT id, title FROM PlayHistory ORDER BY add_date DESC LIMIT 1',
      );
      if (recent.isNotEmpty && recent.first['title'] == history.title) {
        await txn.rawDelete(
          'DELETE FROM PlayHistory WHERE id = ?',
          [recent.first['id']],
        );
      }
      await txn.rawInsert(
        """INSERT INTO PlayHistory (title, enclosure_url, seconds, seek_value, add_date, listen_time)
       VALUES (?, ?, ?, ?, ?, ?)""",
        [
          history.title,
          url,
          history.seconds,
          history.seekValue,
          milliseconds,
          (history.seekValue ?? 0) > 0.95 ? 1 : 0,
        ],
      );
    });
  }

  /// Inserts multiple [PlayHistory] records in a single SQLite transaction.
  Future<void> saveHistoriesBatch(List<PlayHistory> histories) async {
    if (histories.isEmpty) return;
    final dbClient = await database;
    final baseMs = DateTime.now().millisecondsSinceEpoch;
    await dbClient.transaction((txn) async {
      final batch = txn.batch();
      var offset = 0;
      for (final history in histories) {
        final url = history.url;
        if (url == null || url.startsWith('file://')) continue;
        final ms = history.playdate?.millisecondsSinceEpoch ?? (baseMs + offset);
        offset++;
        batch.rawInsert(
          """INSERT INTO PlayHistory (title, enclosure_url, seconds, seek_value, add_date, listen_time)
         VALUES (?, ?, ?, ?, ?, ?)""",
          [
            history.title,
            url,
            history.seconds,
            history.seekValue,
            ms,
            (history.seekValue ?? 0) > 0.95 ? 1 : 0,
          ],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<PlayHistory>> getPlayHistory(int top) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT title, enclosure_url, seconds, seek_value, add_date FROM PlayHistory
         ORDER BY add_date DESC LIMIT ?""",
      [top],
    );
    return [
      for (final record in list)
        PlayHistory(
          record['title'] as String?,
          record['enclosure_url'] as String?,
          (record['seconds'] as num).toInt(),
          (record['seek_value'] as num).toDouble(),
          playdate: DateTime.fromMillisecondsSinceEpoch(
            record['add_date'] as int,
          ),
        ),
    ];
  }

  /// History list in playlist page, not include marked episdoes.
  Future<List<PlayHistory>> getPlayRecords(int? top) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT title, enclosure_url, seconds, seek_value, add_date FROM PlayHistory
        WHERE seconds != 0 ORDER BY add_date DESC LIMIT ?""",
      [top],
    );
    return [
      for (final record in list)
        PlayHistory(
          record['title'] as String?,
          record['enclosure_url'] as String?,
          (record['seconds'] as num).toInt(),
          (record['seek_value'] as num).toDouble(),
          playdate: DateTime.fromMillisecondsSinceEpoch(
            record['add_date'] as int,
          ),
        ),
    ];
  }

  Future<int> isListened(String url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      "SELECT SUM(listen_time) AS total FROM PlayHistory WHERE enclosure_url = ?",
      [url],
    );
    if (list.isNotEmpty) {
      final total = list.first['total'];
      if (total is num) return total.toInt();
    }
    return 0;
  }

  Future<int?> markNotListened(String url) async {
    final dbClient = await database;
    int? count;
    await dbClient.transaction((txn) async {
      count = await txn.rawUpdate(
        "UPDATE OR IGNORE PlayHistory SET listen_time = 0 WHERE enclosure_url = ? AND listen_time != 0",
        [url],
      );
      await txn.rawDelete(
        'DELETE FROM PlayHistory WHERE enclosure_url = ? '
        'AND listen_time = 0 AND seconds = 0',
        [url],
      );
    });
    return count;
  }

  /// Marks multiple episodes as not listened in a single transaction.
  Future<void> markNotListenedBatch(List<String> urls) async {
    if (urls.isEmpty) return;
    final uniqueUrls = urls.toSet().toList(growable: false);
    final dbClient = await database;
    await dbClient.transaction((txn) async {
      for (final chunk in _chunked(uniqueUrls)) {
        final placeholders = _placeholders(chunk.length);
        await txn.rawUpdate(
          'UPDATE OR IGNORE PlayHistory SET listen_time = 0 '
          'WHERE enclosure_url IN ($placeholders) AND listen_time != 0',
          chunk,
        );
        await txn.rawDelete(
          'DELETE FROM PlayHistory WHERE enclosure_url IN ($placeholders) '
          'AND listen_time = 0 AND seconds = 0',
          chunk,
        );
      }
    });
  }

  Future<List<SubHistory>> getSubHistory() async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT title, rss_url, add_date, remove_date, status FROM SubscribeHistory
      ORDER BY add_date DESC""",
    );
    return [
      for (final record in list)
        SubHistory(
          DateTime.fromMillisecondsSinceEpoch(record['remove_date'] as int),
          DateTime.fromMillisecondsSinceEpoch(record['add_date'] as int),
          record['rss_url'] as String?,
          record['title'] as String?,
          status: record['status'] == 0,
        ),
    ];
  }

  Future<void> clearPlayHistory() async {
    final dbClient = await database;
    await dbClient.rawDelete('DELETE FROM PlayHistory');
  }

  Future<void> clearSubHistory() async {
    final dbClient = await database;
    await dbClient.rawDelete('DELETE FROM SubscribeHistory');
  }

  Future<void> clearAllHistory() async {
    final dbClient = await database;
    await dbClient.transaction((txn) async {
      await txn.rawDelete('DELETE FROM PlayHistory');
      await txn.rawDelete('DELETE FROM SubscribeHistory');
    });
  }

  Future<double> listenMins(int day) async {
    final dbClient = await database;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(Duration(days: day)).millisecondsSinceEpoch;
    final end = today
        .subtract(Duration(days: day - 1))
        .millisecondsSinceEpoch;
    final list = await dbClient.rawQuery(
      "SELECT COALESCE(SUM(seconds), 0) AS total FROM PlayHistory "
      "WHERE add_date > ? AND add_date < ?",
      [start, end],
    );
    final sum = (list.first['total'] as num?)?.toDouble() ?? 0.0;
    return (sum ~/ 60).toDouble();
  }

  /// Fetches daily listening minutes for the last [days] days in a single indexed query.
  /// Index `i` matches `listenMins(days - i)` for `i = 0 .. days - 1`.
  Future<List<double>> getListenMinsByDays(int days) async {
    if (days <= 0) return <double>[];
    final dbClient = await database;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final starts = List<int>.generate(
      days,
      (i) => today.subtract(Duration(days: days - i)).millisecondsSinceEpoch,
      growable: false,
    );
    final ends = List<int>.generate(
      days,
      (i) =>
          today.subtract(Duration(days: days - i - 1)).millisecondsSinceEpoch,
      growable: false,
    );
    final rows = await dbClient.rawQuery(
      'SELECT add_date, seconds FROM PlayHistory '
      'WHERE add_date > ? AND add_date < ?',
      [starts.first, ends.last],
    );
    final sums = List<double>.filled(days, 0.0);
    for (final row in rows) {
      final addDate = row['add_date'] as int?;
      final seconds = row['seconds'] as num?;
      if (addDate == null || seconds == null) continue;
      for (var i = 0; i < days; i++) {
        if (addDate > starts[i] && addDate < ends[i]) {
          sums[i] += seconds.toDouble();
          break;
        }
      }
    }
    return [for (final s in sums) (s ~/ 60).toDouble()];
  }

  Future<PlayHistory> getPosition(EpisodeBrief episodeBrief) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT title, enclosure_url, seconds, seek_value, add_date FROM PlayHistory
        WHERE enclosure_url = ? ORDER BY add_date DESC LIMIT 1""",
      [episodeBrief.enclosureUrl],
    );
    return list.isNotEmpty
        ? PlayHistory(
            list.first['title'] as String?,
            list.first['enclosure_url'] as String?,
            (list.first['seconds'] as num).toInt(),
            (list.first['seek_value'] as num).toDouble(),
            playdate: DateTime.fromMillisecondsSinceEpoch(
              list.first['add_date'] as int,
            ),
          )
        : PlayHistory(episodeBrief.title, episodeBrief.enclosureUrl, 0, 0);
  }

  /// Check if episode was marked listend.
  Future<bool> checkMarked(EpisodeBrief episodeBrief) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT 1 FROM PlayHistory
        WHERE enclosure_url = ? AND seek_value = 1 ORDER BY add_date DESC LIMIT 1""",
      [episodeBrief.enclosureUrl],
    );
    return list.isNotEmpty;
  }

  DateTime _parsePubDate(String? pubDate) {
    if (pubDate == null || pubDate.isEmpty) return DateTime.now();
    try {
      return _rfc822WithDayFormat.parse(pubDate);
    } catch (_) {
      try {
        return _rfc822NoDayFormat.parse(pubDate);
      } catch (_) {
        try {
          return _rfc822NoSecFormat.parse(pubDate);
        } catch (_) {
          final year = _yyyyRegExp.stringMatch(pubDate);
          final time = _hhmmRegExp.stringMatch(pubDate);
          final month = _ddmmmRegExp.stringMatch(pubDate);
          if (year != null && time != null && month != null) {
            try {
              return _ddMmmYyyyHmFormat.parse('$month $year $time');
            } catch (_) {
              return DateTime.now();
            }
          } else if (year != null && time != null && month == null) {
            final isoMonth = _mmDdRegExp.stringMatch(pubDate);
            try {
              return _yyyyMmDdHmFormat.parse('$isoMonth $time');
            } catch (_) {
              return DateTime.now();
            }
          }
          return DateTime.now();
        }
      }
    }
  }

  int _getExplicit(bool? b) => b == true ? 1 : 0;

  bool _isXimalaya(String input) => input.contains('ximalaya.com');

  String _getDescription(String content, String description, String summary) {
    if (content.length >= description.length) {
      return content.length >= summary.length ? content : summary;
    }
    return description.length >= summary.length ? description : summary;
  }

  String? _extractEnclosureUrl(RssItem item) {
    final rawUrl = item.enclosure?.url;
    if (rawUrl == null) return null;
    return _isXimalaya(rawUrl) ? rawUrl.split('=').last : rawUrl;
  }

  static String _normalizeEpisodeText(String? value) => (value ?? '').trim();

  Future<bool> _episodesHasGuidColumn(DatabaseExecutor db) async {
    final cols = await db.rawQuery('PRAGMA table_info(Episodes)');
    return cols.any((c) => c['name'] == 'guid');
  }

  Future<int> savePodcastRss(RssFeed feed, String id) async {
    final items = feed.items ?? const <RssItem>[];
    final result = items.length;
    final dbClient = await database;
    await dbClient.transaction((txn) async {
      final hasGuid = await _episodesHasGuidColumn(txn);
      final seenUrls = <String>{};
      final seenGuids = <String>{};
      final seenTitlePubDate = <(String, String)>{};
      final seenTitleMs = <(String, int)>{};
      final rowsToInsert = <List<Object?>>[];

      for (final item in items) {
        final url = _extractEnclosureUrl(item);
        if (url == null || !seenUrls.add(url)) continue;
        final guid = _normalizeEpisodeText(item.guid);
        if (guid.isNotEmpty && !seenGuids.add(guid)) continue;
        final title = item.itunes?.title ?? item.title;
        final normalizedTitle = _normalizeEpisodeText(title);
        final pubDate = item.pubDate;
        final normalizedPubDate = _normalizeEpisodeText(pubDate);
        final milliseconds = _parsePubDate(pubDate).millisecondsSinceEpoch;
        if (normalizedTitle.isNotEmpty && normalizedPubDate.isNotEmpty) {
          if (seenTitlePubDate.contains((normalizedTitle, normalizedPubDate)) ||
              seenTitleMs.contains((normalizedTitle, milliseconds))) {
            continue;
          }
          seenTitlePubDate.add((normalizedTitle, normalizedPubDate));
          seenTitleMs.add((normalizedTitle, milliseconds));
        }

        final description = _getDescription(
          item.content?.value ?? '',
          item.description ?? '',
          item.itunes?.summary ?? '',
        );
        final length = item.enclosure?.length;
        final duration = item.itunes?.duration?.inSeconds ?? 0;
        final explicit = _getExplicit(item.itunes?.explicit);
        final chapter = item.podcastChapters?.url ?? '';
        final image = item.itunes?.image?.href ?? '';
        rowsToInsert.add([
          title,
          url,
          length,
          pubDate,
          description,
          id,
          milliseconds,
          duration,
          explicit,
          url,
          chapter,
          image,
          if (hasGuid) guid,
        ]);
      }

      if (rowsToInsert.isNotEmpty) {
        final batch = txn.batch();
        final sql = hasGuid
            ? """INSERT OR REPLACE INTO Episodes(title, enclosure_url, enclosure_length, pubDate,
                description, feed_id, milliseconds, duration, explicit, media_id, chapter_link,
                episode_image, guid) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"""
            : """INSERT OR REPLACE INTO Episodes(title, enclosure_url, enclosure_length, pubDate,
                description, feed_id, milliseconds, duration, explicit, media_id, chapter_link,
                episode_image) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""";
        for (final row in rowsToInsert) {
          batch.rawInsert(sql, row);
        }
        await batch.commit(noResult: true);
      }
      final countUpdate = Sqflite.firstIntValue(
        await txn.rawQuery(
          'SELECT COUNT(*) FROM Episodes WHERE feed_id = ?',
          [id],
        ),
      );
      await txn.rawUpdate(
        """UPDATE PodcastLocal SET episode_count = ? WHERE id = ?""",
        [countUpdate, id],
      );
    });
    return result;
  }

  /// Inserts new episodes from a pre-fetched/pre-parsed [RssFeed] in a single
  /// transaction and updates `PodcastLocal` episode/update counts.
  Future<int> updatePodcastRssFromFeed(
    PodcastLocal podcastLocal,
    RssFeed feed, {
    int removeMark = 0,
  }) async {
    final hideNewMark = await getHideNewMark(podcastLocal.id);
    final items = feed.items ?? const <RssItem>[];
    final dbClient = await database;
    final isNewValue = hideNewMark ? 0 : 1;

    return await dbClient.transaction((txn) async {
      if (removeMark == 0) {
        await txn.rawUpdate(
          "UPDATE Episodes SET is_new = 0 WHERE feed_id = ? AND is_new = 1",
          [podcastLocal.id],
        );
      }
      final hasGuid = await _episodesHasGuidColumn(txn);
      final existingRows = await txn.rawQuery(
        hasGuid
            ? 'SELECT id, enclosure_url, title, pubDate, milliseconds, guid '
                  'FROM Episodes WHERE feed_id = ?'
            : 'SELECT id, enclosure_url, title, pubDate, milliseconds '
                  'FROM Episodes WHERE feed_id = ?',
        [podcastLocal.id],
      );
      final existingUrls = <String>{};
      final existingGuids = <String>{};
      final existingByTitlePubDate =
          <(String, String), ({int? rowId, String guid})>{};
      final existingByTitleMs = <(String, int), ({int? rowId, String guid})>{};

      for (final row in existingRows) {
        final url = row['enclosure_url'] as String?;
        if (url != null) existingUrls.add(url);
        final rowId = row['id'] as int?;
        final guid = hasGuid
            ? _normalizeEpisodeText(row['guid'] as String?)
            : '';
        if (guid.isNotEmpty) existingGuids.add(guid);
        final normTitle = _normalizeEpisodeText(row['title'] as String?);
        final normPubDate = _normalizeEpisodeText(row['pubDate'] as String?);
        final ms = row['milliseconds'] as int?;
        if (normTitle.isNotEmpty && normPubDate.isNotEmpty) {
          existingByTitlePubDate.putIfAbsent(
            (normTitle, normPubDate),
            () => (rowId: rowId, guid: guid),
          );
          if (ms != null) {
            existingByTitleMs.putIfAbsent(
              (normTitle, ms),
              () => (rowId: rowId, guid: guid),
            );
          }
        }
      }
      final count = existingUrls.length;

      final batch = txn.batch();
      var pendingOps = 0;
      final insertSql = hasGuid
          ? """INSERT OR IGNORE INTO Episodes(title, enclosure_url, enclosure_length, pubDate,
                description, feed_id, milliseconds, duration, explicit, media_id, chapter_link,
                episode_image, is_new, guid) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"""
          : """INSERT OR IGNORE INTO Episodes(title, enclosure_url, enclosure_length, pubDate,
                description, feed_id, milliseconds, duration, explicit, media_id, chapter_link,
                episode_image, is_new) VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""";
      for (final item in items) {
        final url = _extractEnclosureUrl(item);
        if (url == null || existingUrls.contains(url)) continue;
        final guid = _normalizeEpisodeText(item.guid);
        if (guid.isNotEmpty && existingGuids.contains(guid)) continue;

        final title = item.itunes?.title ?? item.title;
        final normTitle = _normalizeEpisodeText(title);
        final pubDate = item.pubDate;
        final normPubDate = _normalizeEpisodeText(pubDate);
        final milliseconds = _parsePubDate(pubDate).millisecondsSinceEpoch;

        if (normTitle.isNotEmpty && normPubDate.isNotEmpty) {
          final match =
              existingByTitlePubDate[(normTitle, normPubDate)] ??
              existingByTitleMs[(normTitle, milliseconds)];
          if (match != null) {
            if (hasGuid &&
                guid.isNotEmpty &&
                match.guid.isEmpty &&
                match.rowId != null) {
              batch.rawUpdate(
                'UPDATE Episodes SET guid = ? WHERE id = ?',
                [guid, match.rowId],
              );
              existingGuids.add(guid);
              pendingOps++;
            }
            continue;
          }
        }

        existingUrls.add(url);
        if (guid.isNotEmpty) existingGuids.add(guid);
        if (normTitle.isNotEmpty && normPubDate.isNotEmpty) {
          existingByTitlePubDate[(normTitle, normPubDate)] = (
            rowId: null,
            guid: guid,
          );
          existingByTitleMs[(normTitle, milliseconds)] = (
            rowId: null,
            guid: guid,
          );
        }

        final description = _getDescription(
          item.content?.value ?? '',
          item.description ?? '',
          item.itunes?.summary ?? '',
        );
        final length = item.enclosure?.length ?? 0;
        final duration = item.itunes?.duration?.inSeconds ?? 0;
        final explicit = _getExplicit(item.itunes?.explicit);
        final chapter = item.podcastChapters?.url ?? '';
        final image = item.itunes?.image?.href ?? '';
        batch.rawInsert(insertSql, [
          title,
          url,
          length,
          pubDate,
          description,
          podcastLocal.id,
          milliseconds,
          duration,
          explicit,
          url,
          chapter,
          image,
          isNewValue,
          if (hasGuid) guid,
        ]);
        pendingOps++;
      }

      var countUpdate = count;
      if (pendingOps > 0) {
        await batch.commit(noResult: true);
        countUpdate =
            Sqflite.firstIntValue(
              await txn.rawQuery(
                'SELECT COUNT(*) FROM Episodes WHERE feed_id = ?',
                [podcastLocal.id],
              ),
            ) ??
            count;
      }

      final added = countUpdate - count;
      await txn.rawUpdate(
        """UPDATE PodcastLocal SET update_count = ?, episode_count = ? WHERE id = ?""",
        [added, countUpdate, podcastLocal.id],
      );
      return added;
    });
  }

  /// Resets `update_count` (and optionally `is_new` marks) for feeds skipped
  /// via HTTP 304 / unchanged-content cache in a single transaction.
  Future<void> clearPodcastUpdateCountsBatch(
    List<String> podcastIds, {
    int removeMark = 0,
  }) async {
    if (podcastIds.isEmpty) return;
    final uniqueIds = podcastIds.toSet().toList(growable: false);
    final dbClient = await database;
    await dbClient.transaction((txn) async {
      for (final chunk in _chunked(uniqueIds)) {
        final placeholders = _placeholders(chunk.length);
        await txn.rawUpdate(
          'UPDATE PodcastLocal SET update_count = 0 '
          'WHERE id IN ($placeholders) AND update_count != 0',
          chunk,
        );
        if (removeMark == 0) {
          await txn.rawUpdate(
            'UPDATE Episodes SET is_new = 0 '
            'WHERE feed_id IN ($placeholders) AND is_new = 1',
            chunk,
          );
        }
      }
    });
  }

  Future<int> updatePodcastRss(
    PodcastLocal podcastLocal, {
    int? removeMark = 0,
  }) async {
    try {
      final response = await _rssDio.get(podcastLocal.rssUrl);
      if (response.statusCode == 200) {
        final feed = RssFeed.parse(response.data);
        return await updatePodcastRssFromFeed(
          podcastLocal,
          feed,
          removeMark: removeMark ?? 0,
        );
      }
      return 0;
    } catch (e) {
      developer.log(e.toString(), name: 'Update podcast error');
      return -1;
    }
  }

  Future<void> saveLocalEpisode(EpisodeBrief episode) async {
    final dbClient = await database;
    await dbClient.rawInsert(
      """INSERT OR REPLACE INTO Episodes(title, enclosure_url, enclosure_length, pubDate,
                description, feed_id, milliseconds, duration, explicit, media_id, episode_image)
                VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
      [
        episode.title,
        episode.enclosureUrl,
        episode.enclosureLength,
        '',
        '',
        localFolderId,
        episode.pubDate,
        episode.duration,
        0,
        episode.enclosureUrl,
        episode.episodeImage,
      ],
    );
  }

  Future<void> deleteLocalEpisodes(List<String> files) async {
    if (files.isEmpty) return;
    final dbClient = await database;
    final uniqueFiles = files.toSet().toList(growable: false);
    await dbClient.transaction((txn) async {
      for (final chunk in _chunked(uniqueFiles)) {
        await txn.rawDelete(
          'DELETE FROM Episodes WHERE enclosure_url IN (${_placeholders(chunk.length)})',
          chunk,
        );
      }
    });
  }

  Future<List<EpisodeBrief>> getRssItem(
    String? id,
    int? count, {
    bool? reverse,
    Filter? filter = Filter.all,
    String? query = '',
    bool hideListened = false,
  }) async {
    final dbClient = await database;
    final isReverse = reverse ?? false;
    final conditions = <String>['E.feed_id = ?'];
    final args = <Object?>[id];

    switch (filter) {
      case Filter.all:
        break;
      case Filter.liked:
        conditions.add('E.liked = 1');
        break;
      case Filter.downloaded:
        conditions.add('E.enclosure_url != E.media_id');
        break;
      case Filter.search:
        conditions.add('E.title LIKE ?');
        args.add('%$query%');
        break;
      default:
        return <EpisodeBrief>[];
    }

    if (hideListened) {
      conditions.add(_notListenedPredicate);
    }

    final orderDir = isReverse ? 'ASC' : 'DESC';
    final limitClause = count == -1 ? '' : ' LIMIT ?';
    if (count != -1) {
      args.add(count);
    }

    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.imagePath, P.title as feed_title, E.duration, E.explicit,
        P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE ${conditions.join(' AND ')} ORDER BY E.milliseconds $orderDir$limitClause""",
      args,
    );

    return [for (final i in list) _episodeFromListRow(i)];
  }

  Future<List<EpisodeBrief>> getNewEpisodes(String? id) async {
    final dbClient = await database;
    final List<Map<String, Object?>> list;
    if (id == 'all') {
      list = await dbClient.rawQuery(
        """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.imagePath, P.title as feed_title, E.duration, E.explicit,
        P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.is_new = 1 AND E.downloaded = 'ND' AND P.auto_download = 1 ORDER BY E.milliseconds ASC""",
      );
    } else {
      list = await dbClient.rawQuery(
        """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.imagePath, P.title as feed_title, E.duration, E.explicit,
       P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.is_new = 1 AND E.downloaded = 'ND' AND E.feed_id = ? ORDER BY E.milliseconds ASC""",
        [id],
      );
    }
    return [for (final i in list) _episodeFromListRow(i)];
  }

  Future<List<EpisodeBrief>> getRssItemTop(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.imagePath, P.title as feed_title, E.duration, E.explicit,
        P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.feed_id = ? ORDER BY E.milliseconds DESC LIMIT 2""",
      [id],
    );
    return [for (final i in list) _episodeFromListRow(i)];
  }

  /// Batch top-N newest episodes per feed ID.
  Future<Map<String, List<EpisodeBrief>>> getRssItemsTopBatch(
    List<String> feedIds, {
    int limitPerFeed = 2,
  }) async {
    if (feedIds.isEmpty || limitPerFeed <= 0) {
      return <String, List<EpisodeBrief>>{};
    }
    final uniqueIds = feedIds.toSet().toList(growable: false);
    final result = <String, List<EpisodeBrief>>{
      for (final id in uniqueIds) id: <EpisodeBrief>[],
    };
    final dbClient = await database;

    for (final chunk in _chunked(uniqueIds)) {
      try {
        final rows = await dbClient.rawQuery(
          """SELECT title, enclosure_url, enclosure_length, is_new, milliseconds,
            imagePath, feed_title, duration, explicit, primaryColor, feed_id
            FROM (
              SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
                E.milliseconds, P.imagePath, P.title as feed_title, E.duration,
                E.explicit, P.primaryColor, E.feed_id,
                ROW_NUMBER() OVER (PARTITION BY E.feed_id ORDER BY E.milliseconds DESC) AS rn
              FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
              WHERE E.feed_id IN (${_placeholders(chunk.length)})
            )
            WHERE rn <= ?
            ORDER BY feed_id, milliseconds DESC""",
          [...chunk, limitPerFeed],
        );
        for (final row in rows) {
          final feedId = row['feed_id'] as String?;
          if (feedId != null) {
            result[feedId]?.add(_episodeFromListRow(row));
          }
        }
      } on DatabaseException {
        // Fallback for SQLite < 3.25 without window functions.
        for (final feedId in chunk) {
          final rows = await dbClient.rawQuery(
            """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
              E.milliseconds, P.imagePath, P.title as feed_title, E.duration, E.explicit,
              P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
              WHERE E.feed_id = ? ORDER BY E.milliseconds DESC LIMIT ?""",
            [feedId, limitPerFeed],
          );
          result[feedId] = [for (final row in rows) _episodeFromListRow(row)];
        }
      }
    }
    return result;
  }

  Future<List<EpisodeBrief>> getRecentRssItem(
    int top, {
    bool hideListened = false,
  }) async {
    final dbClient = await database;
    final listenedClause = hideListened ? ' AND $_notListenedPredicate' : '';
    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.title as feed_title, E.duration, E.explicit,
        P.imagePath, P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.feed_id != ?$listenedClause ORDER BY E.milliseconds DESC LIMIT ?""",
      [localFolderId, top],
    );
    return [for (final i in list) _episodeFromListRow(i)];
  }

  Future<List<EpisodeBrief>> getRandomRssItem(
    int random, {
    bool hideListened = false,
  }) async {
    final dbClient = await database;
    final listenedClause = hideListened ? ' AND $_notListenedPredicate' : '';
    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.title as feed_title, E.duration, E.explicit,
        P.imagePath, P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.feed_id != ?$listenedClause ORDER BY RANDOM() LIMIT ?""",
      [localFolderId, random],
    );
    return [for (final i in list) _episodeFromListRow(i)];
  }

  Future<List<EpisodeBrief>> getGroupRssItem(
    int top,
    List<String?> group, {
    bool? hideListened = false,
  }) async {
    final ids = group.whereType<String>().toSet().toList(growable: false);
    if (ids.isEmpty) return <EpisodeBrief>[];
    final dbClient = await database;
    final listenedClause = (hideListened ?? false)
        ? ' AND $_notListenedPredicate'
        : '';

    if (ids.length <= _sqlChunkSize) {
      final list = await dbClient.rawQuery(
        """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.title as feed_title, E.duration, E.explicit,
        P.imagePath, P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.feed_id IN (${_placeholders(ids.length)})$listenedClause
        ORDER BY E.milliseconds DESC LIMIT ?""",
        [...ids, top],
      );
      return [for (final i in list) _episodeFromListRow(i)];
    }

    final merged = <EpisodeBrief>[];
    for (final chunk in _chunked(ids)) {
      final list = await dbClient.rawQuery(
        """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.title as feed_title, E.duration, E.explicit,
        P.imagePath, P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.feed_id IN (${_placeholders(chunk.length)})$listenedClause
        ORDER BY E.milliseconds DESC LIMIT ?""",
        [...chunk, top],
      );
      for (final i in list) {
        merged.add(_episodeFromListRow(i));
      }
    }
    merged.sort((a, b) => (b.pubDate ?? 0).compareTo(a.pubDate ?? 0));
    return merged.length > top ? merged.sublist(0, top) : merged;
  }

  Future<List<EpisodeBrief>> getRecentNewRssItem() async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new, E.media_id,
        E.milliseconds, P.title as feed_title, E.duration, E.explicit,
        P.imagePath, P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.is_new = 1 ORDER BY E.milliseconds DESC""",
    );
    return [
      for (final i in list) _episodeFromListRow(i, includeMediaId: true),
    ];
  }

  Future<List<EpisodeBrief>> getOutdatedEpisode(
    int deadline, {
    required bool deletePlayed,
  }) async {
    final dbClient = await database;
    final whereClause = deletePlayed
        ? 'WHERE E.enclosure_url != E.media_id AND (E.download_date < ? OR $_listenedPredicate)'
        : 'WHERE E.enclosure_url != E.media_id AND E.download_date < ?';
    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new,
        E.milliseconds, P.title as feed_title, E.duration, E.explicit,
        P.imagePath, P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        $whereClause
        ORDER BY E.milliseconds DESC""",
      [deadline],
    );
    return [for (final i in list) _episodeFromListRow(i)];
  }

  Future<List<EpisodeBrief>> getDownloadedEpisode(
    int? mode, {
    bool hideListened = false,
  }) async {
    final dbClient = await database;
    final orderBy = switch (DownloadSort.fromIndex(mode)) {
      DownloadSort.newest => 'E.download_date DESC, E.enclosure_url ASC',
      DownloadSort.oldest => 'E.download_date ASC, E.enclosure_url ASC',
      DownloadSort.size => 'E.enclosure_length DESC, E.enclosure_url ASC',
      DownloadSort.title => 'E.title COLLATE NOCASE ASC, E.enclosure_url ASC',
      DownloadSort.podcast =>
        'P.title COLLATE NOCASE ASC, E.download_date DESC, E.enclosure_url ASC',
    };
    final listenedFilter = hideListened ? ' AND $_notListenedPredicate' : '';
    final list = await dbClient.rawQuery("""SELECT E.title, E.enclosure_url,
      E.enclosure_length, E.download_date, E.is_new, E.milliseconds,
      P.title as feed_title, E.duration, E.explicit, P.imagePath, P.primaryColor
      FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
      WHERE E.enclosure_url != E.media_id$listenedFilter
      ORDER BY $orderBy""");
    return [
      for (final i in list) _episodeFromListRow(i, includeDownloadDate: true),
    ];
  }

  Future<void> removeAllNewMark() async {
    final dbClient = await database;
    await dbClient.rawUpdate(
      "UPDATE Episodes SET is_new = 0 WHERE is_new = 1",
    );
  }

  Future<List<EpisodeBrief>> getGroupNewRssItem(List<String?> group) async {
    final ids = group.whereType<String>().toSet().toList(growable: false);
    if (ids.isEmpty) return <EpisodeBrief>[];
    final dbClient = await database;
    if (ids.length <= _sqlChunkSize) {
      final list = await dbClient.rawQuery(
        """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new, E.media_id,
        E.milliseconds, P.title as feed_title, E.duration, E.explicit,
        P.imagePath, P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.feed_id IN (${_placeholders(ids.length)}) AND E.is_new = 1
        ORDER BY E.milliseconds DESC""",
        ids,
      );
      return [
        for (final i in list) _episodeFromListRow(i, includeMediaId: true),
      ];
    }

    final episodes = <EpisodeBrief>[];
    for (final chunk in _chunked(ids)) {
      final list = await dbClient.rawQuery(
        """SELECT E.title, E.enclosure_url, E.enclosure_length, E.is_new, E.media_id,
        E.milliseconds, P.title as feed_title, E.duration, E.explicit,
        P.imagePath, P.primaryColor FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.feed_id IN (${_placeholders(chunk.length)}) AND E.is_new = 1
        ORDER BY E.milliseconds DESC""",
        chunk,
      );
      for (final i in list) {
        episodes.add(_episodeFromListRow(i, includeMediaId: true));
      }
    }
    episodes.sort((a, b) => (b.pubDate ?? 0).compareTo(a.pubDate ?? 0));
    return episodes;
  }

  Future<void> removeGroupNewMark(List<String?> group) async {
    final ids = group.whereType<String>().toSet().toList(growable: false);
    if (ids.isEmpty) return;
    final dbClient = await database;
    await dbClient.transaction((txn) async {
      for (final chunk in _chunked(ids)) {
        await txn.rawUpdate(
          "UPDATE Episodes SET is_new = 0 WHERE feed_id IN (${_placeholders(chunk.length)}) AND is_new = 1",
          chunk,
        );
      }
    });
  }

  Future<void> removeEpisodeNewMark(String? url) async {
    final dbClient = await database;
    await dbClient.rawUpdate(
      "UPDATE Episodes SET is_new = 0 WHERE enclosure_url = ? AND is_new = 1",
      [url],
    );
  }

  Future<List<EpisodeBrief>> getLikedRssItem(
    int i,
    int? sortBy, {
    bool hideListened = false,
  }) async {
    final dbClient = await database;
    final orderCol = sortBy == 0 ? 'E.milliseconds' : 'E.liked_date';
    final listenedFilter = hideListened ? ' AND $_notListenedPredicate' : '';
    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.milliseconds, P.imagePath,
        P.title as feed_title, E.duration, E.explicit, P.primaryColor, E.is_new
        FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.liked = 1$listenedFilter ORDER BY $orderCol DESC LIMIT ?""",
      [i],
    );
    return [for (final row in list) _episodeFromListRow(row)];
  }

  Future setLiked(String url) async {
    final dbClient = await database;
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    await dbClient.rawUpdate(
      "UPDATE Episodes SET liked = 1, liked_date = ? WHERE enclosure_url = ?",
      [milliseconds, url],
    );
  }

  Future setUniked(String url) async {
    final dbClient = await database;
    await dbClient.rawUpdate(
      "UPDATE Episodes SET liked = 0 WHERE enclosure_url = ?",
      [url],
    );
  }

  /// Sets liked/unliked state for multiple episodes in a single transaction.
  Future<void> setLikedBatch(List<String> urls, bool liked) async {
    if (urls.isEmpty) return;
    final uniqueUrls = urls.toSet().toList(growable: false);
    final dbClient = await database;
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    await dbClient.transaction((txn) async {
      for (final chunk in _chunked(uniqueUrls)) {
        final placeholders = _placeholders(chunk.length);
        if (liked) {
          await txn.rawUpdate(
            'UPDATE Episodes SET liked = 1, liked_date = ? '
            'WHERE enclosure_url IN ($placeholders)',
            [milliseconds, ...chunk],
          );
        } else {
          await txn.rawUpdate(
            'UPDATE Episodes SET liked = 0 '
            'WHERE enclosure_url IN ($placeholders)',
            chunk,
          );
        }
      }
    });
  }

  Future<bool> isLiked(String url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      "SELECT liked FROM Episodes WHERE enclosure_url = ?",
      [url],
    );
    if (list.isNotEmpty) {
      return list.first['liked'] != 0;
    }
    return false;
  }

  Future<bool> isDownloaded(String url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      "SELECT 1 FROM Episodes WHERE enclosure_url = ? AND enclosure_url != media_id LIMIT 1",
      [url],
    );
    return list.isNotEmpty;
  }

  /// Batch check returning the subset of [urls] that are currently downloaded.
  Future<Set<String>> getDownloadedUrls(List<String> urls) async {
    if (urls.isEmpty) return <String>{};
    final uniqueUrls = urls.toSet().toList(growable: false);
    final dbClient = await _databaseForBatch();
    if (dbClient == null) {
      final downloaded = <String>{};
      for (final url in uniqueUrls) {
        if (await isDownloaded(url)) downloaded.add(url);
      }
      return downloaded;
    }
    final downloaded = <String>{};
    for (final chunk in _chunked(uniqueUrls)) {
      final rows = await dbClient.rawQuery(
        'SELECT enclosure_url FROM Episodes '
        'WHERE enclosure_url IN (${_placeholders(chunk.length)}) '
        'AND enclosure_url != media_id',
        chunk,
      );
      for (final row in rows) {
        final url = row['enclosure_url'] as String?;
        if (url != null) downloaded.add(url);
      }
    }
    return downloaded;
  }

  /// Batch fetch of `(listened, liked, downloaded)` flags for a list of episode URLs.
  Future<Map<String, ({int listened, bool liked, bool downloaded})>>
  getEpisodeStates(List<String> urls) async {
    if (urls.isEmpty) {
      return <String, ({int listened, bool liked, bool downloaded})>{};
    }
    final uniqueUrls = urls.toSet().toList(growable: false);
    final dbClient = await _databaseForBatch();
    if (dbClient == null) {
      final states = <String, ({int listened, bool liked, bool downloaded})>{};
      for (final url in uniqueUrls) {
        states[url] = (
          listened: await isListened(url),
          liked: await isLiked(url),
          downloaded: await isDownloaded(url),
        );
      }
      return states;
    }
    final likedMap = <String, bool>{};
    final downloadedMap = <String, bool>{};
    final listenedMap = <String, int>{};

    for (final chunk in _chunked(uniqueUrls)) {
      final placeholders = _placeholders(chunk.length);
      final epRows = await dbClient.rawQuery(
        'SELECT enclosure_url, liked, (enclosure_url != media_id) AS is_downloaded '
        'FROM Episodes WHERE enclosure_url IN ($placeholders)',
        chunk,
      );
      for (final row in epRows) {
        final url = row['enclosure_url'] as String?;
        if (url == null) continue;
        likedMap[url] = row['liked'] != 0;
        downloadedMap[url] = row['is_downloaded'] == 1;
      }

      final histRows = await dbClient.rawQuery(
        'SELECT enclosure_url, COALESCE(SUM(listen_time), 0) AS listened '
        'FROM PlayHistory WHERE enclosure_url IN ($placeholders) '
        'GROUP BY enclosure_url',
        chunk,
      );
      for (final row in histRows) {
        final url = row['enclosure_url'] as String?;
        final listened = row['listened'];
        if (url != null && listened is num) {
          listenedMap[url] = listened.toInt();
        }
      }
    }

    return {
      for (final url in uniqueUrls)
        url: (
          listened: listenedMap[url] ?? 0,
          liked: likedMap[url] ?? false,
          downloaded: downloadedMap[url] ?? false,
        ),
    };
  }

  Future<int?> saveDownloaded(String url, String? id) async {
    final dbClient = await database;
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    return await dbClient.rawUpdate(
      "UPDATE Episodes SET downloaded = ?, download_date = ? WHERE enclosure_url = ?",
      [id, milliseconds, url],
    );
  }

  /// Batch update of download task IDs in a single transaction.
  Future<void> saveDownloadedBatch(Map<String, String> urlToTaskId) async {
    if (urlToTaskId.isEmpty) return;
    final dbClient = await _databaseForBatch();
    if (dbClient == null) {
      for (final entry in urlToTaskId.entries) {
        await saveDownloaded(entry.key, entry.value);
      }
      return;
    }
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    await dbClient.transaction((txn) async {
      final batch = txn.batch();
      const sql =
          'UPDATE Episodes SET downloaded = ?, download_date = ? WHERE enclosure_url = ?';
      urlToTaskId.forEach((url, taskId) {
        batch.rawUpdate(sql, [taskId, milliseconds, url]);
      });
      await batch.commit(noResult: true);
    });
  }

  Future<int?> saveMediaId(
    String url,
    String path,
    String? id,
    int size,
  ) async {
    final dbClient = await database;
    final milliseconds = DateTime.now().millisecondsSinceEpoch;
    return await dbClient.rawUpdate(
      "UPDATE Episodes SET enclosure_length = ?, media_id = ?, download_date = ?, downloaded = ? WHERE enclosure_url = ? AND downloaded = ?",
      [size, path, milliseconds, id, url, id],
    );
  }

  Future<int?> delDownloaded(String url) async {
    final dbClient = await database;
    return await dbClient.rawUpdate(
      "UPDATE Episodes SET downloaded = 'ND', download_date = 0, media_id = ? WHERE enclosure_url = ?",
      [url, url],
    );
  }

  Future<String?> getDescription(String url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT description FROM Episodes WHERE enclosure_url = ?',
      [url],
    );
    return list[0]['description'] as String?;
  }

  Future saveEpisodeDes(String url, {String? description}) async {
    final dbClient = await database;
    await dbClient.rawUpdate(
      "UPDATE Episodes SET description = ? WHERE enclosure_url = ?",
      [description, url],
    );
  }

  Future<String?> getFeedDescription(String? id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT description FROM PodcastLocal WHERE id = ?',
      [id],
    );
    return list[0]['description'] as String?;
  }

  Future<String?> getChapter(String url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT chapter_link FROM Episodes WHERE enclosure_url = ?',
      [url],
    );
    return list[0]['chapter_link'] as String?;
  }

  Future<String?> getEpisodeImage(String url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      'SELECT episode_image FROM Episodes WHERE enclosure_url = ?',
      [url],
    );
    return list[0]['episode_image'] as String?;
  }

  Future<EpisodeBrief?> getRssItemWithUrl(String? url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.milliseconds, P.imagePath,
        P.title as feed_title, E.duration, E.explicit, P.skip_seconds, P.skip_seconds_end,
        E.is_new, P.primaryColor, E.media_id, E.downloaded, E.episode_image, E.chapter_link
        FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.enclosure_url = ? LIMIT 1""",
      [url],
    );
    if (list.isEmpty) return null;
    return _episodeFromDetailRow(list.first);
  }

  /// Batch fetch of [EpisodeBrief] records keyed by `enclosure_url`.
  Future<Map<String, EpisodeBrief>> getRssItemsWithUrls(
    List<String> urls,
  ) async {
    if (urls.isEmpty) return <String, EpisodeBrief>{};
    final uniqueUrls = urls.toSet().toList(growable: false);
    final dbClient = await _databaseForBatch();
    if (dbClient == null) {
      final result = <String, EpisodeBrief>{};
      for (final url in uniqueUrls) {
        final episode = await getRssItemWithUrl(url);
        if (episode != null) result[url] = episode;
      }
      return result;
    }
    final result = <String, EpisodeBrief>{};
    for (final chunk in _chunked(uniqueUrls)) {
      final list = await dbClient.rawQuery(
        """SELECT E.title, E.enclosure_url, E.enclosure_length, E.milliseconds, P.imagePath,
          P.title as feed_title, E.duration, E.explicit, P.skip_seconds, P.skip_seconds_end,
          E.is_new, P.primaryColor, E.media_id, E.downloaded, E.episode_image, E.chapter_link
          FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
          WHERE E.enclosure_url IN (${_placeholders(chunk.length)})""",
        chunk,
      );
      for (final row in list) {
        final episode = _episodeFromDetailRow(row);
        result[episode.enclosureUrl] = episode;
      }
    }
    return result;
  }

  Future<EpisodeBrief?> getRssItemWithMediaId(String id) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT E.title, E.enclosure_url, E.enclosure_length, E.milliseconds, P.imagePath,
        P.title as feed_title, E.duration, E.explicit, P.skip_seconds, P.skip_seconds_end,
        E.is_new, P.primaryColor, E.media_id, E.episode_image, E.chapter_link
        FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.media_id = ? LIMIT 1""",
      [id],
    );
    if (list.isEmpty) return null;
    return _episodeFromDetailRow(list.first, includeDownloaded: false);
  }

  Future<String?> getImageUrl(String url) async {
    final dbClient = await database;
    final list = await dbClient.rawQuery(
      """SELECT P.imageUrl FROM Episodes E INNER JOIN PodcastLocal P ON E.feed_id = P.id
        WHERE E.enclosure_url = ? LIMIT 1""",
      [url],
    );
    if (list.isEmpty) return null;
    return list.first["imageUrl"] as String?;
  }
}
