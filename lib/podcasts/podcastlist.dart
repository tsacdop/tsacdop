import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:tsacdop/class/settingstate.dart';

import '../local_storage/sqflite_localpodcast.dart';
import '../type/podcastlocal.dart';
import '../util/extension_helper.dart';
import '../util/pageroute.dart';
import '../widgets/custom_widget.dart';
import '../widgets/general_dialog.dart';
import '../widgets/image_cache_helper.dart';
import 'podcast_detail.dart';
import 'podcast_manage.dart';
import 'podcast_settings.dart';

class PodcastList extends StatefulWidget {
  const PodcastList({super.key});

  @override
  _PodcastListState createState() => _PodcastListState();
}

class _PodcastListState extends State<PodcastList> {
  final _dbHelper = DBHelper();
  late Future<List<PodcastLocal>> _podcastsFuture;

  @override
  void initState() {
    super.initState();
    _podcastsFuture = _getPodcastLocal();
  }

  Future<List<PodcastLocal>> _getPodcastLocal() async {
    return _dbHelper.getPodcastLocalAll();
  }

  void _reloadPodcasts() {
    if (mounted) {
      setState(() {
        _podcastsFuture = _getPodcastLocal();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = context.width;
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          backgroundColor: context.background,
          scrolledUnderElevation: 0,
          title: Text(context.s.podcast(2)),
          leading: const CustomBackButton(),
          actions: [
            Selector<SettingState, bool?>(
              selector: (_, setting) => setting.openAllPodcastDefalt,
              builder: (_, data, _) {
                if (!(data ?? false)) return const SizedBox.shrink();
                return IconButton(
                  tooltip: context.s.groups(2),
                  icon: const Icon(Icons.all_out),
                  onPressed: () => Navigator.push(
                    context,
                    ScaleRoute(page: const PodcastManage()),
                  ).then((_) => _reloadPodcasts()),
                );
              },
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: ColoredBox(
            color: context.background,
            child: FutureBuilder<List<PodcastLocal>>(
              future: _podcastsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(
                    child: SizedBox(
                      height: 24,
                      width: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  );
                }
                final podcasts = snapshot.data ?? const <PodcastLocal>[];
                if (podcasts.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.podcasts_rounded,
                            size: 48,
                            color: context.onSurfaceVariant.withValues(
                              alpha: 0.45,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            context.s.noPodcastGroup,
                            textAlign: TextAlign.center,
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: context.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return CustomScrollView(
                  slivers: <Widget>[
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        12,
                        12,
                        12,
                        16 + bottomPadding,
                      ),
                      sliver: SliverGrid(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              childAspectRatio: 0.76,
                              crossAxisCount: 3,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final podcast = podcasts[index];
                          return Material(
                            color: context.primaryColor,
                            borderRadius: BorderRadius.circular(14),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                Navigator.push(
                                  context,
                                  SlideLeftRoute(
                                    page: PodcastDetail(podcastLocal: podcast),
                                  ),
                                ).then((_) => _reloadPodcasts());
                              },
                              onLongPress: () {
                                generalSheet(
                                  context,
                                  title: podcast.title,
                                  child: PodcastSetting(podcastLocal: podcast),
                                ).then((_) => _reloadPodcasts());
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    AspectRatio(
                                      aspectRatio: 1,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: Image(
                                          image: resizedPodcastAvatar(
                                            podcast,
                                            width / 3,
                                            context,
                                          ),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => ColoredBox(
                                            color: context.surfaceContainerHigh,
                                            child: Icon(
                                              Icons.podcasts_rounded,
                                              size: 32,
                                              color: context.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Expanded(
                                      child: Text(
                                        podcast.title ?? '',
                                        textAlign: TextAlign.center,
                                        style: context.textTheme.labelMedium
                                            ?.copyWith(
                                              fontSize: 12.5,
                                              height: 1.25,
                                              color: context.onSurface,
                                            ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }, childCount: podcasts.length),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
