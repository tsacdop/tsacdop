import 'dart:async';
import 'dart:io';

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

  @override
  Widget build(BuildContext context) {
    final width = context.width;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          backgroundColor: context.background,
          title: Text(context.s.podcast(2)),
          leading: CustomBackButton(),
          actions: [
            Selector<SettingState, bool?>(
              selector: (_, setting) => setting.openAllPodcastDefalt,
              builder: (_, data, _) {
                if (!data!) return Center();
                return IconButton(
                  splashRadius: 20,
                  icon: Icon(Icons.all_out),
                  onPressed: () => Navigator.push(
                    context,
                    ScaleRoute(page: PodcastManage()),
                  ),
                );
              },
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Container(
            color: context.primaryColor,
            child: FutureBuilder<List<PodcastLocal>>(
              future: _podcastsFuture,
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  final cachePx = cacheDimension(context, width / 4);
                  return CustomScrollView(
                    slivers: <Widget>[
                      SliverPadding(
                        padding: const EdgeInsets.all(10.0),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                childAspectRatio: 0.8,
                                crossAxisCount: 3,
                              ),
                          delegate: SliverChildBuilderDelegate((
                            context,
                            index,
                          ) {
                            return InkWell(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  SlideLeftRoute(
                                    page: PodcastDetail(
                                      podcastLocal: snapshot.data![index],
                                    ),
                                  ),
                                );
                              },
                              onLongPress: () async {
                                generalSheet(
                                  context,
                                  title: snapshot.data![index].title,
                                  child: PodcastSetting(
                                    podcastLocal: snapshot.data![index],
                                  ),
                                ).then((value) {
                                  if (mounted) {
                                    setState(() {
                                      _podcastsFuture = _getPodcastLocal();
                                    });
                                  }
                                });
                              },
                              child: Align(
                                alignment: Alignment.center,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.start,
                                  children: <Widget>[
                                    SizedBox(height: 10.0),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(
                                        width / 8,
                                      ),
                                      child: SizedBox(
                                        height: width / 4,
                                        width: width / 4,
                                        child: Image.file(
                                          File(
                                            "${snapshot.data![index].imagePath}",
                                          ),
                                          cacheWidth: cachePx,
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(4.0),
                                      child: Text(
                                        snapshot.data![index].title!,
                                        textAlign: TextAlign.center,
                                        style: context.textTheme.bodyLarge,
                                        maxLines: 2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }, childCount: snapshot.data!.length),
                        ),
                      ),
                    ],
                  );
                }
                return Center(
                  child: SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
