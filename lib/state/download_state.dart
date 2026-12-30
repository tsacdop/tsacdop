import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../type/episode_task.dart';
import '../type/episodebrief.dart';

/// A transparent [List<EpisodeTask>] maintaining lazy O(1) lookup indexes by
/// `taskId` and `episode.enclosureUrl` while remaining 100% compatible with
/// direct external mutations (such as `state.episodeTasks.add(...)` in tests).
class _IndexedEpisodeTaskList extends ListBase<EpisodeTask> {
  final List<EpisodeTask> _items = <EpisodeTask>[];
  final Map<String, EpisodeTask> _byTaskId = <String, EpisodeTask>{};
  final Map<String, EpisodeTask> _byUrl = <String, EpisodeTask>{};
  bool _dirty = false;

  void _indexOne(EpisodeTask task) {
    final taskId = task.taskId;
    if (taskId != null && taskId.isNotEmpty) {
      _byTaskId[taskId] = task;
    }
    final url = task.episode?.enclosureUrl;
    if (url != null) {
      _byUrl.putIfAbsent(url, () => task);
    }
  }

  void _ensureIndexed() {
    if (!_dirty) return;
    _byTaskId.clear();
    _byUrl.clear();
    for (final task in _items) {
      _indexOne(task);
    }
    _dirty = false;
  }

  EpisodeTask? lookupByTaskId(String? taskId) {
    if (taskId == null || taskId.isEmpty) return null;
    _ensureIndexed();
    return _byTaskId[taskId];
  }

  EpisodeTask? lookupByUrl(String? url) {
    if (url == null) return null;
    _ensureIndexed();
    return _byUrl[url];
  }

  @override
  int get length => _items.length;

  @override
  set length(int newLength) {
    _items.length = newLength;
    _dirty = true;
  }

  @override
  EpisodeTask operator [](int index) => _items[index];

  @override
  void operator []=(int index, EpisodeTask value) {
    _items[index] = value;
    _dirty = true;
  }

  @override
  void add(EpisodeTask element) {
    _items.add(element);
    if (!_dirty) {
      _indexOne(element);
    }
  }

  @override
  void addAll(Iterable<EpisodeTask> iterable) {
    final startIndex = _items.length;
    _items.addAll(iterable);
    if (!_dirty) {
      for (var i = startIndex; i < _items.length; i++) {
        _indexOne(_items[i]);
      }
    }
  }

  @override
  void clear() {
    _items.clear();
    _byTaskId.clear();
    _byUrl.clear();
    _dirty = false;
  }

  @override
  bool remove(Object? element) {
    final removed = _items.remove(element);
    if (removed) _dirty = true;
    return removed;
  }

  @override
  EpisodeTask removeAt(int index) {
    final removed = _items.removeAt(index);
    _dirty = true;
    return removed;
  }

  @override
  void removeWhere(bool Function(EpisodeTask element) test) {
    final prevLength = _items.length;
    _items.removeWhere(test);
    if (_items.length != prevLength) {
      _dirty = true;
    }
  }
}

final RegExp _illegalFileNameChars = RegExp(r'[\/\\?*:|"<>]+');
final RegExp _validAudioExt = RegExp(r'^[a-zA-Z0-9]{1,8}$');

