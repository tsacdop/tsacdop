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
  var downloader = Provider.of<DownloadState>(context, listen: false);
  Future<void> delete() async {
    try {
      await downloader.delTask(task.episode!);
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${context.s.delete}: ${context.s.statusFail}')),
      );
    }
  }

  switch (task.status) {
    case DownloadTaskStatus.running:
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            splashRadius: 20,
            icon: Icon(Icons.pause_circle_filled),
            onPressed: () => downloader.pauseTask(task.episode),
          ),
          IconButton(
            splashRadius: 20,
            icon: Icon(Icons.close),
            onPressed: delete,
          ),
        ],
      );
    case DownloadTaskStatus.failed:
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          IconButton(
            splashRadius: 20,
            icon: Icon(Icons.refresh, color: Colors.red),
            onPressed: () => downloader.retryTask(task.episode!),
          ),
          IconButton(
            splashRadius: 20,
            icon: Icon(Icons.close),
            onPressed: delete,
          ),
        ],
      );
    case DownloadTaskStatus.paused:
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            splashRadius: 20,
            icon: Icon(Icons.play_circle_filled),
            onPressed: () => downloader.resumeTask(task.episode!),
          ),
          IconButton(
            splashRadius: 20,
            icon: Icon(Icons.close),
            onPressed: delete,
          ),
        ],
      );
    default:
      return SizedBox(width: 10, height: 10);
  }
}

class _DownloadListState extends State<DownloadList> {
  @override
  Widget build(BuildContext context) {
    return Selector<DownloadState, String>(
      selector: (_, downloader) {
        final active = downloader.episodeTasks
            .where((task) => task.status != DownloadTaskStatus.complete);
        if (active.isEmpty) return '';
        return active
            .map(
              (t) =>
                  '${t.taskId}:${t.status?.index}:${t.progress}',
            )
            .join('|');
      },
      builder: (context, signature, _) {
        if (signature.isEmpty) {
          return SliverToBoxAdapter(child: Center());
        }
        final tasks = context
            .read<DownloadState>()
            .episodeTasks
            .where((task) => task.status != DownloadTaskStatus.complete)
            .toList();
        return tasks.isNotEmpty
            ? SliverPadding(
                padding: EdgeInsets.symmetric(vertical: 5.0),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final task = tasks[index];
                    return ListTile(
                      onTap: () => Navigator.push(
                        context,
                        ScaleRoute(
                          page: EpisodeDetail(
                            episodeItem: task.episode,
                          ),
                        ),
                      ),
                      title: SizedBox(
                        height: 40,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              flex: 5,
                              child: Text(
                                task.episode!.title!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Expanded(
                              flex: 1,
                              child:
                                  task.progress! >= 0 &&
                                      task.status !=
                                          DownloadTaskStatus.failed
                                  ? Container(
                                      width: 40.0,
                                      height: 20.0,
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 2,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.all(
                                          Radius.circular(6),
                                        ),
                                        color: Colors.red,
                                      ),
                                      child: Text(
                                        '${task.progress}%',
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        style: TextStyle(color: Colors.white),
                                      ),
                                    )
                                  : Container(height: 40),
                            ),
                          ],
                        ),
                      ),
                      subtitle: RepaintBoundary(
                        child: SizedBox(
                          height: 2,
                          child: LinearProgressIndicator(
                            value: task.progress! / 100,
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
                    );
                  }, childCount: tasks.length),
                ),
              )
            : SliverToBoxAdapter(child: Center());
      },
    );
  }
}
