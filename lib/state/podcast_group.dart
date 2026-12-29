import 'dart:async';
import 'dart:collection';
import 'dart:core';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:color_thief_dart/color_thief_dart.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import 'package:flutter_isolate/flutter_isolate.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_android/path_provider_android.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';
import 'package:uuid/uuid.dart';
import 'package:webfeed/webfeed.dart';

import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../type/fireside_data.dart';
import '../type/podcastlocal.dart';
import 'setting_state.dart' as settings;

// Compatibility entry point for jobs scheduled by older releases.
@pragma('vm:entry-point')
void callbackDispatcher() => settings.callbackDispatcher();

const _avatarFallbackColors = <String>['388E3C', '1976D2', 'D32F2F', '00796B'];
const _defaultPrimaryColor = '[0, 150, 136]';

Dio _createSubscribeDio() => Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 30),
    receiveTimeout: const Duration(seconds: 90),
  ),
);

/// Pure-Dart artwork decode, resize (only if >300px), fast PNG encode, and
/// in-memory dominant RGB color extraction — avoids disk re-read, Skia ui.Image
/// re-decode, and GPU readback leaks.
class ProcessedArtwork {
  final Uint8List pngBytes;
  final String primaryColor;
  const ProcessedArtwork(this.pngBytes, this.primaryColor);
}

Future<ProcessedArtwork?> processArtworkBytes(Uint8List rawBytes) async {
  final image = img.decodeImage(rawBytes);
  if (image == null) return null;
  final thumbnail = image.width > 300
      ? img.copyResize(image, width: 300)
      : image;
  final rgbaImage =
      (thumbnail.numChannels == 4 &&
          thumbnail.format == img.Format.uint8 &&
          !thumbnail.hasPalette)
      ? thumbnail
      : thumbnail.convert(
          format: img.Format.uint8,
          numChannels: 4,
          alpha: 255,
        );
  final rgbaBytes = rgbaImage.getBytes(order: img.ChannelOrder.rgba);
  final palette = await getPaletteFromBytes(
    rgbaBytes,
    thumbnail.width,
    thumbnail.height,
    5,
    10,
  );
  final primaryColor = (palette != null && palette.isNotEmpty)
      ? palette[0].toString()
      : _defaultPrimaryColor;
  final pngBytes = img.encodePng(thumbnail, level: 1);
  return ProcessedArtwork(pngBytes, primaryColor);
}

Uint8List _asUint8List(List<int> data) =>
    data is Uint8List ? data : Uint8List.fromList(data);

Future<RssFeed> _parseFeedOffMain(String xmlString) {
  if (xmlString.length > 16384) {
    return Isolate.run(() => RssFeed.parse(xmlString));
  }
  return Future.value(RssFeed.parse(xmlString));
}

Future<ProcessedArtwork?> _processArtworkOffMain(Uint8List rawBytes) {
  return Isolate.run(() => processArtworkBytes(rawBytes));
}

Future<(ProcessedArtwork, String?)?> _downloadAndProcessArtwork(
  Dio dio,
  RssFeed feed,
  SubscribeItem item,
) async {
  final primaryHref = feed.itunes?.image?.href;
  final fallbackUrl = item.imgUrl;
  final avatarIndex = math.Random().nextInt(3);
  final avatarUrl =
      "https://ui-avatars.com/api/?size=300&background="
      "${_avatarFallbackColors[avatarIndex]}&color=fff&name=${item.title}&length=2&bold=true";

  final candidates = <String>[
    if (primaryHref != null && primaryHref.isNotEmpty) primaryHref,
    if (fallbackUrl != null &&
        fallbackUrl.isNotEmpty &&
        fallbackUrl != primaryHref)
      fallbackUrl,
    avatarUrl,
  ];

  for (final url in candidates) {
    try {
      final imageResponse = await dio.get<List<int>>(
        url,
        options: Options(
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 90),
        ),
      );
      final data = imageResponse.data;
      if (data == null || data.isEmpty) continue;
      final processed = await _processArtworkOffMain(_asUint8List(data));
      if (processed != null) {
        return (processed, url);
      }
    } catch (e) {
      developer.log(e.toString(), name: 'Download image error');
    }
  }
  return null;
}

class GroupEntity {
  final String? name;
  final String? id;
  final String? color;
  final List<String?> podcastList;

  GroupEntity(this.name, this.id, this.color, this.podcastList);

