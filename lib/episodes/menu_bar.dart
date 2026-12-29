import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:tsacdop/local_storage/sqflite_localpodcast.dart';
import 'package:tsacdop/type/play_histroy.dart';
import 'package:tuple/tuple.dart';
import 'package:provider/provider.dart';
import 'package:tsacdop/episodes/episode_download.dart';
import 'package:tsacdop/state/audio_state.dart';
import 'package:tsacdop/type/episodebrief.dart';
import 'package:tsacdop/util/extension_helper.dart';
import 'package:tsacdop/widgets/custom_widget.dart';
import 'package:tsacdop/widgets/image_cache_helper.dart';

class MenuBar extends StatefulWidget {
  final EpisodeBrief? episodeItem;
  final String? heroTag;
  final bool? hide;
  const MenuBar({this.episodeItem, this.heroTag, this.hide, super.key});
  @override
  MenuBarState createState() => MenuBarState();
}

class MenuBarState extends State<MenuBar> {
  final _dbHelper = DBHelper();
  late Future<bool> _likedFuture;
  late Future<int> _listenedFuture;

  @override
  void initState() {
    super.initState();
    _likedFuture = _isLiked(widget.episodeItem!);
    _listenedFuture = _isListened(widget.episodeItem!);
  }

  @override
  void didUpdateWidget(covariant MenuBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episodeItem?.enclosureUrl !=
        widget.episodeItem?.enclosureUrl) {
      _likedFuture = _isLiked(widget.episodeItem!);
      _listenedFuture = _isListened(widget.episodeItem!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final s = context.s;
    return Container(
      height: 50.0,
      decoration: BoxDecoration(color: widget.episodeItem!.cardColor(context)),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Hero(
                    tag: widget.episodeItem!.enclosureUrl + widget.heroTag!,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 10.0),
                      child: SizedBox(
                        height: 30.0,
                        width: 30.0,
                        child: widget.hide!
                            ? Center()
                            : CircleAvatar(
                                radius: 15,
                                backgroundImage: resizedEpisodeAvatar(
                                  widget.episodeItem!,
                                  30,
                                  context,
                                ),
                              ),
                      ),
                    ),
                  ),
                  FutureBuilder<bool>(
                    future: _likedFuture,
                    initialData: false,
                    builder: (context, snapshot) {
                      return (!snapshot.data!)
                          ? _buttonOnMenu(
                              child: Icon(
                                Icons.favorite_border,
                                color: Colors.grey[700],
                              ),
                              onTap: () async {
                                await _saveLiked(
                                  widget.episodeItem!.enclosureUrl,
                                );
                                OverlayEntry overlayEntry;
                                overlayEntry = _createOverlayEntry();
                                Overlay.of(context).insert(overlayEntry);
                                await Future.delayed(Duration(seconds: 2));
                                overlayEntry.remove();
                              },
                            )
                          : _buttonOnMenu(
                              child: Icon(Icons.favorite, color: Colors.red),
                              onTap: () =>
                                  _setUnliked(widget.episodeItem!.enclosureUrl),
                            );
                    },
                  ),
                  DownloadButton(episode: widget.episodeItem),
                  Selector<AudioPlayerNotifier, bool>(
                    selector: (_, audio) =>
                        audio.playlists.isNotEmpty &&
                        audio.queue.episodes.contains(widget.episodeItem),
                    builder: (_, inPlaylist, _) {
                      return inPlaylist
                          ? _buttonOnMenu(
                              child: Icon(
                                Icons.playlist_add_check,
                                color: context.accentColor,
                              ),
                              onTap: () {
                                audio.delFromPlaylist(widget.episodeItem!);
                                Fluttertoast.showToast(
                                  msg: s.toastRemovePlaylist,
                                  gravity: ToastGravity.BOTTOM,
                                );
                              },
                            )
                          : _buttonOnMenu(
                              child: Icon(
                                Icons.playlist_add,
                                color: Colors.grey[700],
                              ),
                              onTap: () {
                                audio.addToPlaylist(widget.episodeItem!);
                                Fluttertoast.showToast(
                                  msg: s.toastAddPlaylist,
                                  gravity: ToastGravity.BOTTOM,
                                );
                              },
                            );
                    },
                  ),
                  FutureBuilder<int>(
                    future: _listenedFuture,
                    initialData: 0,
                    builder: (context, snapshot) {
                      return snapshot.data == 0
                          ? _buttonOnMenu(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: CustomPaint(
                                  size: Size(25, 20),
                                  painter: ListenedAllPainter(
                                    Colors.grey[700],
                                    stroke: 2.0,
                                  ),
                                ),
                              ),
                              onTap: () {
                                _markListened(widget.episodeItem!);
                                Fluttertoast.showToast(
                                  msg: s.markListened,
                                  gravity: ToastGravity.BOTTOM,
                                );
                              },
                            )
                          : _buttonOnMenu(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: CustomPaint(
                                  size: Size(25, 20),
                                  painter: ListenedAllPainter(
                                    context.accentColor,
                                    stroke: 2.0,
                                  ),
                                ),
                              ),
                              onTap: () {
                                _markNotListened(
                                  widget.episodeItem!.enclosureUrl,
                                );
                                Fluttertoast.showToast(
                                  msg: s.markNotListened,
                                  gravity: ToastGravity.BOTTOM,
                                );
                              },
                            );
                    },
                  ),
                ],
              ),
            ),
          ),
          Selector<AudioPlayerNotifier, Tuple2<EpisodeBrief?, bool>>(
            selector: (_, audio) => Tuple2(audio.episode, audio.playerRunning),
            builder: (_, data, _) {
              return (widget.episodeItem == data.item1 && data.item2)
                  ? Padding(
                      padding: EdgeInsets.only(right: 30),
                      child: SizedBox(
                        width: 20,
                        height: 15,
                        child: WaveLoader(color: context.accentColor),
                      ),
                    )
                  : Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          audio.episodeLoad(widget.episodeItem);
                        },
                        child: Container(
                          alignment: Alignment.center,
                          height: 50.0,
                          padding: EdgeInsets.symmetric(horizontal: 20.0),
                          child: Row(
                            children: <Widget>[
                              Text(
                                s.play.toUpperCase(),
                                style: TextStyle(
                                  color: context.accentColor,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Icon(
                                Icons.play_arrow,
                                color: context.accentColor,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
            },
          ),
        ],
      ),
    );
  }

  Future<int> _isListened(EpisodeBrief episode) async {
    return _dbHelper.isListened(episode.enclosureUrl);
  }

  Future<void> _saveLiked(String url) async {
    await _dbHelper.setLiked(url);
    if (mounted) {
      setState(() {
        _likedFuture = _isLiked(widget.episodeItem!);
      });
    }
  }

  Future<void> _setUnliked(String url) async {
    await _dbHelper.setUniked(url);
    if (mounted) {
      setState(() {
        _likedFuture = _isLiked(widget.episodeItem!);
      });
    }
  }

  Future<void> _markListened(EpisodeBrief episode) async {
    final history = PlayHistory(episode.title, episode.enclosureUrl, 0, 1);
    await _dbHelper.saveHistory(history);
    if (mounted) {
      setState(() {
        _listenedFuture = _isListened(widget.episodeItem!);
      });
    }
  }

  Future<void> _markNotListened(String url) async {
    await _dbHelper.markNotListened(url);
    if (mounted) {
      setState(() {
        _listenedFuture = _isListened(widget.episodeItem!);
      });
    }
  }

  Future<bool> _isLiked(EpisodeBrief episode) async {
    return _dbHelper.isLiked(episode.enclosureUrl);
  }

  Widget _buttonOnMenu({Widget? child, VoidCallback? onTap}) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 50,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 15.0),
          child: child,
        ),
      ),
    ),
  );

  OverlayEntry _createOverlayEntry() {
    RenderBox renderBox = context.findRenderObject() as RenderBox;
    var offset = renderBox.localToGlobal(Offset.zero);
    return OverlayEntry(
      builder: (constext) => Positioned(
        left: offset.dx + 50,
        top: offset.dy - 60,
        child: SizedBox(
          width: 70,
          height: 100,
          //color: Colors.grey[200],
          child: HeartOpen(width: 50, height: 80),
        ),
      ),
    );
  }
}
