import 'dart:developer' as developer;

import 'package:dio/dio.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:intl/intl.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';
import 'package:webfeed/webfeed.dart';

import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../state/audio_state.dart';
import '../state/podcast_group.dart';
import '../type/play_histroy.dart';
import '../type/search_api/searchpodcast.dart';
import '../type/sub_history.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';
import '../widgets/general_dialog.dart';

class PlayedHistory extends StatefulWidget {
  const PlayedHistory({super.key, this.dbHelper});

  final DBHelper? dbHelper;

  @override
  State<PlayedHistory> createState() => _PlayedHistoryState();
}

class _PlayedHistoryState extends State<PlayedHistory>
    with SingleTickerProviderStateMixin {
  late final DBHelper _dbHelper = widget.dbHelper ?? DBHelper();
  late final DateFormat _dateTimeFormat = DateFormat.yMd().add_jm();
  late final TabController _controller;
  late Future<List<FlSpot>> _chartFuture;
  late Future<List<PlayHistory>> _playHistoryFuture;
  late Future<List<SubHistory>> _subHistoryFuture;

  bool _loadMore = false;
  int _top = 10;
  static const List<int> _days = [0, 1, 2, 3, 4, 5, 6];

  @override
  void initState() {
    super.initState();
    _controller = TabController(length: 2, vsync: this);
    _chartFuture = _getChartData();
    _playHistoryFuture = _getPlayHistory(_top);
    _subHistoryFuture = _getSubHistory();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _emptyState(BuildContext context, IconData icon, String label) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 48,
                color: context.onSurfaceVariant.withValues(alpha: 0.55),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                textAlign: TextAlign.center,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );

  void _reloadHistory() {
    if (!mounted) return;
    setState(() {
      _top = 10;
      _loadMore = false;
      _chartFuture = _getChartData();
      _playHistoryFuture = _getPlayHistory(_top);
      _subHistoryFuture = _getSubHistory();
    });
  }

  Future<void> _confirmAndClear({
    required String title,
    required Future<void> Function() action,
  }) async {
    final s = context.s;
    final confirmed = await generalDialog(
      context,
      title: Text(title),
      content: Text(s.clearHistoryConfirm),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(
            s.cancel,
            style: TextStyle(color: context.onSurfaceVariant),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(
            s.confirm,
            style: TextStyle(
              color: context.error,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
    if (confirmed != true || !mounted) return;
    await action();
    _reloadHistory();
    Fluttertoast.showToast(
      msg: s.historyCleared,
      gravity: ToastGravity.BOTTOM,
    );
  }

  void _showManageHistorySheet() {
    final s = context.s;
    final audio = context.read<AudioPlayerNotifier>();
    generalSheet(
      context,
      title: s.settingsHistory,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Selector<AudioPlayerNotifier, bool>(
              selector: (_, a) => a.pauseHistory,
              builder: (_, paused, _) => SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                secondary: Icon(
                  paused ? Icons.history_toggle_off_rounded : Icons.history,
                  color: paused
                      ? context.accentColor
                      : context.onSurfaceVariant,
                ),
                title: Text(s.pauseHistory),
                subtitle: Text(s.pauseHistoryDes),
                value: paused,
                onChanged: (value) => audio.setPauseHistory(pause: value),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(
                Icons.headphones_outlined,
                color: context.onSurfaceVariant,
              ),
              title: Text(s.clearPlayHistory),
              onTap: () {
                Navigator.of(context).pop();
                _confirmAndClear(
                  title: s.clearPlayHistory,
                  action: _dbHelper.clearPlayHistory,
                );
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(
                Icons.podcasts_rounded,
                color: context.onSurfaceVariant,
              ),
              title: Text(s.clearSubHistory),
              onTap: () {
                Navigator.of(context).pop();
                _confirmAndClear(
                  title: s.clearSubHistory,
                  action: _dbHelper.clearSubHistory,
                );
              },
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(
                Icons.search_off_rounded,
                color: context.onSurfaceVariant,
              ),
              title: Text(s.clearSearchHistory),
              onTap: () {
                Navigator.of(context).pop();
                _confirmAndClear(
                  title: s.clearSearchHistory,
                  action: () => KeyValueStorage(searchHistoryKey).clearList(),
                );
              },
            ),
            const Divider(height: 1),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(
                Icons.delete_sweep_outlined,
                color: context.error,
              ),
              title: Text(
                s.clearAllHistory,
                style: TextStyle(
                  color: context.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(s.clearAllHistoryDes),
              onTap: () {
                Navigator.of(context).pop();
                _confirmAndClear(
                  title: s.clearAllHistory,
                  action: () async {
                    await _dbHelper.clearAllHistory();
                    await KeyValueStorage(searchHistoryKey).clearList();
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxScrolled) {
            return <Widget>[
              SliverAppBar(
                backgroundColor: context.background,
                surfaceTintColor: Colors.transparent,
                leading: CustomBackButton(),
                actions: [
                  Selector<AudioPlayerNotifier, bool>(
                    selector: (_, a) => a.pauseHistory,
                    builder: (_, paused, _) => paused
                        ? IconButton(
                            tooltip: s.pauseHistory,
                            icon: Icon(
                              Icons.history_toggle_off_rounded,
                              color: context.accentColor,
                            ),
                            onPressed: _showManageHistorySheet,
                          )
                        : const SizedBox.shrink(),
                  ),
                  IconButton(
                    tooltip: s.clearAllHistory,
                    icon: const Icon(Icons.delete_sweep_outlined),
                    onPressed: _showManageHistorySheet,
                  ),
                ],
                elevation: 0,
                scrolledUnderElevation: 0,
                expandedHeight: 260,
                floating: false,
                pinned: true,
                flexibleSpace: LayoutBuilder(
                  builder: (context, constraints) {
                    final collapsed =
                        constraints.biggest.height <
                        kToolbarHeight + MediaQuery.of(context).padding.top + 16;
                    return FlexibleSpaceBar(
                      title: collapsed ? Text(s.settingsHistory) : null,
                      background: Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          MediaQuery.of(context).padding.top + kToolbarHeight + 8,
                          20,
                          16,
                        ),
                        child: FutureBuilder<List<FlSpot>>(
                          future: _chartFuture,
                          builder: (context, snapshot) {
                            return snapshot.hasData
                                ? HistoryChart(snapshot.data)
                                : const SizedBox.shrink();
                          },
                        ),
                      ),
                    );
                  },
                ),
              ),
              SliverPersistentHeader(
                delegate: _SliverAppBarDelegate(
                  TabBar(
                    controller: _controller,
                    indicatorColor: context.accentColor,
                    labelColor: context.onSurface,
                    unselectedLabelColor: context.onSurfaceVariant,
                    dividerHeight: 0,
                    labelStyle: context.textTheme.titleMedium,
                    tabs: <Widget>[
                      Tab(text: s.listen),
                      Tab(text: s.subscribe),
                    ],
                  ),
                  backgroundColor: context.background,
                  dividerColor: context.outlineVariant.withValues(alpha: 0.65),
                ),
                pinned: true,
              ),
            ];
          },
          body: TabBarView(
            controller: _controller,
            children: <Widget>[
              FutureBuilder<List<PlayHistory>>(
                future: _playHistoryFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(
                      child: SizedBox(
                        height: 25,
                        width: 25,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    );
                  }
                  final items = snapshot.data!;
                  if (items.isEmpty) {
                    return _emptyState(
                      context,
                      Icons.history_rounded,
                      s.settingsHistoryDes,
                    );
                  }
                  return NotificationListener<ScrollNotification>(
                    onNotification: (scrollInfo) {
                      if (scrollInfo.metrics.pixels >=
                              scrollInfo.metrics.maxScrollExtent - 100 &&
                          items.length == _top) {
                        if (!_loadMore) {
                          _loadMoreData();
                        }
                      }
                      return false;
                    },
                    child: ListView.separated(
                      padding: EdgeInsets.only(bottom: 16 + bottomInset),
                      itemCount: items.length + (_loadMore ? 1 : 0),
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        if (index == items.length) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          );
                        }
                        final item = items[index];
                        final seekValue = (item.seekValue ?? 0.0).clamp(
                          0.0,
                          1.0,
                        );
                        final seconds = (item.seconds ?? 0).toInt();
                        final badgeLabel = seconds == 0 && seekValue >= 1.0
                            ? s.mark
                            : seconds.toTime;
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 6,
                          ),
                          title: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                item.title ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: context.textTheme.titleSmall,
                              ),
                              if (item.playdate != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  _dateTimeFormat.format(item.playdate!),
                                  style: context.textTheme.bodySmall?.copyWith(
                                    color: context.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  Icons.timelapse_rounded,
                                  size: 16,
                                  color: context.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(2),
                                    child: LinearProgressIndicator(
                                      value: seekValue,
                                      minHeight: 4,
                                      backgroundColor: context.outlineVariant,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        context.accentColor,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.accentColor,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    badgeLabel,
                                    style: context.textTheme.labelSmall
                                        ?.copyWith(
                                          color: context.onPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
              FutureBuilder<List<SubHistory>>(
                future: _subHistoryFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(
                      child: SizedBox(
                        height: 25,
                        width: 25,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    );
                  }
                  final items = snapshot.data!;
                  if (items.isEmpty) {
                    return _emptyState(
                      context,
                      Icons.podcasts_rounded,
                      s.noPodcastGroup,
                    );
                  }
                  return ListView.separated(
                    padding: EdgeInsets.only(bottom: 16 + bottomInset),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      final status = item.status;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 6,
                        ),
                        enabled: status,
                        title: Text(
                          item.title ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.titleSmall?.copyWith(
                            color: status
                                ? context.onSurface
                                : context.onSurfaceVariant,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                _dateTimeFormat.format(item.subDate),
                                style: context.textTheme.bodySmall?.copyWith(
                                  color: context.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              status
                                  ? Text(
                                      s.daysAgo(
                                        DateTime.now()
                                            .difference(item.subDate)
                                            .inDays,
                                      ),
                                      style: context.textTheme.bodySmall,
                                    )
                                  : Text(
                                      s.removedAt(
                                        _dateTimeFormat.format(item.delDate),
                                      ),
                                      style: context.textTheme.bodySmall
                                          ?.copyWith(color: context.error),
                                    ),
                            ],
                          ),
                        ),
                        trailing: !status && item.rssUrl != null
                            ? IconButton(
                                tooltip: s.recoverSubscribe,
                                icon: Icon(
                                  LineIcons.alternativeTrashRestore,
                                  color: context.accentColor,
                                ),
                                onPressed: () =>
                                    _recoverSub(context, item.rssUrl!),
                              )
                            : null,
                      );
                    },
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<List<PlayHistory>> _getPlayHistory(int top) =>
      _dbHelper.getPlayHistory(top);

  Future<void> _loadMoreData() async {
    if (!mounted || _loadMore) return;
    final nextTop = _top + 10;
    setState(() => _loadMore = true);
    final future = _getPlayHistory(nextTop);
    await future;
    if (mounted) {
      setState(() {
        _top = nextTop;
        _playHistoryFuture = future;
        _loadMore = false;
      });
    }
  }

  Future<List<SubHistory>> _getSubHistory() => _dbHelper.getSubHistory();

  Future<List<FlSpot>> _getChartData() async {
    final minsByDay = await _dbHelper.getListenMinsByDays(_days.length);
    return [
      for (var i = 0; i < _days.length; i++)
        FlSpot(_days[i].toDouble(), minsByDay[i]),
    ];
  }

  Future<void> _recoverSub(BuildContext context, String url) async {
    final s = context.s;
    final subscribeWorker = context.read<GroupList>();
    Fluttertoast.showToast(
      msg: s.toastPodcastRecovering,
      gravity: ToastGravity.BOTTOM,
    );
    try {
      final options = BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
      );
      final response = await Dio(options).get(url);
      final p = RssFeed.parse(response.data);
      final podcast = OnlinePodcast(
        rss: url,
        title: p.title,
        publisher: p.author,
        description: p.description,
        image: p.itunes?.image?.href ?? p.image?.url,
      );
      final item = SubscribeItem(
        podcast.rss,
        podcast.title,
        imgUrl: podcast.image,
        group: 'Home',
      );
      subscribeWorker.setSubscribeItem(item);
    } catch (e) {
      developer.log(e.toString(), name: 'Recover podcast error');
      Fluttertoast.showToast(
        msg: s.toastRecoverFailed,
        gravity: ToastGravity.BOTTOM,
      );
    }
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  const _SliverAppBarDelegate(
    this._tabBar, {
    required this.backgroundColor,
    required this.dividerColor,
  });

  final Color backgroundColor;
  final Color dividerColor;
  final TabBar _tabBar;

  @override
  double get minExtent => _tabBar.preferredSize.height + 1;
  @override
  double get maxExtent => _tabBar.preferredSize.height + 1;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(
      color: backgroundColor,
      child: Column(
        children: [
          _tabBar,
          Divider(height: 1, color: dividerColor),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) {
    return backgroundColor != oldDelegate.backgroundColor ||
        dividerColor != oldDelegate.dividerColor ||
        _tabBar != oldDelegate._tabBar;
  }
}

class HistoryChart extends StatelessWidget {
  final List<FlSpot>? stats;
  const HistoryChart(this.stats, {super.key});

  @override
  Widget build(BuildContext context) {
    final spots = stats ?? const <FlSpot>[];
    final maxDataY = spots.fold<double>(0, (m, s) => s.y > m ? s.y : m);
    final maxY = maxDataY <= 60 ? 60.0 : ((maxDataY / 60).ceil() * 60.0);
    final horizontalInterval = maxY <= 120
        ? 60.0
        : ((maxY / 3 / 60).ceil() * 60.0);
    final axisLabelStyle = context.textTheme.labelSmall?.copyWith(
      color: context.onSurfaceVariant,
      fontWeight: FontWeight.w600,
    );

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: maxY,
        backgroundColor: Colors.transparent,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          drawHorizontalLine: true,
          horizontalInterval: horizontalInterval,
          getDrawingHorizontalLine: (_) => FlLine(
            color: context.outlineVariant.withValues(alpha: 0.4),
            strokeWidth: 1,
          ),
        ),
        titlesData: FlTitlesData(
          show: true,
          topTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(showTitles: false),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              reservedSize: 28,
              getTitlesWidget: (value, meta) {
                if (value != value.roundToDouble()) {
                  return const SizedBox.shrink();
                }
                final label = DateFormat.E().format(
                  DateTime.now().subtract(Duration(days: 7 - value.toInt())),
                );
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text(label, style: axisLabelStyle),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: horizontalInterval,
              reservedSize: 34,
              getTitlesWidget: (value, meta) {
                if (value <= 0 || value % 60 != 0) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  space: 6,
                  child: Text('${value ~/ 60}h', style: axisLabelStyle),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => context.surfaceContainerHigh,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (touchedBarSpots) {
              return touchedBarSpots.map((barSpot) {
                return LineTooltipItem(
                  context.s.minsCount(barSpot.y.toInt()),
                  context.textTheme.labelMedium!.copyWith(
                    color: context.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList();
            },
          ),
          getTouchedSpotIndicator: (barData, spotIndexes) {
            return spotIndexes.map((spotIndex) {
              return TouchedSpotIndicatorData(
                FlLine(
                  color: context.accentColor.withValues(alpha: 0.35),
                  strokeWidth: 1.5,
                  dashArray: const [4, 4],
                ),
                FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, barData, index) {
                    return FlDotCirclePainter(
                      radius: 4,
                      color: context.accentColor,
                      strokeWidth: 3,
                      strokeColor: context.surfaceContainerLow,
                    );
                  },
                ),
              );
            }).toList();
          },
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: context.accentColor,
            preventCurveOverShooting: true,
            barWidth: 3,
            isStrokeCapRound: true,
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.2, 0.75, 1.0],
                colors: [
                  context.accentColor.withValues(alpha: 0.45),
                  context.accentColor.withValues(alpha: 0.1),
                  context.accentColor.withValues(alpha: 0),
                ],
              ),
            ),
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, percent, barData, index) {
                return FlDotCirclePainter(
                  radius: 2.5,
                  color: context.surfaceContainerLow,
                  strokeWidth: 2.5,
                  strokeColor: context.accentColor,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