  Map<String, Object?> toJson() {
    return {'name': name, 'id': id, 'color': color, 'podcastList': podcastList};
  }

  static GroupEntity fromJson(Map<String, dynamic> json) {
    var list = List<String>.from(json['podcastList'] as Iterable<dynamic>);
    return GroupEntity(
      json['name'] as String?,
      json['id'] as String?,
      json['color'] as String?,
      list,
    );
  }
}

class PodcastGroup extends Equatable {
  /// Group name.
  final String? name;

  final String id;

  /// Group theme color, not used.
  final String? color;

  /// Id lists of podcasts in group.
  final List<String?> podcastList;

  final List<PodcastLocal> podcasts;

  PodcastGroup(
    this.name, {
    this.color = '#000000',
    String? id,
    List<String?>? podcastList,
    List<PodcastLocal>? podcasts,
  }) : id = id ?? Uuid().v4(),
       podcastList = podcastList ?? [],
       podcasts = podcasts ?? [];

  final _dbHelper = DBHelper();

  Future<void> getPodcasts() async {
    podcasts.clear();
    if (podcastList.isNotEmpty) {
      try {
        var result = await _dbHelper.getPodcastLocal(podcastList);
        if (podcasts.isEmpty) podcasts.addAll(result);
      } catch (e) {
        await Future.delayed(Duration(milliseconds: 200));
        try {
          var result = await _dbHelper.getPodcastLocal(podcastList);
          if (podcasts.isEmpty) podcasts.addAll(result);
        } catch (e) {
          developer.log(e.toString());
        }
      }
    }
  }

  Future<PodcastGroup> updatePodcast(PodcastLocal podcast) async {
    var count = await _dbHelper.getPodcastCounts(podcast.id);
    var list = [
      for (var p in podcasts)
        p == podcast ? podcast.copyWith(updateCount: count) : p,
    ];
    return PodcastGroup(
      name,
      id: id,
      color: color,
      podcastList: podcastList,
      podcasts: list,
    );
  }

  void reorderGroup(int oldIndex, int newIndex) {
    final podcast = podcasts.removeAt(oldIndex);
    podcasts.insert(newIndex, podcast);
    podcastList.removeAt(oldIndex);
    podcastList.insert(newIndex, podcast.id);
  }

  void addToGroup(PodcastLocal podcast) {
    if (!podcasts.contains(podcast)) {
      podcasts.add(podcast);
      podcastList.add(podcast.id);
    }
  }

  void addToGroupAt(PodcastLocal podcast, {int index = 0}) {
    if (!podcasts.contains(podcast)) {
      podcasts.insert(index, podcast);
      podcastList.insert(index, podcast.id);
    }
  }

  void deleteFromGroup(PodcastLocal podcast) {
    podcasts.remove(podcast);
    podcastList.remove(podcast.id);
  }

  Color? getColor() {
    if (color != '#000000') {
      var colorInt = int.parse('FF${color!.toUpperCase()}', radix: 16);
      return Color(colorInt).withValues(alpha: 1.0);
    } else {
      return Colors.blue[400];
    }
  }

  GroupEntity toEntity() {
    return GroupEntity(name, id, color, podcastList);
  }

  static PodcastGroup fromEntity(GroupEntity entity) {
    return PodcastGroup(
      entity.name,
      id: entity.id,
      color: entity.color,
      podcastList: entity.podcastList.toSet().toList(),
    );
  }

  @override
  List<Object?> get props => [id, name];
}

enum SubscribeState { none, start, subscribe, fetch, stop, exist, error }

class SubscribeItem {
  ///Rss url.
  String? url;

  ///Rss title.
  String? title;

  /// Subscribe status.
  SubscribeState subscribeState;

  /// Podcast id.
  String id;

  ///Avatar image link.
  String? imgUrl;

  ///Podcast group, default Home.
  String group;

  SubscribeItem(
    this.url,
    this.title, {
    this.subscribeState = SubscribeState.none,
    this.id = '',
    this.imgUrl = '',
    this.group = '',
  });
}

class GroupList extends ChangeNotifier {
  static const int _subscribeConcurrency = 4;

  /// List of all gourps.
  List<PodcastGroup?> _groups = [];
  List<PodcastGroup?> get groups => _groups;

  List<PodcastGroup?> _orderChanged = [];
  List<PodcastGroup?> get orderChanged => _orderChanged;

