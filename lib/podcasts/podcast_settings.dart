import 'dart:developer' as developer;
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:line_icons/line_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:webfeed/webfeed.dart';

import '../local_storage/sqflite_localpodcast.dart';
import '../state/podcast_group.dart';
import '../type/media_cache.dart';
import '../type/play_histroy.dart';
import '../type/podcastlocal.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';
import '../widgets/duraiton_picker.dart';

enum MarkStatus { start, complete, none }

enum RefreshCoverStatus { start, complete, error, none }

Uint8List? _resizeCoverToPng(Uint8List bytes) {
  final image = img.decodeImage(bytes);
  if (image == null) return null;
  final thumbnail = img.copyResize(image, width: 300);
  return Uint8List.fromList(img.encodePng(thumbnail));
}

class PodcastSetting extends StatefulWidget {
  const PodcastSetting({this.podcastLocal, super.key});
  final PodcastLocal? podcastLocal;

  @override
  _PodcastSettingState createState() => _PodcastSettingState();
}

class _PodcastSettingState extends State<PodcastSetting> {
  final _dbHelper = DBHelper();
  MarkStatus _markStatus = MarkStatus.none;
  RefreshCoverStatus _coverStatus = RefreshCoverStatus.none;
  int _secondsStart = 0;
  bool _markConfirm = false;
  bool _removeConfirm = false;
  bool _showStartTimePicker = false;
  late Future<bool> _autoDownloadFuture;
  late Future<bool> _neverUpdateFuture;
  late Future<bool> _hideNewMarkFuture;
  late Future<int?> _skipSecondStartFuture;

  @override
  void initState() {
    super.initState();
    final id = widget.podcastLocal!.id;
    _autoDownloadFuture = _getAutoDownload(id);
    _neverUpdateFuture = _getNeverUpdate(id);
    _hideNewMarkFuture = _getHideNewMark(id);
    _skipSecondStartFuture = _getSkipSecondStart(id);
  }

