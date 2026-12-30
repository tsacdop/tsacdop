import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../state/podcast_group.dart';
import '../type/playlist.dart';

const String groupsKey = 'groups';
const String playlistKey = 'playlist';
const String autoPlayKey = 'autoPlay';
const String audioPositionKey = 'audioposition';
const String lastWorkKey = 'lastWork';
const String refreshdateKey = 'refreshdate';
const String themesKey = 'themes';
const String accentsKey = 'accents';
const String autoUpdateKey = 'autoAdd';
const String updateIntervalKey = 'updateInterval';
const String downloadUsingDataKey = 'downloadUsingData';
const String introKey = 'intro';
const String realDarkKey = 'realDark';
const String cacheMaxKey = 'cacheMax';
const String podcastLayoutKey = 'podcastLayoutKey';
const String recentLayoutKey = 'recentLayoutKey';
const String favLayoutKey = 'favLayoutKey';
const String downloadLayoutKey = 'downloadLayoutKey';
const String downloadSortKey = 'downloadSortKey';
const String autoDownloadNetworkKey = 'autoDownloadNetwork';
const String episodePopupMenuKey = 'episodePopupMenuKey';
const String autoDeleteKey = 'autoDeleteKey';
const String autoSleepTimerKey = 'autoSleepTimerKey';
const String autoSleepTimerStartKey = 'autoSleepTimerStartKey';
const String autoSleepTimerEndKey = 'autoSleepTimerEndKey';
const String defaultSleepTimerKey = 'defaultSleepTimerKey';
const String autoSleepTimerModeKey = 'autoSleepTimerModeKey';
const String tapToOpenPopupMenuKey = 'tapToOpenPopupMenuKey';
const String fastForwardSecondsKey = 'fastForwardSecondsKey';
const String rewindSecondsKey = 'rewindSecondsKey';
const String playerHeightKey = 'playerHeightKey';
const String speedKey = 'speedKey';
const String skipSilenceKey = 'skipSilenceKey';
const String localeKey = 'localeKey';
const String boostVolumeKey = 'boostVolumeKey';
const String volumeGainKey = 'volumeGainKey';
const String hideListenedKey = 'hideListenedKey';
const String notificationLayoutKey = 'notificationLayoutKey';
const String showNotesFontKey = 'showNotesFontKey';
const String speedListKey = 'speedListKey';
const String searchHistoryKey = 'searchHistoryKey';
const String hidePodcastDiscoveryKey = 'hidePodcastDiscoveryKey';
const String searchEngineKey = 'searchEngineKey';
const String markListenedAfterSkipKey = 'markListenedAfterSkipKey';
const String downloadPositionKey = 'downloadPositionKey';
const String deleteAfterPlayedKey = 'removeAfterPlayedKey';
const String playlistsAllKey = 'playlistsAllKey';
const String playerStateKey = 'playerStateKey';
const String openPlaylistDefaultKey = 'openPlaylistDefaultKey';
const String openAllPodcastDefaultKey = 'openAllPodcastDefaultKey';
const String useWallpapterThemeKey = 'useWallpaperThemeKet';
const String pauseHistoryKey = 'pauseHistoryKey';
const String fontScaleKey = 'fontScaleKey';
const String iconScaleKey = 'iconScaleKey';
const String resumeOnHeadphoneKey = 'resumeOnHeadphoneKey';

class _StringCacheEntry<T> {
  final SharedPreferences prefs;
  final String raw;
  final T parsed;
  const _StringCacheEntry(this.prefs, this.raw, this.parsed);
}

class _ListCacheEntry<T> {
  final SharedPreferences prefs;
  final List<String> raw;
  final T parsed;
  const _ListCacheEntry(this.prefs, this.raw, this.parsed);
}