  /// Subscribe worker isolate (preserved for API compatibility).
  FlutterIsolate? subIsolate;
  late ReceivePort receivePort;
  late SendPort subSendPort;

  /// Current subsribe item.
  SubscribeItem _currentSubscribeItem = SubscribeItem('', '');
  SubscribeItem get currentSubscribeItem => _currentSubscribeItem;

  /// Default false, true if subscribe pipeline is active.
  bool _created = false;
  bool get created => _created;

  final DBHelper _dbHelper;

  /// Groups save in shared_prefrences.
  final KeyValueStorage _groupStorage = KeyValueStorage(groupsKey);

  GroupList({DBHelper? dbHelper}) : _dbHelper = dbHelper ?? DBHelper();

  Future<void>? _loadGroupsFuture;
  bool _groupsLoaded = false;
  Map<String?, List<PodcastGroup?>>? _podcastGroupIndex;
  bool _disposed = false;

  // Bounded-concurrency subscription queue state.
  final Queue<SubscribeItem> _subscribeQueue = Queue<SubscribeItem>();
  final Map<String, Completer<void>> _inFlightUrlLocks =
      <String, Completer<void>>{};
  Dio? _subscribeDio;
  Directory? _cachedAppDocsDir;
  int _activeSubscribers = 0;
  int _batchProcessedCount = 0;
  bool _saveGroupScheduled = false;
  Future<void> _dbWriteChain = Future<void>.value();

  Future<void> _acquireUrlLock(String url, List<String> heldLocks) async {
    while (_inFlightUrlLocks.containsKey(url)) {
      await _inFlightUrlLocks[url]!.future;
    }
    _inFlightUrlLocks[url] = Completer<void>();
    heldLocks.add(url);
  }

  void _releaseUrlLocks(List<String> heldLocks) {
    for (final url in heldLocks) {
      final completer = _inFlightUrlLocks.remove(url);
      if (completer != null && !completer.isCompleted) {
        completer.complete();
      }
    }
    heldLocks.clear();
  }

