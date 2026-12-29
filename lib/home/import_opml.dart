import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../state/download_state.dart';
import '../state/podcast_group.dart';
import '../state/refresh_podcast.dart';
import '../util/extension_helper.dart';

class Import extends StatefulWidget {
  const Import({super.key});

  @override
  State<Import> createState() => _ImportState();
}

class _ImportState extends State<Import> {
  RefreshWorker? _refreshWorker;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final worker = Provider.of<RefreshWorker>(context, listen: false);
    if (!identical(worker, _refreshWorker)) {
      _refreshWorker?.removeListener(_onRefreshChanged);
      _refreshWorker = worker;
      _refreshWorker!.addListener(_onRefreshChanged);
    }
  }

  @override
  void dispose() {
    _refreshWorker?.removeListener(_onRefreshChanged);
    super.dispose();
  }

  void _onRefreshChanged() {
    if (!mounted) return;
    final worker = _refreshWorker;
    if (worker != null && worker.complete) {
      final groupList = Provider.of<GroupList>(context, listen: false);
      groupList.updateGroups();
      _autoDownloadNew(context);
    }
  }

  Widget _statusBanner(
    BuildContext context, {
    required String text,
    required IconData icon,
    bool showProgress = false,
    bool isError = false,
    bool isSuccess = false,
  }) {
    final scheme = context.colorScheme;
    final bgColor = isError
        ? scheme.errorContainer
        : isSuccess
        ? scheme.primaryContainer
        : context.surfaceContainerHigh;
    final fgColor = isError
        ? scheme.onErrorContainer
        : isSuccess
        ? scheme.onPrimaryContainer
        : context.onSurface;
    return Material(
      color: bgColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showProgress)
            SizedBox(
              height: 2.0,
              child: LinearProgressIndicator(
                color: context.accentColor,
                backgroundColor: context.surfaceContainerHighest,
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Row(
              children: <Widget>[
                Icon(icon, size: 16, color: fgColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: fgColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _autoDownloadNew(BuildContext context) async {
    final dbHelper = DBHelper();
    final downloader = Provider.of<DownloadState>(context, listen: false);
    final autoDownloadStorage = KeyValueStorage(autoDownloadNetworkKey);
    final autoDownloadNetwork = await autoDownloadStorage.getInt();
    final shouldDownload =
        autoDownloadNetwork == 1 ||
        (await Connectivity().checkConnectivity()).contains(
          ConnectivityResult.wifi,
        );
    if (!shouldDownload) return;
    final episodes = await dbHelper.getNewEpisodes('all');
    // For safety
    if (episodes.length < 100 && episodes.isNotEmpty) {
      await downloader.startTasks(episodes, showNotification: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Selector<GroupList, (SubscribeState, String?)>(
          selector: (_, subscribeWorker) {
            final item = subscribeWorker.currentSubscribeItem;
            return (item.subscribeState, item.title);
          },
          builder: (_, data, _) {
            final (state, title) = data;
            final label = title ?? '';
            final Widget banner;
            switch (state) {
              case SubscribeState.start:
                banner = _statusBanner(
                  context,
                  text: s.notificationSubscribe(label),
                  icon: Icons.rss_feed,
                  showProgress: true,
                );
                break;
              case SubscribeState.subscribe:
                banner = _statusBanner(
                  context,
                  text: s.notificaitonFatch(label),
                  icon: Icons.cloud_download_outlined,
                  showProgress: true,
                );
                break;
              case SubscribeState.fetch:
                banner = _statusBanner(
                  context,
                  text: s.notificationSuccess(label),
                  icon: Icons.check_circle_outline,
                  isSuccess: true,
                );
                break;
              case SubscribeState.exist:
                banner = _statusBanner(
                  context,
                  text: s.notificationSubscribeExisted(label),
                  icon: Icons.info_outline,
                );
                break;
              case SubscribeState.error:
                banner = _statusBanner(
                  context,
                  text: s.notificationNetworkError(label),
                  icon: Icons.error_outline,
                  isError: true,
                );
                break;
              default:
                banner = const SizedBox.shrink();
            }
            return AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              child: banner,
            );
          },
        ),
        Selector<RefreshWorker, (RefreshState, String)>(
          selector: (_, refreshWorker) {
            final item = refreshWorker.currentRefreshItem;
            return (item.refreshState, item.title);
          },
          builder: (context, data, _) {
            final (state, title) = data;
            final Widget banner;
            switch (state) {
              case RefreshState.fetch:
                banner = _statusBanner(
                  context,
                  text: s.notificationUpdate(title),
                  icon: Icons.sync,
                  showProgress: true,
                );
                break;
              case RefreshState.error:
                banner = _statusBanner(
                  context,
                  text: s.notificationUpdateError(title),
                  icon: Icons.error_outline,
                  isError: true,
                );
                break;
              default:
                banner = const SizedBox.shrink();
            }
            return AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              child: banner,
            );
          },
        ),
      ],
    );
  }
}
