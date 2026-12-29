import 'dart:async';
import 'dart:math' as math;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';

import '../local_storage/key_value_storage.dart';
import '../state/audio_state.dart';
import '../state/download_state.dart';
import '../type/episode_task.dart';
import '../type/episodebrief.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';
import '../widgets/general_dialog.dart';

class DownloadButton extends StatefulWidget {
  final EpisodeBrief? episode;
  const DownloadButton({this.episode, super.key});
  @override
  _DownloadButtonState createState() => _DownloadButtonState();
}

class _DownloadButtonState extends State<DownloadButton> {
  String? _syncedCompleteUrl;

  Future<void> _requestDownload(EpisodeBrief? episode) async {
    if (episode == null) return;
    final downloadUsingData = await KeyValueStorage(downloadUsingDataKey)
        .getBool(defaultValue: true, reverse: true);
    final result = await Connectivity().checkConnectivity();
    final usingData = result.contains(ConnectivityResult.mobile);
    var dataConfirm = true;
    if (downloadUsingData && usingData) {
      if (!mounted) return;
      dataConfirm = await _useDataConfirm();
    }
    if (!mounted) return;
    if (dataConfirm) {
      Provider.of<DownloadState>(context, listen: false).startTask(episode);
    }
  }

  Future<void> _deleteDownload(EpisodeBrief episode) async {
    try {
      await Provider.of<DownloadState>(context, listen: false).delTask(episode);
      if (!mounted) return;
      Fluttertoast.showToast(
        msg: context.s.downloadRemovedToast,
        gravity: ToastGravity.BOTTOM,
      );
    } catch (_) {
      if (!mounted) return;
      Fluttertoast.showToast(
        msg: '${context.s.delete}: ${context.s.statusFail}',
        gravity: ToastGravity.BOTTOM,
      );
    }
  }

  Future<void> _pauseDownload(EpisodeBrief? episode) async {
    Provider.of<DownloadState>(context, listen: false).pauseTask(episode);
  }

  Future<void> _resumeDownload(EpisodeBrief episode) async {
    Provider.of<DownloadState>(context, listen: false).resumeTask(episode);
  }

  Future<void> _retryDownload(EpisodeBrief episode) async {
    Provider.of<DownloadState>(context, listen: false).retryTask(episode);
  }

  Future<bool> _useDataConfirm() async {
    var ifUseData = false;
    final s = context.s;
    await generalDialog(
      context,
      title: Text(s.cellularConfirm),
      content: Text(s.cellularConfirmDes),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            s.cancel,
            style: TextStyle(color: context.onSurfaceVariant),
          ),
        ),
        TextButton(
          onPressed: () {
            ifUseData = true;
            Navigator.of(context).pop();
          },
          child: Text(
            s.confirm,
            style: TextStyle(color: context.accentColor),
          ),
        ),
      ],
    );
    return ifUseData;
  }

  Widget _buttonOnMenu({
    required Widget child,
    required String tooltip,
    VoidCallback? onTap,
  }) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(height: 48.0, width: 48.0, child: Center(child: child)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Selector<
      DownloadState,
      ({DownloadTaskStatus? status, int? progress, String? taskId})
    >(
      selector: (_, downloader) {
        final task = downloader.episodeToTask(widget.episode);
        return (
          status: task.status,
          progress: task.progress,
          taskId: task.taskId,
        );
      },
      builder: (context, _, _) {
        final task = Provider.of<DownloadState>(
          context,
          listen: false,
        ).episodeToTask(widget.episode);
        if (task.status == DownloadTaskStatus.complete) {
          final url = task.episode?.enclosureUrl;
          if (url != null && _syncedCompleteUrl != url) {
            _syncedCompleteUrl = url;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              Provider.of<AudioPlayerNotifier>(
                context,
                listen: false,
              ).updateMediaItem(task.episode!);
            });
          }
        } else {
          _syncedCompleteUrl = null;
        }
        final isRunning = task.status == DownloadTaskStatus.running;
        final progressValue = math.max<int>(task.progress ?? 0, 0);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            _downloadButton(task, context),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: isRunning
                  ? Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Container(
                        decoration: BoxDecoration(
                          color: context.accentColor,
                          borderRadius: BorderRadius.circular(12.0),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        child: Text(
                          '$progressValue%',
                          style: TextStyle(
                            color: context.onPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }

  Widget _downloadButton(EpisodeTask task, BuildContext context) {
    final s = context.s;
    final progress = math.max<int>(task.progress ?? 0, 0);
    switch (task.status) {
      case DownloadTaskStatus.enqueued:
        return _buttonOnMenu(
          tooltip: s.cancel,
          onTap: task.episode != null
              ? () => _deleteDownload(task.episode!)
              : null,
          child: SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: context.accentColor,
            ),
          ),
        );
      case DownloadTaskStatus.running:
        return _buttonOnMenu(
          tooltip: s.pause,
          onTap: () {
            if (progress > 0) _pauseDownload(task.episode);
          },
          child: TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 1000),
            tween: Tween<double>(begin: 0.0, end: 1.0),
            builder: (context, fraction, child) => SizedBox(
              height: 20,
              width: 20,
              child: CustomPaint(
                painter: DownloadPainter(
                  color: context.accentColor,
                  fraction: fraction,
                  progressColor: context.accentColor,
                  progress: progress / 100,
                ),
              ),
            ),
          ),
        );
      case DownloadTaskStatus.paused:
        return _buttonOnMenu(
          tooltip: s.download,
          onTap: () {
            _resumeDownload(task.episode!);
          },
          child: TweenAnimationBuilder<double>(
            duration: const Duration(milliseconds: 500),
            tween: Tween<double>(begin: 0.0, end: 1.0),
            builder: (context, fraction, child) => SizedBox(
              height: 20,
              width: 20,
              child: CustomPaint(
                painter: DownloadPainter(
                  color: context.accentColor,
                  fraction: 1,
                  progressColor: context.accentColor,
                  progress: progress / 100,
                  pauseProgress: fraction,
                ),
              ),
            ),
          ),
        );
      case DownloadTaskStatus.complete:
        return _buttonOnMenu(
          tooltip: s.delete,
          onTap: () {
            _deleteDownload(task.episode!);
          },
          child: SizedBox(
            height: 20,
            width: 20,
            child: CustomPaint(
              painter: DownloadPainter(
                color: context.accentColor,
                fraction: 1,
                progressColor: context.accentColor,
                progress: 1,
              ),
            ),
          ),
        );
      case DownloadTaskStatus.failed:
        return _buttonOnMenu(
          tooltip: s.download,
          onTap: () => _retryDownload(task.episode!),
          child: Icon(Icons.refresh_rounded, color: context.error, size: 20),
        );
      case DownloadTaskStatus.canceled:
      case DownloadTaskStatus.undefined:
      default:
        return _buttonOnMenu(
          tooltip: s.download,
          onTap: () => _requestDownload(task.episode),
          child: SizedBox(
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
        );
    }
  }
}
