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

  Widget importColumn(String text, BuildContext context) {
    return Container(
      color: context.primaryColorDark,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const SizedBox(height: 2.0, child: LinearProgressIndicator()),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            height: 20.0,
            alignment: Alignment.centerLeft,
            child: Text(text),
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
      children: <Widget>[
        Selector<GroupList, (SubscribeState, String?)>(
          selector: (_, subscribeWorker) {
            final item = subscribeWorker.currentSubscribeItem;
            return (item.subscribeState, item.title);
          },
          builder: (_, data, _) {
            final (state, title) = data;
            switch (state) {
              case SubscribeState.start:
                return importColumn(s.notificationSubscribe(title!), context);
              case SubscribeState.subscribe:
                return importColumn(s.notificaitonFatch(title!), context);
              case SubscribeState.fetch:
                return importColumn(s.notificationSuccess(title!), context);
              case SubscribeState.exist:
                return importColumn(
                  s.notificationSubscribeExisted(title!),
                  context,
                );
              case SubscribeState.error:
                return importColumn(
                  s.notificationNetworkError(title!),
                  context,
                );
              default:
                return const SizedBox.shrink();
            }
          },
        ),
        Selector<RefreshWorker, (RefreshState, String)>(
          selector: (_, refreshWorker) {
            final item = refreshWorker.currentRefreshItem;
            return (item.refreshState, item.title);
          },
          builder: (context, data, _) {
            final (state, title) = data;
            switch (state) {
              case RefreshState.fetch:
                return importColumn(s.notificationUpdate(title), context);
              case RefreshState.error:
                return importColumn(s.notificationUpdateError(title), context);
              default:
                return const SizedBox.shrink();
            }
          },
        ),
      ],
    );
  }
}
