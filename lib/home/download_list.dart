import 'package:flutter/material.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:provider/provider.dart';

import '../episodes/episode_detail.dart';
import '../state/download_state.dart';
import '../type/episode_task.dart';
import '../util/pageroute.dart';
import '../util/extension_helper.dart';
import '../widgets/image_cache_helper.dart';

class DownloadList extends StatefulWidget {
  const DownloadList({super.key});

  @override
  _DownloadListState createState() => _DownloadListState();
}

Widget _downloadButton(EpisodeTask task, BuildContext context) {
  final downloader = Provider.of<DownloadState>(context, listen: false);
  final s = context.s;
  Future<void> delete() async {
    try {
      await downloader.delTask(task.episode!);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${s.delete}: ${s.statusFail}')),
      );
    }
  }

  switch (task.status) {
    case DownloadTaskStatus.running:
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: s.pause,
            icon: const Icon(Icons.pause_circle_filled),
            onPressed: () => downloader.pauseTask(task.episode),
          ),
          IconButton(
            tooltip: s.delete,
            icon: const Icon(Icons.close),
            onPressed: delete,
          ),
        ],
      );
    case DownloadTaskStatus.failed:
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            tooltip: s.refresh,
            icon: Icon(Icons.refresh, color: context.error),
            onPressed: () => downloader.retryTask(task.episode!),
          ),
          IconButton(
            tooltip: s.delete,
            icon: const Icon(Icons.close),
            onPressed: delete,
          ),
        ],
      );
    case DownloadTaskStatus.paused:
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: s.play,
            icon: const Icon(Icons.play_circle_filled),
            onPressed: () => downloader.resumeTask(task.episode!),
          ),
          IconButton(
            tooltip: s.delete,
            icon: const Icon(Icons.close),
            onPressed: delete,
          ),
        ],
      );
    case DownloadTaskStatus.enqueued:
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: s.delete,
            icon: const Icon(Icons.close),
            onPressed: delete,
          ),
        ],
      );
    default:
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: s.delete,
            icon: const Icon(Icons.close),
            onPressed: delete,
          ),
        ],
      );
  }
}

class _DownloadListState extends State<DownloadList> {
  @override
  Widget build(BuildContext context) {
    return Selector<DownloadState, String>(
      selector: (_, downloader) {
        final active = downloader.episodeTasks.where(
          (task) => task.status != DownloadTaskStatus.complete,
        );
        if (active.isEmpty) return '';
        return active
            .map((t) => '${t.taskId}:${t.status?.index}:${t.progress}')
            .join('|');
      },
      builder: (context, signature, _) {
        if (signature.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }
        final tasks = context
            .read<DownloadState>()
            .episodeTasks
            .where((task) => task.status != DownloadTaskStatus.complete)
            .toList();
        if (tasks.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox.shrink());
        }
        return SliverPadding(
          padding: const EdgeInsets.symmetric(vertical: 4.0),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              final task = tasks[index];
              final isFailed = task.status == DownloadTaskStatus.failed;
              final isEnqueued = task.status == DownloadTaskStatus.enqueued;
              final progress = task.progress ?? -1;
              final progressValue = !isEnqueued && progress >= 0
                  ? (progress / 100.0).clamp(0.0, 1.0)
                  : null;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Material(
                    color: context.primaryColor,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      onTap: () => Navigator.push(
                        context,
                        ScaleRoute(
                          page: EpisodeDetail(episodeItem: task.episode),
                        ),
                      ),
                      title: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                task.episode!.title!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: context.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            if (isFailed || progress >= 0) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  color: isFailed
                                      ? context.colorScheme.errorContainer
                                      : context.colorScheme.primaryContainer,
                                ),
                                child: Text(
                                  isFailed
                                      ? context.s.statusFail
                                      : '$progress%',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: isFailed
                                        ? context.colorScheme.onErrorContainer
                                        : context
                                              .colorScheme
                                              .onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      subtitle: RepaintBoundary(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: SizedBox(
                            height: 3,
                            child: LinearProgressIndicator(
                              value: isFailed ? 0.0 : progressValue,
                              color: isFailed
                                  ? context.error
                                  : context.accentColor,
                              backgroundColor: context.surfaceContainerHighest,
                            ),
                          ),
                        ),
                      ),
                      leading: CircleAvatar(
                        radius: 20,
                        backgroundImage: resizedEpisodeAvatar(
                          task.episode!,
                          40,
                          context,
                        ),
                      ),
                      trailing: _downloadButton(task, context),
                    ),
                  ),
                  Divider(
                    height: 1,
                    thickness: 0.5,
                    color: context.outlineVariant.withValues(alpha: 0.4),
                  ),
                ],
              );
            }, childCount: tasks.length),
          ),
        );
      },
    );
  }
}
