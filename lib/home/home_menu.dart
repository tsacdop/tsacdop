import 'dart:async';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';

import '../local_storage/key_value_storage.dart';
import '../service/opml_build.dart';
import '../settings/settting.dart';
import '../state/podcast_group.dart';
import '../state/refresh_podcast.dart';
import '../util/extension_helper.dart';
import 'about.dart';

class PopupMenu extends StatefulWidget {
  const PopupMenu({super.key});

  @override
  _PopupMenuState createState() => _PopupMenuState();
}

class _PopupMenuState extends State<PopupMenu> {
  @override
  Widget build(BuildContext context) {
    var refreshWorker = Provider.of<RefreshWorker>(context, listen: false);
    final s = context.s;
    return Material(
      color: Colors.transparent,
      child: PopupMenuButton<int>(
        icon: const Icon(Icons.more_vert),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        elevation: 2,
        tooltip: s.menu,
        color: context.surfaceContainerHigh,
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Icon(
                  LineIcons.alternateRedo,
                  size: 20,
                  color: context.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        s.homeToprightMenuRefreshAll,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      FutureBuilder<String>(
                        future: _getRefreshDate(context),
                        builder: (_, snapshot) {
                          if (snapshot.hasData) {
                            return Text(
                              snapshot.data!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            );
                          }
                          return const SizedBox.shrink();
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: 2,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  LineIcons.paperclip,
                  size: 20,
                  color: context.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    s.homeToprightMenuImportOMPL,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: 4,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  LineIcons.cog,
                  size: 20,
                  color: context.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    s.settings,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem(
            value: 5,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  LineIcons.infoCircle,
                  size: 20,
                  color: context.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    s.homeToprightMenuAbout,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
        onSelected: (value) {
          if (value == 5) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => AboutApp()),
            );
          } else if (value == 2) {
            _getFilePath();
          } else if (value == 1) {
            refreshWorker.start([]);
          } else if (value == 4) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => Settings()),
            );
          }
        },
      ),
    );
  }

  Future<String> _getRefreshDate(BuildContext context) async {
    int? refreshDate;
    final refreshstorage = KeyValueStorage('refreshdate');
    final i = await refreshstorage.getInt();
    if (i == 0) {
      final refreshstorage = KeyValueStorage('refreshdate');
      await refreshstorage.saveInt(DateTime.now().millisecondsSinceEpoch);
      refreshDate = DateTime.now().millisecondsSinceEpoch;
    } else {
      refreshDate = i;
    }
    return refreshDate.toDate(context);
  }

  void _saveOmpl(String path) async {
    final subscribeWorker = Provider.of<GroupList>(context, listen: false);
    final rssExp = RegExp(r'^(https?):\/\/(.*)');
    final s = context.s;
    final file = File(path);
    try {
      final opml = file.readAsStringSync();
      final data = PodcastsBackup.parseOPML(opml);
      for (final entry in data.entries) {
        var title = entry.key;
        var list = entry.value.reversed;
        for (var rss in list) {
          var rssLink = rssExp.stringMatch(rss.xmlUrl!);
          if (rssLink != null) {
            var item = SubscribeItem(rssLink, rss.text, group: title ?? 'Home');
            await subscribeWorker.setSubscribeItem(item);
            await Future.delayed(Duration(milliseconds: 200));
          }
        }
      }
    } catch (e) {
      developer.log(e.toString(), name: 'OMPL parse error');
      Fluttertoast.showToast(msg: s.toastFileError, gravity: ToastGravity.TOP);
    }
  }

  void _getFilePath() async {
    final s = context.s;
    try {
      final pickedFiles = await FilePicker.pickFiles(type: FileType.any);
      if (pickedFiles.isEmpty) {
        return;
      }
      Fluttertoast.showToast(msg: s.toastReadFile, gravity: ToastGravity.TOP);
      final filePath = pickedFiles.first.path!;
      _saveOmpl(filePath);
    } on PlatformException catch (e) {
      developer.log(e.toString(), name: 'Get OMPL file');
    }
  }
}