/// Sanitizes a podcast or episode name for safe use as a path segment.
String sanitizeDownloadPathSegment(String? raw, {String fallback = 'podcast'}) {
  final cleaned = (raw ?? '')
      .replaceAll(_illegalFileNameChars, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return cleaned.isEmpty ? fallback : cleaned;
}

/// Extracts a clean file extension from an episode enclosure URL, ignoring
/// query parameters and fragments (e.g. `default.mp3?aid=rss_feed` -> `mp3`).
String extractDownloadExtension(String enclosureUrl) {
  final uriPath = Uri.tryParse(enclosureUrl)?.path ?? enclosureUrl;
  final basename = uriPath.split('/').last;
  final dotIndex = basename.lastIndexOf('.');
  if (dotIndex >= 0 && dotIndex < basename.length - 1) {
    final ext = basename.substring(dotIndex + 1).toLowerCase();
    if (_validAudioExt.hasMatch(ext)) {
      return ext;
    }
  }
  return 'mp3';
}

/// Builds a download file name capped at 100 chars while preserving the
/// timestamp suffix and file extension.
String buildDownloadFileName(
  String? title,
  String enclosureUrl,
  String timestampSuffix,
) {
  final ext = extractDownloadExtension(enclosureUrl);
  final suffix = '$timestampSuffix.$ext';
  final safeTitle = sanitizeDownloadPathSegment(title, fallback: 'episode');
  final maxTitleLength = 100 - suffix.length;
  final truncatedTitle = maxTitleLength <= 0
      ? ''
      : (safeTitle.length > maxTitleLength
            ? safeTitle.substring(0, maxTitleLength)
            : safeTitle);
  return '$truncatedTitle$suffix';
}

/// Builds a valid RFC 3986 `file://` URI for a downloaded file, percent-encoding
/// special characters (such as `%` in `"99% Invisible"`) in both directory and
/// file name segments.
String buildDownloadFileUri(String savedDir, String filename) {
  return Uri.file(path.join(savedDir, filename)).toString();
}

/// Parses a stored `mediaId` URI, safely handling legacy unencoded `file://`
/// strings that contain characters like `%` or spaces in directory names.
Uri? tryParseMediaUri(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final parsed = Uri.tryParse(raw);
  if (parsed != null) return parsed;
  if (raw.startsWith('file://')) {
    return Uri.file(raw.substring(7));
  }
  return null;
}

@pragma('vm:entry-point')
void downloadCallback(String id, int rawStatus, int progress) {
  final status = DownloadTaskStatus.fromInt(rawStatus);
  developer.log('Homepage callback task in $id  status ($status) $progress');
  final send = IsolateNameServer.lookupPortByName('downloader_send_port');
  // FlutterEngine isolates can only exchange primitive values, not enums.
  send?.send([id, rawStatus, progress]);
}

@pragma('vm:entry-point')
void autoDownloadCallback(String id, int rawStatus, int progress) {
  final status = DownloadTaskStatus.fromInt(rawStatus);
  developer.log(
    'Autodownload callback task in $id  status ($status) $progress',
  );
  final send = IsolateNameServer.lookupPortByName('auto_downloader_send_port');
  send?.send([id, rawStatus, progress]);
}

//For background auto downlaod
class AutoDownloader {
  final DBHelper _dbHelper;
  final List<EpisodeTask> _episodeTasks = [];
  final Map<String, EpisodeTask> _tasksById = {};
  final Completer _completer = Completer();
  final Completer<void> _enqueueReady = Completer<void>();
  ReceivePort? _port;
  bool _enqueuing = false;
  AutoDownloader({DBHelper? dbHelper}) : _dbHelper = dbHelper ?? DBHelper() {
    FlutterDownloader.registerCallback(autoDownloadCallback);
  }

  void bindBackgroundIsolate() {
    var port = ReceivePort();
    _port = port;
    var isSuccess = IsolateNameServer.registerPortWithName(
      port.sendPort,
      'auto_downloader_send_port',
    );
    if (!isSuccess) {
      port.close();
      IsolateNameServer.removePortNameMapping('auto_downloader_send_port');
      bindBackgroundIsolate();
      return;
    }
    port.listen((dynamic data) {
      String? id = data[0];
      final status = DownloadTaskStatus.fromInt(data[1] as int);
      int? progress = data[2];

      final episodeTask = id != null ? _tasksById[id] : null;
      if (episodeTask == null) return;
      episodeTask.status = status;
      episodeTask.progress = progress;
      if (status == DownloadTaskStatus.complete) {
        _saveMediaId(episodeTask);
      } else if (status == DownloadTaskStatus.failed ||
          status == DownloadTaskStatus.canceled) {
        _removeEpisodeTaskByUrl(episodeTask.episode!.enclosureUrl);
        _finishIfIdle();
      }
    });
  }

  void _removeEpisodeTaskByUrl(String url) {
    _episodeTasks.removeWhere((element) {
      final matches = element.episode?.enclosureUrl == url;
      if (matches && element.taskId != null) {
        _tasksById.remove(element.taskId);
      }
      return matches;
    });
  }

  void _unbindBackgroundIsolate() {
    IsolateNameServer.removePortNameMapping('auto_downloader_send_port');
    _port?.close();
    _port = null;
    if (!_completer.isCompleted) _completer.complete();
  }

  void _finishIfIdle() {
    if (!_enqueuing && _episodeTasks.isEmpty) _unbindBackgroundIsolate();
  }

  Future<Directory> _getDownloadDirectory() async {
    final storage = KeyValueStorage(downloadPositionKey);
    final index = await storage.getInt();
    final externalDirs = await getExternalStorageDirectories();
    return externalDirs![index];
  }

  Future _saveMediaId(EpisodeTask episodeTask) async {
    // A very small file can finish before enqueue has saved its task ID.
    await _enqueueReady.future;
    final completeTask = await FlutterDownloader.loadTasksWithRawQuery(
      query: "SELECT * FROM task WHERE task_id = '${episodeTask.taskId}'",
    );
    if (completeTask == null || completeTask.isEmpty) {
      _episodeTasks.remove(episodeTask);
      if (episodeTask.taskId != null) _tasksById.remove(episodeTask.taskId);
      _finishIfIdle();
      return;
    }
    final filePath = buildDownloadFileUri(
      completeTask.first.savedDir,
      completeTask.first.filename!,
    );
    var fileStat = await File(
      path.join(completeTask.first.savedDir, completeTask.first.filename),
    ).stat();
    await _dbHelper.saveMediaId(
      episodeTask.episode!.enclosureUrl,
      filePath,
      episodeTask.taskId,
      fileStat.size,
    );
    _removeEpisodeTaskByUrl(episodeTask.episode!.enclosureUrl);
    _finishIfIdle();
  }

  Future startTask(
    List<EpisodeBrief> episodes, {
    bool showNotification = false,
  }) async {
    final tasks = await FlutterDownloader.loadTasks();
    if (tasks == null) throw StateError('Could not load download tasks');
    final queuedUrls = tasks.map((task) => task.url).toSet();
    final createdDirs = <String>{};
    final newlySaved = <String, String>{};
    Directory? cachedDir;
    _enqueuing = true;
    try {
      final candidates = <EpisodeBrief>[];
      final seenUrls = <String>{};
      for (final episode in episodes) {
        if (queuedUrls.contains(episode.enclosureUrl) ||
            !seenUrls.add(episode.enclosureUrl)) {
          continue;
        }
        candidates.add(episode);
      }
      final downloadedUrls = candidates.isEmpty
          ? const <String>{}
          : await _dbHelper.getDownloadedUrls([
              for (final e in candidates) e.enclosureUrl,
            ]);

      for (var episode in candidates) {
        if (downloadedUrls.contains(episode.enclosureUrl)) {
          continue;
        }
        final dir = cachedDir ??= await _getDownloadDirectory();
        var localPath = path.join(
          dir.path,
          sanitizeDownloadPathSegment(episode.feedTitle),
        );
        if (createdDirs.add(localPath)) {
          final saveDir = Directory(localPath);
          if (!await saveDir.exists()) {
            await saveDir.create();
          }
        }
        var datePlus = DateTime.now().microsecondsSinceEpoch.toString();
        var fileName = buildDownloadFileName(
          episode.title,
          episode.enclosureUrl,
          datePlus,
        );
        var taskId = await FlutterDownloader.enqueue(
          fileName: fileName,
          url: episode.enclosureUrl,
          savedDir: localPath,
          showNotification: showNotification,
          openFileFromNotification: false,
        );
        if (taskId == null) {
          continue;
        }
        queuedUrls.add(episode.enclosureUrl);
        final episodeTask = EpisodeTask(episode, taskId);
        _episodeTasks.add(episodeTask);
        _tasksById[taskId] = episodeTask;
        newlySaved[episode.enclosureUrl] = taskId;
      }
      if (newlySaved.isNotEmpty) {
        await _dbHelper.saveDownloadedBatch(newlySaved);
      }
    } finally {
      _enqueuing = false;
      _enqueueReady.complete();
      _finishIfIdle();
    }
    await _completer.future;
    return;
  }
}

//For download episode inside app
class DownloadState extends ChangeNotifier {
  final DBHelper _dbHelper;
  Future<void> _operations = Future<void>.value();
  ReceivePort? _port;
  _IndexedEpisodeTaskList _episodeTasks = _IndexedEpisodeTaskList();
  List<EpisodeTask> get episodeTasks => _episodeTasks;
  bool _tasksLoadRequested = false;
  List<Directory>? _cachedExternalDirs;

  DownloadState({DBHelper? dbHelper}) : _dbHelper = dbHelper ?? DBHelper() {
    _autoDelete();
    _bindBackgroundIsolate();
    FlutterDownloader.registerCallback(downloadCallback);
  }

  // Loading and completion must finish before deletion clears the same episode.
  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _operations.then((_) => operation());
    _operations = result.then<void>((_) {}, onError: (Object error) {});
    return result;
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    if (!_tasksLoadRequested) {
      _tasksLoadRequested = true;
      _loadTasks();
    }
  }

  Future<void> _loadTasks() => _serialize(() async {
    final loadedTasks = _IndexedEpisodeTaskList();
    final dbHelper = _dbHelper;
    final tasks = await FlutterDownloader.loadTasks();
    if (tasks != null && tasks.isNotEmpty) {
      final uniqueUrls = <String>{for (final task in tasks) task.url}.toList();
      // Uses single WHERE enclosure_url IN (...) query on real DBHelper,
      // automatically falling back to getRssItemWithUrl for mock subclasses.
      final fetchedEpisodes = await dbHelper.getRssItemsWithUrls(uniqueUrls);
      final episodesByUrl = <String, EpisodeBrief?>{
        for (final entry in fetchedEpisodes.entries) entry.key: entry.value,
      };

      // Check file existence & size in one stat() syscall concurrently.
      final completeStats = <String, FileStat>{};
      final completeTasks = [
        for (final task in tasks)
          if (episodesByUrl[task.url] != null &&
              task.status == DownloadTaskStatus.complete &&
              task.filename != null)
            task,
      ];
      const fsConcurrency = 16;
      for (var i = 0; i < completeTasks.length; i += fsConcurrency) {
        final chunk = completeTasks.sublist(
          i,
          i + fsConcurrency > completeTasks.length
              ? completeTasks.length
              : i + fsConcurrency,
        );
        final stats = await Future.wait(
          chunk.map((t) => File(path.join(t.savedDir, t.filename)).stat()),
        );
        for (var j = 0; j < chunk.length; j++) {
          completeStats[chunk[j].taskId] = stats[j];
        }
      }

      for (final task in tasks) {
        var episode = episodesByUrl[task.url];
        if (episode == null) {
          await FlutterDownloader.remove(
            taskId: task.taskId,
            shouldDeleteContent: true,
          );
        } else if (task.status == DownloadTaskStatus.complete) {
          final fileStat = completeStats[task.taskId];
          final exist =
              fileStat != null && fileStat.type != FileSystemEntityType.notFound;
          if (!exist) {
            await FlutterDownloader.remove(
              taskId: task.taskId,
              shouldDeleteContent: true,
            );
            if (episode.downloaded == task.taskId) {
              await dbHelper.delDownloaded(episode.enclosureUrl);
            }
          } else {
            if (episode.enclosureUrl == episode.mediaId) {
              final filePath = buildDownloadFileUri(
                task.savedDir,
                task.filename!,
              );
              final saved = await dbHelper.saveMediaId(
                episode.enclosureUrl,
                filePath,
                task.taskId,
                fileStat.size,
              );
              if (saved == 0) continue;
              episode = await dbHelper.getRssItemWithUrl(task.url);
              episodesByUrl[task.url] = episode;
            }
            loadedTasks.add(
              EpisodeTask(
                episode,
                task.taskId,
                progress: task.progress,
                status: task.status,
              ),
            );
          }
        } else {
          loadedTasks.add(
            EpisodeTask(
              episode,
              task.taskId,
              progress: task.progress,
              status: task.status,
            ),
          );
        }
      }
    }
    _episodeTasks = loadedTasks;
    notifyListeners();
  });

  Future<Directory> _getDownloadDirectory() async {
    final storage = KeyValueStorage(downloadPositionKey);
    final index = await storage.getInt();
    final externalDirs =
        _cachedExternalDirs ??= await getExternalStorageDirectories();
    return externalDirs![index];
  }

  void _bindBackgroundIsolate() {
    final port = ReceivePort();
    _port = port;
    final isSuccess = IsolateNameServer.registerPortWithName(
      port.sendPort,
      'downloader_send_port',
    );
    if (!isSuccess) {
      _unbindBackgroundIsolate();
      _bindBackgroundIsolate();
      return;
    }

    port.listen((dynamic data) {
      String? id = data[0];
      final status = DownloadTaskStatus.fromInt(data[1] as int);
      int? progress = data[2];

      final episodeTask = _episodeTasks.lookupByTaskId(id);
      if (episodeTask == null) return;
      final changed =
          episodeTask.status != status || episodeTask.progress != progress;
      episodeTask.status = status;
      episodeTask.progress = progress;
      if (status == DownloadTaskStatus.complete) {
        _saveMediaId(episodeTask).then((value) {
          notifyListeners();
        });
      } else if (changed) {
        notifyListeners();
      }
    });
  }

  Future<void> _saveMediaId(EpisodeTask episodeTask) => _serialize(() async {
    if (_episodeTasks.lookupByTaskId(episodeTask.taskId) == null) return;
    final completeTask = await FlutterDownloader.loadTasksWithRawQuery(
      query: "SELECT * FROM task WHERE task_id = '${episodeTask.taskId}'",
    );
    if (completeTask == null || completeTask.isEmpty) return;
    final filePath = buildDownloadFileUri(
      completeTask.first.savedDir,
      completeTask.first.filename!,
    );
    final fileStat = await File(
      path.join(completeTask.first.savedDir, completeTask.first.filename),
    ).stat();
    final saved = await _dbHelper.saveMediaId(
      episodeTask.episode!.enclosureUrl,
      filePath,
      episodeTask.taskId,
      fileStat.size,
    );
    if (saved == 0) return;
    final episode = await _dbHelper.getRssItemWithUrl(
      episodeTask.episode!.enclosureUrl,
    );
    _removeTask(episodeTask.episode);
    _episodeTasks.add(
      EpisodeTask(
        episode,
        episodeTask.taskId,
        progress: 100,
        status: DownloadTaskStatus.complete,
      ),
    );
  });

  void _unbindBackgroundIsolate() {
    IsolateNameServer.removePortNameMapping('downloader_send_port');
    _port?.close();
    _port = null;
  }

  EpisodeTask episodeToTask(EpisodeBrief? episode) {
    if (episode == null) return EpisodeTask(null, '');
    return _episodeTasks.lookupByUrl(episode.enclosureUrl) ??
        EpisodeTask(episode, '');
  }

  @override
  void dispose() {
    _unbindBackgroundIsolate();
    super.dispose();
  }

  Future<void> startTask(
    EpisodeBrief episode, {
    bool showNotification = true,
  }) => _serialize(() async {
    final tasks = await FlutterDownloader.loadTasks();
    if (tasks == null) throw StateError('Could not load download tasks');
    if (tasks.any((task) => task.url == episode.enclosureUrl)) return;
    var isDownloaded = await _dbHelper.isDownloaded(episode.enclosureUrl);
    if (!isDownloaded) {
      final dir = await _getDownloadDirectory();
      var localPath = path.join(
        dir.path,
        sanitizeDownloadPathSegment(episode.feedTitle),
      );
      final saveDir = Directory(localPath);
      var hasExisted = await saveDir.exists();
      if (!hasExisted) {
        await saveDir.create();
      }
      var datePlus = DateTime.now().microsecondsSinceEpoch.toString();
      var fileName = buildDownloadFileName(
        episode.title,
        episode.enclosureUrl,
        datePlus,
      );
      var taskId = await FlutterDownloader.enqueue(
        fileName: fileName,
        url: episode.enclosureUrl,
        savedDir: localPath,
        showNotification: showNotification,
        openFileFromNotification: false,
      );
      if (taskId == null) return;
      _episodeTasks.add(EpisodeTask(episode, taskId));
      await _dbHelper.saveDownloaded(episode.enclosureUrl, taskId);
      notifyListeners();
    }
  });

  /// Batch-enqueue multiple episodes with a single `loadTasks()` IPC, batch DB
  /// checks/writes, cached download directory, and single `notifyListeners()`.
  Future<void> startTasks(
    List<EpisodeBrief> episodes, {
    bool showNotification = true,
  }) => _serialize(() async {
    if (episodes.isEmpty) return;
    final tasks = await FlutterDownloader.loadTasks();
    if (tasks == null) throw StateError('Could not load download tasks');
    final queuedUrls = <String>{for (final task in tasks) task.url};
    final candidates = <EpisodeBrief>[];
    final seenUrls = <String>{};
    for (final episode in episodes) {
      if (queuedUrls.contains(episode.enclosureUrl) ||
          !seenUrls.add(episode.enclosureUrl)) {
        continue;
      }
      candidates.add(episode);
    }
    if (candidates.isEmpty) return;

    final downloadedUrls = await _dbHelper.getDownloadedUrls([
      for (final e in candidates) e.enclosureUrl,
    ]);
    final createdDirs = <String>{};
    final newlySaved = <String, String>{};
    Directory? cachedDir;
    var addedAny = false;

    for (final episode in candidates) {
      if (downloadedUrls.contains(episode.enclosureUrl)) continue;

      final dir = cachedDir ??= await _getDownloadDirectory();
      final localPath = path.join(
        dir.path,
        sanitizeDownloadPathSegment(episode.feedTitle),
      );
      if (createdDirs.add(localPath)) {
        final saveDir = Directory(localPath);
        if (!await saveDir.exists()) {
          await saveDir.create();
        }
      }
      final datePlus = DateTime.now().microsecondsSinceEpoch.toString();
      final fileName = buildDownloadFileName(
        episode.title,
        episode.enclosureUrl,
        datePlus,
      );
      final taskId = await FlutterDownloader.enqueue(
        fileName: fileName,
        url: episode.enclosureUrl,
        savedDir: localPath,
        showNotification: showNotification,
        openFileFromNotification: false,
      );
      if (taskId == null) continue;
      queuedUrls.add(episode.enclosureUrl);
      _episodeTasks.add(EpisodeTask(episode, taskId));
      newlySaved[episode.enclosureUrl] = taskId;
      addedAny = true;
    }

    if (newlySaved.isNotEmpty) {
      await _dbHelper.saveDownloadedBatch(newlySaved);
    }
    if (addedAny) {
      notifyListeners();
    }
  });

  Future<void> pauseTask(EpisodeBrief? episode) => _serialize(() async {
    var task = episodeToTask(episode);
    if (task.taskId == '') return;
    if (task.progress! > 0) {
      await FlutterDownloader.pause(taskId: task.taskId!);
    }
    notifyListeners();
  });

  Future<void> resumeTask(EpisodeBrief episode) => _serialize(() async {
    var task = episodeToTask(episode);
    if (task.taskId == '') return;
    var newTaskId = await FlutterDownloader.resume(taskId: task.taskId!);
    if (newTaskId == null) return;
    await FlutterDownloader.remove(taskId: task.taskId!);
    var index = _episodeTasks.indexOf(task);
    if (index >= 0) {
      _episodeTasks[index] = task.copyWith(taskId: newTaskId);
    }
    notifyListeners();
    await _dbHelper.saveDownloaded(episode.enclosureUrl, newTaskId);
  });

  Future<void> retryTask(EpisodeBrief episode) => _serialize(() async {
    var task = episodeToTask(episode);
    if (task.taskId == '') return;
    var newTaskId = await FlutterDownloader.retry(taskId: task.taskId!);
    if (newTaskId == null) return;
    await FlutterDownloader.remove(taskId: task.taskId!);
    var index = _episodeTasks.indexOf(task);
    if (index >= 0) {
      _episodeTasks[index] = task.copyWith(taskId: newTaskId);
    }
    notifyListeners();
    await _dbHelper.saveDownloaded(episode.enclosureUrl, newTaskId);
  });

  Future removeTask(EpisodeBrief episode) async {
    var task = episodeToTask(episode);
    await FlutterDownloader.remove(
      taskId: task.taskId!,
      shouldDeleteContent: false,
    );
  }

  Future<void> delTask(EpisodeBrief episode) => _serialize(() async {
    final tasks = await FlutterDownloader.loadTasks();
    if (tasks == null) throw StateError('Could not load download tasks');
    final matching = tasks.where((task) => task.url == episode.enclosureUrl);
    final files = <String>{};
    final stored = await _dbHelper.getRssItemWithUrl(episode.enclosureUrl);
    final mediaUri = tryParseMediaUri(stored?.mediaId);
    if (mediaUri != null && mediaUri.scheme == 'file') {
      files.add(File.fromUri(mediaUri).path);
    }
    for (final task in matching) {
      if (task.filename != null) {
        files.add(path.join(task.savedDir, task.filename));
      }
      await FlutterDownloader.remove(
        taskId: task.taskId,
        shouldDeleteContent: true,
      );
    }
    // The plugin swallows platform errors. Check its database before reporting
    // success, and remove any file it failed to delete from app storage.
    final remaining = await FlutterDownloader.loadTasks();
    if (remaining == null ||
        remaining.any((task) => task.url == episode.enclosureUrl)) {
      throw StateError('Could not remove download tasks');
    }
    for (final filePath in files) {
      final file = File(filePath);
      if (await file.exists()) await file.delete();
    }
    await _dbHelper.delDownloaded(episode.enclosureUrl);
    _removeTask(episode);
  });

  void _removeTask(EpisodeBrief? episode) {
    _episodeTasks.removeWhere(
      (element) => element.episode?.enclosureUrl == episode?.enclosureUrl,
    );
    notifyListeners();
  }

  Future<void> _autoDelete() async {
    developer.log('Start auto delete outdated episodes');
    final autoDeleteStorage = KeyValueStorage(autoDeleteKey);
    final deletePlayedStorage = KeyValueStorage(deleteAfterPlayedKey);
    final autoDelete = await autoDeleteStorage.getInt();
    final deletePlayed = await deletePlayedStorage.getBool(defaultValue: false);
    if (autoDelete == 0) {
      await autoDeleteStorage.saveInt(30);
    } else if (autoDelete > 0) {
      var deadline = DateTime.now()
          .subtract(Duration(days: autoDelete))
          .millisecondsSinceEpoch;
      var episodes = await _dbHelper.getOutdatedEpisode(
        deadline,
        deletePlayed: deletePlayed,
      );
      if (episodes.isNotEmpty) {
        for (var episode in episodes) {
          await delTask(episode);
        }
      }
      final tasks = await FlutterDownloader.loadTasksWithRawQuery(
        query:
            'SELECT * FROM task WHERE time_created < $deadline AND status = 3',
      );
      for (var task in tasks ?? []) {
        await FlutterDownloader.remove(
          taskId: task.taskId,
          shouldDeleteContent: true,
        );
      }
    }
  }
}