  Widget _confirmStrip({
    required VoidCallback onCancel,
    required VoidCallback onConfirm,
    required Color confirmColor,
  }) {
    final s = context.s;
    return Container(
      width: double.infinity,
      color: context.surfaceContainerHigh,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          TextButton(
            onPressed: onCancel,
            child: Text(
              s.cancel,
              style: TextStyle(color: context.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: onConfirm,
            child: Text(
              s.confirm,
              style: TextStyle(
                color: confirmColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final groupList = context.read<GroupList>();
    final textStyle = context.textTheme.bodyMedium!;
    return Column(
      mainAxisAlignment: MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        FutureBuilder<bool>(
          future: _autoDownloadFuture,
          initialData: false,
          builder: (context, snapshot) {
            final value = snapshot.data ?? false;
            return ListTile(
              onTap: () => _setAutoDownload(!value),
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              leading: SizedBox(
                height: 20,
                width: 20,
                child: CustomPaint(
                  painter: DownloadPainter(
                    color: context.onSurfaceVariant,
                    fraction: 0,
                    progressColor: context.accentColor,
                  ),
                ),
              ),
              title: Text(
                s.autoDownload,
                style: textStyle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Switch(value: value, onChanged: _setAutoDownload),
            );
          },
        ),
        FutureBuilder<bool>(
          future: _neverUpdateFuture,
          initialData: false,
          builder: (context, snapshot) {
            final value = snapshot.data ?? false;
            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              onTap: () => _setNeverUpdate(!value),
              leading: Icon(
                Icons.lock_outlined,
                size: 20,
                color: context.onSurfaceVariant,
              ),
              title: Text(
                s.neverAutoUpdate,
                style: textStyle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Switch(value: value, onChanged: _setNeverUpdate),
            );
          },
        ),
        FutureBuilder<bool>(
          future: _hideNewMarkFuture,
          initialData: false,
          builder: (context, snapshot) {
            final value = snapshot.data ?? false;
            return ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              onTap: () => _setHideNewMark(!value),
              leading: Icon(
                LineIcons.eraser,
                size: 20,
                color: context.onSurfaceVariant,
              ),
              title: Text(
                'Always hide new mark',
                style: textStyle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Switch(value: value, onChanged: _setHideNewMark),
            );
          },
        ),
        FutureBuilder<int?>(
          future: _skipSecondStartFuture,
          initialData: 0,
          builder: (context, snapshot) {
            final currentSeconds = snapshot.data ?? 0;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  onTap: () {
                    setState(() {
                      _removeConfirm = false;
                      _markConfirm = false;
                      _showStartTimePicker = !_showStartTimePicker;
                      if (_showStartTimePicker) {
                        _secondsStart = currentSeconds;
                      }
                    });
                  },
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                  leading: Icon(
                    Icons.fast_forward_outlined,
                    size: 20,
                    color: context.onSurfaceVariant,
                  ),
                  title: Text(
                    s.skipSecondsAtStart,
                    style: textStyle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      currentSeconds.toTime,
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: currentSeconds > 0
                            ? context.accentColor
                            : context.onSurfaceVariant,
                        fontWeight: currentSeconds > 0
                            ? FontWeight.w600
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
                if (_showStartTimePicker)
                  _TimePicker(
                    initialDuration: Duration(seconds: _secondsStart),
                    onCancel: () {
                      setState(() => _showStartTimePicker = false);
                    },
                    onConfirm: () async {
                      await _saveSkipSecondsStart(_secondsStart);
                      if (mounted) {
                        setState(() => _showStartTimePicker = false);
                      }
                    },
                    onChange: (value) => _secondsStart = value.inSeconds,
                  ),
              ],
            );
          },
        ),
        ListTile(
          onTap: () {
            if (_coverStatus != RefreshCoverStatus.start) {
              _refreshArtWork();
            }
          },
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          leading: Icon(
            Icons.refresh_rounded,
            size: 20,
            color: context.onSurfaceVariant,
          ),
          title: Text(
            s.refreshArtwork,
            style: textStyle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: SizedBox(
              height: 20,
              width: 20,
              child: Center(child: _getRefreshStatusIcon(_coverStatus)),
            ),
          ),
        ),
        Divider(
          height: 1,
          thickness: 1,
          color: context.outlineVariant.withValues(alpha: 0.4),
        ),
        ListTile(
          onTap: () {
            setState(() {
              _removeConfirm = false;
              _showStartTimePicker = false;
              _markConfirm = !_markConfirm;
            });
          },
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          leading: SizedBox(
            height: 20,
            width: 20,
            child: CustomPaint(
              painter: ListenedAllPainter(context.accentColor, stroke: 2),
            ),
          ),
          title: Text(
            s.menuMarkAllListened,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textStyle.copyWith(
              color: context.accentColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          trailing: Padding(
            padding: const EdgeInsets.only(right: 4),
            child: SizedBox(
              height: 20,
              width: 20,
              child: Center(
                child: _markStatus == MarkStatus.none
                    ? const SizedBox.shrink()
                    : _markStatus == MarkStatus.start
                    ? const CircularProgressIndicator(strokeWidth: 2)
                    : Icon(Icons.done, size: 20, color: context.accentColor),
              ),
            ),
          ),
        ),
        if (_markConfirm)
          _confirmStrip(
            onCancel: () => setState(() => _markConfirm = false),
            onConfirm: () {
              if (_markStatus != MarkStatus.start) {
                _markListened(widget.podcastLocal!.id);
              }
              setState(() => _markConfirm = false);
            },
            confirmColor: context.accentColor,
          ),
        ListTile(
          onTap: () {
            setState(() {
              _markConfirm = false;
              _showStartTimePicker = false;
              _removeConfirm = !_removeConfirm;
            });
          },
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          leading: Icon(Icons.delete_outlined, color: context.error, size: 20),
          title: Text(
            s.remove,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: textStyle.copyWith(
              color: context.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (_removeConfirm)
          _confirmStrip(
            onCancel: () => setState(() => _removeConfirm = false),
            onConfirm: () async {
              final navigator = Navigator.of(context);
              await groupList.removePodcast(widget.podcastLocal!);
              if (mounted) {
                navigator.pop();
              }
            },
            confirmColor: context.error,
          ),
      ],
    );
  }

  Future<void> _setAutoDownload(bool boo) async {
    await _dbHelper.saveAutoDownload(widget.podcastLocal!.id, boo: boo);
    if (mounted) {
      setState(() {
        _autoDownloadFuture = _getAutoDownload(widget.podcastLocal!.id);
      });
    }
  }

  Future<void> _setNeverUpdate(bool boo) async {
    await _dbHelper.saveNeverUpdate(widget.podcastLocal!.id, boo: boo);
    if (mounted) {
      setState(() {
        _neverUpdateFuture = _getNeverUpdate(widget.podcastLocal!.id);
      });
    }
  }

  Future<void> _setHideNewMark(bool boo) async {
    await _dbHelper.saveHideNewMark(widget.podcastLocal!.id, boo: boo);
    if (mounted) {
      setState(() {
        _hideNewMarkFuture = _getHideNewMark(widget.podcastLocal!.id);
      });
    }
  }

  Future<void> _saveSkipSecondsStart(int seconds) async {
    await _dbHelper.saveSkipSecondsStart(widget.podcastLocal!.id, seconds);
    _skipSecondStartFuture = _getSkipSecondStart(widget.podcastLocal!.id);
  }

  Future<bool> _getAutoDownload(String? id) async {
    return _dbHelper.getAutoDownload(id);
  }

  Future<bool> _getNeverUpdate(String? id) async {
    return _dbHelper.getNeverUpdate(id);
  }

  Future<bool> _getHideNewMark(String? id) async {
    return _dbHelper.getHideNewMark(id);
  }

  Future<int?> _getSkipSecondStart(String? id) async {
    return _dbHelper.getSkipSecondsStart(id);
  }

  Future<void> _markListened(String? podcastId) async {
    setState(() {
      _markStatus = MarkStatus.start;
    });
    final episodes = await _dbHelper.getRssItem(
      podcastId,
      -1,
      reverse: true,
      hideListened: true,
    );
    await _dbHelper.saveHistoriesBatch([
      for (final episode in episodes)
        PlayHistory(episode.title, episode.enclosureUrl, 0, 1),
    ]);
    if (mounted) {
      setState(() {
        _markStatus = MarkStatus.complete;
      });
    }
  }

  Future<void> _refreshArtWork() async {
    setState(() => _coverStatus = RefreshCoverStatus.start);
    final options = BaseOptions(
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 90),
    );
    final dir = await getApplicationDocumentsDirectory();
    final filePath = "${dir.path}/${widget.podcastLocal!.id}.png";
    final dio = Dio(options);
    String? imageUrl;

    try {
      final response = await dio.get(widget.podcastLocal!.rssUrl);
      try {
        final p = RssFeed.parse(response.data);
        imageUrl = p.itunes?.image?.href ?? p.image?.url;
      } catch (e) {
        developer.log(e.toString());
        if (mounted) setState(() => _coverStatus = RefreshCoverStatus.error);
      }
    } catch (e) {
      developer.log(e.toString());
      if (mounted) setState(() => _coverStatus = RefreshCoverStatus.error);
    }
    if (imageUrl != null && imageUrl.contains('http')) {
      try {
        final imageResponse = await dio.get<List<int>>(
          imageUrl,
          options: Options(responseType: ResponseType.bytes),
        );
        final pngBytes = await compute(
          _resizeCoverToPng,
          Uint8List.fromList(imageResponse.data!),
        );
        if (pngBytes == null) {
          if (mounted) setState(() => _coverStatus = RefreshCoverStatus.error);
          return;
        }
        final file = File(filePath);
        await file.writeAsBytes(pngBytes);
        await FileImage(file).evict();
        invalidateLocalFileExistsCache(filePath);
        await _dbHelper.updatePodcastImage(
          id: widget.podcastLocal!.id,
          filePath: filePath,
        );
        if (mounted) {
          setState(() => _coverStatus = RefreshCoverStatus.complete);
        }
      } catch (e) {
        developer.log(e.toString());
        if (mounted) setState(() => _coverStatus = RefreshCoverStatus.error);
      }
    } else if (_coverStatus == RefreshCoverStatus.start && mounted) {
      setState(() => _coverStatus = RefreshCoverStatus.complete);
    }
  }

  Widget _getRefreshStatusIcon(RefreshCoverStatus status) {
    switch (status) {
      case RefreshCoverStatus.none:
        return const SizedBox.shrink();
      case RefreshCoverStatus.start:
        return const CircularProgressIndicator(strokeWidth: 2);
      case RefreshCoverStatus.complete:
        return Icon(Icons.done, size: 20, color: context.accentColor);
      case RefreshCoverStatus.error:
        return Icon(Icons.refresh, size: 20, color: context.error);
    }
  }
}

class _TimePicker extends StatelessWidget {
  const _TimePicker({
    this.initialDuration = Duration.zero,
    this.onConfirm,
    this.onCancel,
    this.onChange,
  });
  final Duration initialDuration;
  final VoidCallback? onConfirm;
  final VoidCallback? onCancel;
  final ValueChanged<Duration>? onChange;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Container(
      color: context.surfaceContainerHigh,
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Column(
        children: [
          DurationPicker(duration: initialDuration, onChange: onChange),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              TextButton(
                onPressed: onCancel,
                child: Text(
                  s.cancel,
                  style: TextStyle(color: context.onSurfaceVariant),
                ),
              ),
              TextButton(
                onPressed: onConfirm,
                child: Text(
                  s.confirm,
                  style: TextStyle(
                    color: context.accentColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