bool _stringListsEqual(List<String>? a, List<String> b) {
  if (a == null || a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class KeyValueStorage {
  final String key;
  KeyValueStorage(this.key);

  static final Map<String, _StringCacheEntry<List<GroupEntity>>> _groupsCache =
      {};
  static final Map<String, _StringCacheEntry<List<PlaylistEntity>>>
      _playlistsCache = {};
  static final Map<String, _ListCacheEntry<List<int>>> _menuCache = {};
  static final Map<String, _ListCacheEntry<List<double>>> _speedListCache = {};

  /// Pre-warms the underlying [SharedPreferences] singleton.
  static Future<SharedPreferences> warmUp() => SharedPreferences.getInstance();

  static List<GroupEntity> _cloneGroups(List<GroupEntity> source) => [
    for (final g in source)
      GroupEntity(g.name, g.id, g.color, List<String?>.of(g.podcastList)),
  ];

  static List<PlaylistEntity> _clonePlaylists(List<PlaylistEntity> source) => [
    for (final p in source)
      PlaylistEntity(p.name, p.id, p.isLocal, List<String>.of(p.episodeList)),
  ];

  Future<List<GroupEntity>?> getGroups() async {
    final prefs = await SharedPreferences.getInstance();
    var raw = prefs.getString(key);
    if (raw == null) {
      final home = PodcastGroup('Home');
      final entity = home.toEntity();
      raw = json.encode({
        'groups': [entity.toJson()],
      });
      await prefs.setString(key, raw);
      final parsed = [entity];
      _groupsCache[key] = _StringCacheEntry(prefs, raw, parsed);
      return _cloneGroups(parsed);
    }
    final cached = _groupsCache[key];
    if (cached != null && identical(cached.prefs, prefs) && cached.raw == raw) {
      return _cloneGroups(cached.parsed);
    }
    final groups = json.decode(raw)['groups'];
    final parsed = [for (final g in groups) GroupEntity.fromJson(g)];
    _groupsCache[key] = _StringCacheEntry(prefs, raw, parsed);
    return _cloneGroups(parsed);
  }

  Future<bool> saveGroup(List<GroupEntity> groupList) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = json.encode({
      'groups': [for (var g in groupList) g.toJson()],
    });
    if (prefs.getString(key) == encoded) {
      _groupsCache[key] = _StringCacheEntry(
        prefs,
        encoded,
        _cloneGroups(groupList),
      );
      return true;
    }
    final saved = await prefs.setString(key, encoded);
    if (saved) {
      _groupsCache[key] = _StringCacheEntry(
        prefs,
        encoded,
        _cloneGroups(groupList),
      );
    }
    return saved;
  }

  Future<List<PlaylistEntity>?> getPlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    var raw = prefs.getString(key);
    if (raw == null) {
      final episodeList = prefs.getStringList(playlistKey);
      final playlist = Playlist('Queue', episodeList: episodeList);
      final entity = playlist.toEntity();
      raw = json.encode({
        'playlists': [entity.toJson()],
      });
      await prefs.setString(key, raw);
      final parsed = [entity];
      _playlistsCache[key] = _StringCacheEntry(prefs, raw, parsed);
      return _clonePlaylists(parsed);
    }
    final cached = _playlistsCache[key];
    if (cached != null && identical(cached.prefs, prefs) && cached.raw == raw) {
      return _clonePlaylists(cached.parsed);
    }
    final playlist = json.decode(raw)['playlists'];
    final parsed = [for (final p in playlist) PlaylistEntity.fromJson(p)];
    _playlistsCache[key] = _StringCacheEntry(prefs, raw, parsed);
    return _clonePlaylists(parsed);
  }

  Future<bool> savePlaylists(List<PlaylistEntity> playlists) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = json.encode({
      'playlists': [for (var p in playlists) p.toJson()],
    });
    if (prefs.getString(key) == encoded) {
      _playlistsCache[key] = _StringCacheEntry(
        prefs,
        encoded,
        _clonePlaylists(playlists),
      );
      return true;
    }
    final saved = await prefs.setString(key, encoded);
    if (saved) {
      _playlistsCache[key] = _StringCacheEntry(
        prefs,
        encoded,
        _clonePlaylists(playlists),
      );
    }
    return saved;
  }

  Future<bool> savePlayerState(
    String playlist,
    String episode,
    int position,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final next = [playlist, episode, position.toString()];
    if (_stringListsEqual(prefs.getStringList(key), next)) return true;
    return prefs.setStringList(key, next);
  }

  Future<List<String>> getPlayerState() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getStringList(key);
    if (existing == null) {
      final position = prefs.getInt(audioPositionKey) ?? 0;
      await savePlayerState('', '', position);
      return prefs.getStringList(key)!;
    }
    return existing;
  }

  Future<bool> saveInt(int setting) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getInt(key) == setting) return true;
    return prefs.setInt(key, setting);
  }

  Future<int> getInt({int defaultValue = 0}) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getInt(key);
    if (existing == null) {
      await prefs.setInt(key, defaultValue);
      return defaultValue;
    }
    return existing;
  }

  Future<bool> saveStringList(List<String?> playList) async {
    final prefs = await SharedPreferences.getInstance();
    final list = playList.whereType<String>().toList(growable: false);
    if (_stringListsEqual(prefs.getStringList(key), list)) return true;
    return prefs.setStringList(key, list);
  }

  Future<List<String>> getStringList() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getStringList(key);
    if (existing == null) {
      await prefs.setStringList(key, const []);
      return [];
    }
    return existing;
  }

  Future<bool> saveString(String string) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(key) == string) return true;
    return prefs.setString(key, string);
  }

  Future<String> getString() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(key);
    if (existing == null) {
      await prefs.setString(key, '');
      return '';
    }
    return existing;
  }

  Future<bool> saveMenu(List<int> list) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = [for (final e in list) e.toString()];
    if (_stringListsEqual(prefs.getStringList(key), raw)) {
      _menuCache[key] = _ListCacheEntry(prefs, raw, List<int>.of(list));
      return true;
    }
    final saved = await prefs.setStringList(key, raw);
    if (saved) {
      _menuCache[key] = _ListCacheEntry(prefs, raw, List<int>.of(list));
    }
    return saved;
  }

  Future<List<int>> getMenu() async {
    final prefs = await SharedPreferences.getInstance();
    var list = prefs.getStringList(key);
    if (list == null || list.isEmpty) {
      list = const ['0', '1', '2', '13', '14', '15'];
      await prefs.setStringList(key, list);
    }
    final cached = _menuCache[key];
    if (cached != null &&
        identical(cached.prefs, prefs) &&
        _stringListsEqual(cached.raw, list)) {
      return List<int>.of(cached.parsed);
    }
    final effective = list.length == 5 ? [...list, '15'] : list;
    final parsed = [for (final s in effective) int.parse(s)];
    _menuCache[key] = _ListCacheEntry(prefs, List<String>.of(list), parsed);
    return List<int>.of(parsed);
  }

  /// For player speed settings.
  Future<bool> saveSpeedList(List<double> list) async {
    final prefs = await SharedPreferences.getInstance();
    list.sort();
    final raw = [for (final e in list) e.toStringAsFixed(1)];
    if (_stringListsEqual(prefs.getStringList(key), raw)) {
      _speedListCache[key] = _ListCacheEntry(
        prefs,
        raw,
        [for (final s in raw) double.parse(s)],
      );
      return true;
    }
    final saved = await prefs.setStringList(key, raw);
    if (saved) {
      _speedListCache[key] = _ListCacheEntry(
        prefs,
        raw,
        [for (final s in raw) double.parse(s)],
      );
    }
    return saved;
  }

  Future<List<double>> getSpeedList() async {
    final prefs = await SharedPreferences.getInstance();
    var list = prefs.getStringList(key);
    if (list == null || list.isEmpty) {
      list = const ['0.5', '0.6', '0.8', '1.0', '1.1', '1.2', '1.5', '2.0'];
      await prefs.setStringList(key, list);
    }
    final cached = _speedListCache[key];
    if (cached != null &&
        identical(cached.prefs, prefs) &&
        _stringListsEqual(cached.raw, list)) {
      return List<double>.of(cached.parsed);
    }
    final parsed = [for (final s in list) double.parse(s)];
    _speedListCache[key] = _ListCacheEntry(
      prefs,
      List<String>.of(list),
      parsed,
    );
    return List<double>.of(parsed);
  }

  /// Rreverse is used for compatite bool value save before which set true = 0, false = 1
  Future<bool> getBool({
    required bool defaultValue,
    bool reverse = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    var i = prefs.getInt(key);
    if (i == null) {
      i = reverse ? (defaultValue ? 0 : 1) : (defaultValue ? 1 : 0);
      await prefs.setInt(key, i);
    }
    return reverse ? i == 0 : i == 1;
  }

  /// Rreverse is used for compatite bool value save before which set true = 0, false = 1
  Future<bool> saveBool(boo, {reverse = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final value = reverse ? (boo ? 0 : 1) : (boo ? 1 : 0);
    if (prefs.getInt(key) == value) return true;
    return prefs.setInt(key, value);
  }

  Future<bool> saveDouble(double data) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getDouble(key) == data) return true;
    return prefs.setDouble(key, data);
  }

  Future<double?> getDouble({double defaultValue = 0.0}) async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getDouble(key);
    if (existing == null) {
      await prefs.setDouble(key, defaultValue);
      return defaultValue;
    }
    return existing;
  }

  Future<void> addList(List<String?> addList) async {
    final list = await getStringList();
    await saveStringList([...list, ...addList]);
  }

  Future<void> clearList() async {
    await saveStringList(const <String>[]);
  }
}