  void _invalidatePodcastGroupIndex() {
    _podcastGroupIndex = null;
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (_groups.isEmpty && !_groupsLoaded && _loadGroupsFuture == null) {
      loadGroups();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    subIsolate?.kill();
    subIsolate = null;
    _subscribeDio?.close(force: true);
    _subscribeDio = null;
    super.dispose();
  }

  /// Subscribe podcast via bounded-concurrency background pipeline.
  Future<void> setSubscribeItem(SubscribeItem item) async {
    _subscribeQueue.add(item);
    await _start();
  }

  void _setCurrentSubscribeItem(SubscribeItem item) {
    if (_disposed) return;
    _currentSubscribeItem = item;
    notifyListeners();
  }

  Future<void> _start() async {
    if (!_created) {
      _created = true;
      _batchProcessedCount = 0;
      _subscribeDio ??= _createSubscribeDio();
      if (!_disposed) notifyListeners();
    }
    _pumpSubscribeWorkers();
  }

  void _pumpSubscribeWorkers() {
    if (_disposed) return;
    while (_activeSubscribers < _subscribeConcurrency &&
        _subscribeQueue.isNotEmpty) {
      final next = _subscribeQueue.removeFirst();
      _activeSubscribers++;
      _batchProcessedCount++;
      unawaited(
        _processSubscribeItem(next).whenComplete(() {
          _activeSubscribers--;
          if (_disposed) return;
          if (_subscribeQueue.isNotEmpty) {
            _pumpSubscribeWorkers();
          } else if (_activeSubscribers == 0) {
            unawaited(_finishSubscribeBatch());
          }
        }),
      );
    }
  }

  Future<T> _serializeDbWrite<T>(Future<T> Function() action) {
    final result = _dbWriteChain.then((_) => action());
    _dbWriteChain = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _finishSubscribeBatch() async {
    await _dbWriteChain;
    await _flushScheduledGroupSave();
    // Preserve brief completion banner visibility only once at batch drain
    // instead of stalling 2 seconds between every OPML item.
    if (_batchProcessedCount == 1 && !_disposed) {
      await Future.delayed(const Duration(seconds: 2));
    }
    if (_disposed || _subscribeQueue.isNotEmpty || _activeSubscribers > 0) {
      return;
    }
    _subscribeDio?.close();
    _subscribeDio = null;
    _currentSubscribeItem = SubscribeItem('', '');
    _created = false;
    notifyListeners();
  }

  Future<void> _processSubscribeItem(SubscribeItem item) async {
    final rss = item.url;
    if (rss == null || rss.isEmpty) {
      _setCurrentSubscribeItem(
        SubscribeItem(item.url, item.title, subscribeState: SubscribeState.error),
      );
      return;
    }
    final heldLocks = <String>[];
    await _acquireUrlLock(rss, heldLocks);
    final dio = _subscribeDio ??= _createSubscribeDio();
    _setCurrentSubscribeItem(
      SubscribeItem(rss, item.title, subscribeState: SubscribeState.start),
    );
    try {
      final response = await dio.get<String>(
        rss,
        options: Options(responseType: ResponseType.plain),
      );
      final xmlBody = response.data;
      if (xmlBody == null || xmlBody.isEmpty) {
        _setCurrentSubscribeItem(
          SubscribeItem(rss, item.title, subscribeState: SubscribeState.error),
        );
        return;
      }

      late final RssFeed feed;
      try {
        feed = await _parseFeedOffMain(xmlBody);
      } catch (e) {
        developer.log('Parse error', error: e);
        _setCurrentSubscribeItem(
          SubscribeItem(rss, item.title, subscribeState: SubscribeState.error),
        );
        return;
      }

      final realUrl = response.redirects.isEmpty
          ? rss
          : response.realUri.toString();
      if (realUrl != rss) {
        await _acquireUrlLock(realUrl, heldLocks);
      }
      final existingId = await _serializeDbWrite(
        () => _dbHelper.checkPodcast(realUrl),
      );
      if (existingId != '') {
        _setCurrentSubscribeItem(
          SubscribeItem(
            realUrl,
            item.title,
            subscribeState: SubscribeState.exist,
          ),
        );
        await _subscribeNewPodcast(
          id: existingId,
          groupName: item.group.isEmpty ? 'Home' : item.group,
        );
        return;
      }

      final dir = _cachedAppDocsDir ??= await getApplicationDocumentsDirectory();
      final artworkResult = await _downloadAndProcessArtwork(dio, feed, item);
      if (artworkResult == null) {
        _setCurrentSubscribeItem(
          SubscribeItem(rss, item.title, subscribeState: SubscribeState.error),
        );
        return;
      }

      final (artwork, imageUrl) = artworkResult;
      final uuid = Uuid().v4();
      final imagePath = '${dir.path}/$uuid.png';
      await File(imagePath).writeAsBytes(artwork.pngBytes);

      final author = feed.itunes?.author ?? feed.author ?? '';
      final provider = feed.generator ?? '';
      final link = feed.link ?? '';
      final funding = feed.podcastFunding != null &&
              feed.podcastFunding!.isNotEmpty
          ? [
              for (final f in feed.podcastFunding!)
                if (f?.url != null) f!.url,
            ]
          : <String>[];
      final podcastLocal = PodcastLocal(
        feed.title,
        imageUrl,
        realUrl,
        artwork.primaryColor,
        author,
        uuid,
        imagePath,
        provider,
        link,
        funding,
        description: feed.description,
      );

      final existingBeforeInsert = await _serializeDbWrite(() async {
        final existing = await _dbHelper.checkPodcast(realUrl);
        if (existing != '') return existing;
        await _dbHelper.savePodcastLocal(podcastLocal);
        return '';
      });
      if (existingBeforeInsert != '') {
        final staleFile = File(imagePath);
        if (await staleFile.exists()) {
          await staleFile.delete();
        }
        _setCurrentSubscribeItem(
          SubscribeItem(
            realUrl,
            item.title,
            subscribeState: SubscribeState.exist,
          ),
        );
        await _subscribeNewPodcast(
          id: existingBeforeInsert,
          groupName: item.group.isEmpty ? 'Home' : item.group,
        );
        return;
      }

      _setCurrentSubscribeItem(
        SubscribeItem(
          rss,
          item.title,
          subscribeState: SubscribeState.subscribe,
        ),
      );
      _addSubscribedPodcastToGroup(
        podcastLocal,
        groupName: item.group.isEmpty ? 'Home' : item.group,
      );

      if (provider.contains('fireside')) {
        final data = FiresideData(uuid, link);
        try {
          await data.fatchData();
        } catch (e) {
          developer.log(e.toString(), name: 'Fatch fireside data error');
        }
      }
      await _serializeDbWrite(() => _dbHelper.savePodcastRss(feed, uuid));
      _setCurrentSubscribeItem(
        SubscribeItem(rss, item.title, subscribeState: SubscribeState.fetch),
      );
    } catch (e) {
      developer.log('$e confirm');
      _setCurrentSubscribeItem(
        SubscribeItem(rss, item.title, subscribeState: SubscribeState.error),
      );
    } finally {
      _releaseUrlLocks(heldLocks);
    }
  }

  /// Isolate listener to get subscribe status (preserved for API compatibility).
  void listen() {
    receivePort.distinct().listen((message) {
      if (message is SendPort) {
        subSendPort = message;
      } else if (message is List) {
        _setCurrentSubscribeItem(
          SubscribeItem(
            message[1],
            message[0],
            subscribeState: SubscribeState.values[message[2]],
          ),
        );
        if (message.length == 5) {
          _subscribeNewPodcast(id: message[3], groupName: message[4]);
        }
      } else if (message is String && message == "done") {
        subIsolate?.kill();
        subIsolate = null;
        _currentSubscribeItem = SubscribeItem('', '');
        _created = false;
        notifyListeners();
      }
    });
  }

  Future<void> _hydrateGroups(List<PodcastGroup?> targetGroups) async {
    final uniqueIds = <String?>{};
    for (final group in targetGroups) {
      if (group != null) {
        uniqueIds.addAll(group.podcastList);
      }
    }
    if (uniqueIds.isEmpty) {
      for (final group in targetGroups) {
        group?.podcasts.clear();
      }
      return;
    }

    List<PodcastLocal> fetched;
    final idList = uniqueIds.toList();
    try {
      fetched = await _dbHelper.getPodcastLocal(idList);
    } catch (e) {
      await Future.delayed(const Duration(milliseconds: 200));
      try {
        fetched = await _dbHelper.getPodcastLocal(idList);
      } catch (e) {
        developer.log(e.toString());
        return;
      }
    }

    final byId = <String?, PodcastLocal>{
      for (final podcast in fetched) podcast.id: podcast,
    };
    for (final group in targetGroups) {
      if (group == null) continue;
      group.podcasts
        ..clear()
        ..addAll([
          for (final id in group.podcastList)
            if (byId[id] != null) byId[id]!,
        ]);
    }
  }

  /// Mange groups states in app.
  /// Load groups from storage at start (coalesced across concurrent callers).
  Future<void> loadGroups() {
    if (_loadGroupsFuture != null) return _loadGroupsFuture!;
    final future = _doLoadGroups();
    _loadGroupsFuture = future;
    return future.whenComplete(() {
      if (identical(_loadGroupsFuture, future)) {
        _loadGroupsFuture = null;
      }
    });
  }

  Future<void> _doLoadGroups() async {
    final loadgroups = await _groupStorage.getGroups();
    if (_disposed) return;
    final loaded = [
      for (final entity in loadgroups ?? const <GroupEntity>[])
        PodcastGroup.fromEntity(entity),
    ];
    await _hydrateGroups(loaded);
    if (_disposed) return;
    _groups = loaded;
    _groupsLoaded = true;
    _invalidatePodcastGroupIndex();
    notifyListeners();
  }

  void addToOrderChanged(PodcastGroup? group) {
    if (_orderChanged.contains(group)) {
      _orderChanged = [for (var g in _orderChanged) g == group ? group : g];
    } else {
      _orderChanged = [..._orderChanged, group];
    }
    notifyListeners();
  }

  void drlFromOrderChanged(String? name) {
    _orderChanged = [
      for (var group in _orderChanged)
        if (group!.name != name) group,
    ];
    notifyListeners();
  }

  void clearOrderChanged() {
    _orderChanged.clear();
  }

  /// Update podcasts of each group using a single deduplicated batch DB lookup.
  Future<void> updateGroups() async {
    await _hydrateGroups(_groups);
    if (_disposed) return;
    _groups = [..._groups];
    _invalidatePodcastGroupIndex();
    notifyListeners();
  }

  /// Add new group.
  Future<void> addGroup(PodcastGroup podcastGroup) async {
    _groups = [..._groups, podcastGroup];
    _invalidatePodcastGroupIndex();
    notifyListeners();
    await _saveGroup();
  }

  /// Remove group.
  Future<void> delGroup(PodcastGroup podcastGroup) async {
    final homeGroup = _groups.first!;
    final existing = homeGroup.podcasts.toSet();
    for (var podcast in podcastGroup.podcasts) {
      if (existing.add(podcast)) {
        homeGroup.podcasts.add(podcast);
        homeGroup.podcastList.add(podcast.id);
      }
    }
    _groups = [
      for (var group in _groups)
        if (group!.id != podcastGroup.id) group,
    ];
    _invalidatePodcastGroupIndex();
    notifyListeners();
    await _saveGroup();
  }

  Future<void> updateGroup(PodcastGroup podcastGroup) async {
    _groups = [
      for (var group in _groups) group == podcastGroup ? podcastGroup : group,
    ];
    _invalidatePodcastGroupIndex();
    notifyListeners();
    _saveGroup();
  }

  Future<void> _updateGroups() async {
    _groups = [..._groups];
    _invalidatePodcastGroupIndex();
    notifyListeners();
    await _saveGroup();
  }

  void _scheduleGroupSave() {
    if (_saveGroupScheduled) return;
    _saveGroupScheduled = true;
    scheduleMicrotask(() {
      unawaited(_flushScheduledGroupSave());
    });
  }

  Future<void> _flushScheduledGroupSave() async {
    if (!_saveGroupScheduled) return;
    _saveGroupScheduled = false;
    await _saveGroup();
  }

  Future<void> _saveGroup() async {
    await _groupStorage.saveGroup(_groups.map((it) => it!.toEntity()).toList());
  }

  /// Subscribe podcast from search result.
  Future subscribe(PodcastLocal podcast) async {
    await _dbHelper.savePodcastLocal(podcast);
    _groups.first!.addToGroupAt(podcast);
    _updateGroups();
  }

  void _addSubscribedPodcastToGroup(
    PodcastLocal podcast, {
    String groupName = 'Home',
  }) {
    for (final group in _groups) {
      if (group!.name == groupName) {
        if (group.podcastList.contains(podcast.id)) {
          return;
        }
        group.addToGroupAt(podcast);
        _groups = [..._groups];
        _invalidatePodcastGroupIndex();
        if (!_disposed) notifyListeners();
        _scheduleGroupSave();
        return;
      }
    }
    _groups = [
      ..._groups,
      PodcastGroup(groupName, podcastList: [podcast.id], podcasts: [podcast]),
    ];
    _invalidatePodcastGroupIndex();
    if (!_disposed) notifyListeners();
    _scheduleGroupSave();
  }

  /// Subscribe podcast from OPML.
  Future<bool> _subscribeNewPodcast({
    String? id,
    String groupName = 'Home',
  }) async {
    final podcasts = await _dbHelper.getPodcastLocal([id]);
    if (podcasts.isEmpty) return false;
    _addSubscribedPodcastToGroup(podcasts.first, groupName: groupName);
    await _flushScheduledGroupSave();
    return true;
  }

  Map<String?, List<PodcastGroup?>> _getOrBuildPodcastGroupIndex() {
    var index = _podcastGroupIndex;
    if (index != null) return index;
    index = <String?, List<PodcastGroup?>>{};
    for (final group in _groups) {
      if (group == null) continue;
      for (final podcastId in group.podcastList) {
        (index[podcastId] ??= <PodcastGroup?>[]).add(group);
      }
    }
    _podcastGroupIndex = index;
    return index;
  }

  List<PodcastGroup?> getPodcastGroup(String? id) {
    final matches = _getOrBuildPodcastGroupIndex()[id];
    if (matches == null || matches.isEmpty) return <PodcastGroup?>[];
    return List<PodcastGroup?>.of(matches);
  }

  //Change podcast groups
  Future<void> changeGroup(
    PodcastLocal podcast,
    List<PodcastGroup?> list,
  ) async {
    for (var group in getPodcastGroup(podcast.id)) {
      if (list.contains(group)) {
        list.remove(group);
      } else {
        group!.deleteFromGroup(podcast);
      }
    }
    for (var s in list) {
      s!.addToGroup(podcast);
    }
    _updateGroups();
  }

  Future<void> _unsubscribe(PodcastLocal podcast) async {
    for (var group in _groups) {
      group!.deleteFromGroup(podcast);
    }
    _updateGroups();
    await _dbHelper.delPodcastLocal(podcast.id);
  }

  /// Delete podcsat from device.
  Future<void> removePodcast(PodcastLocal podcast) async {
    await _unsubscribe(podcast);
    await File(podcast.imagePath!).delete();
  }

  Future<void> saveOrder(PodcastGroup? group) async {
    PodcastGroup? orderedGroup;
    for (var g in _orderChanged) {
      if (g == group) orderedGroup = g;
    }
    _groups = [for (var g in _groups) g == orderedGroup ? orderedGroup : g];
    _invalidatePodcastGroupIndex();
    notifyListeners();
    await _saveGroup();
  }
}

@pragma('vm:entry-point')
Future<void> subIsolateEntryPoint(SendPort sendPort) async {
  if (Platform.isAndroid) SharedPreferencesAndroid.registerWith();
  if (Platform.isAndroid) PathProviderAndroid.registerWith();
  final items = Queue<SubscribeItem>();
  var running = false;
  final dbHelper = DBHelper();
  final dio = _createSubscribeDio();
  Directory? cachedDir;
  final subReceivePort = ReceivePort();
  sendPort.send(subReceivePort.sendPort);

  Future<void> drainQueue() async {
    if (running) return;
    running = true;
    try {
      while (items.isNotEmpty) {
        final item = items.removeFirst();
        final rss = item.url!;
        sendPort.send([item.title, item.url, 1]);
        try {
          final response = await dio.get<String>(
            rss,
            options: Options(responseType: ResponseType.plain),
          );
          late final RssFeed p;
          try {
            p = RssFeed.parse(response.data!);
          } catch (e) {
            developer.log('Parse error', error: e);
            sendPort.send([item.title, item.url, 6]);
            sendPort.send([item.title, item.url, 4]);
            continue;
          }

          final realUrl = response.redirects.isEmpty
              ? rss
              : response.realUri.toString();
          final checkUrl = await dbHelper.checkPodcast(realUrl);
          if (checkUrl != '') {
            sendPort.send([item.title, realUrl, 5, checkUrl, item.group]);
            sendPort.send([item.title, item.url, 4]);
            continue;
          }

          final dir = cachedDir ??= await getApplicationDocumentsDirectory();
          final artworkResult = await _downloadAndProcessArtwork(dio, p, item);
          if (artworkResult == null) {
            sendPort.send([item.title, item.url, 6]);
            sendPort.send([item.title, item.url, 4]);
            continue;
          }
          final (artwork, imageUrl) = artworkResult;
          final uuid = Uuid().v4();
          final imagePath = "${dir.path}/$uuid.png";
          await File(imagePath).writeAsBytes(artwork.pngBytes);

          final author = p.itunes?.author ?? p.author ?? '';
          final provider = p.generator ?? '';
          final link = p.link ?? '';
          final funding = p.podcastFunding != null &&
                  p.podcastFunding!.isNotEmpty
              ? [
                  for (var f in p.podcastFunding!)
                    if (f?.url != null) f!.url,
                ]
              : <String>[];
          final podcastLocal = PodcastLocal(
            p.title,
            imageUrl,
            realUrl,
            artwork.primaryColor,
            author,
            uuid,
            imagePath,
            provider,
            link,
            funding,
            description: p.description,
          );

          await dbHelper.savePodcastLocal(podcastLocal);
          sendPort.send([item.title, item.url, 2, uuid, item.group]);

          if (provider.contains('fireside')) {
            final data = FiresideData(uuid, link);
            try {
              await data.fatchData();
            } catch (e) {
              developer.log(e.toString(), name: 'Fatch fireside data error');
            }
          }
          await dbHelper.savePodcastRss(p, uuid);
          sendPort.send([item.title, item.url, 3, uuid]);
          if (items.isEmpty) {
            await Future.delayed(const Duration(seconds: 2));
          }
          sendPort.send([item.title, item.url, 4]);
        } catch (e) {
          developer.log('$e confirm');
          sendPort.send([item.title, item.url, 6]);
          sendPort.send([item.title, item.url, 4]);
        }
      }
      sendPort.send("done");
    } finally {
      running = false;
    }
  }

  subReceivePort.distinct().listen((message) {
    if (message is List<dynamic>) {
      items.add(
        SubscribeItem(
          message[0],
          message[1],
          imgUrl: message[2],
          group: message[3],
        ),
      );
      unawaited(drainQueue());
    }
  });
}
