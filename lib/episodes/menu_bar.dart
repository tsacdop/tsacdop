import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import 'package:tsacdop/episodes/episode_download.dart';
import 'package:tsacdop/local_storage/sqflite_localpodcast.dart';
import 'package:tsacdop/state/audio_state.dart';
import 'package:tsacdop/type/episodebrief.dart';
import 'package:tsacdop/type/play_histroy.dart';
import 'package:tsacdop/util/extension_helper.dart';
import 'package:tsacdop/widgets/custom_widget.dart';
import 'package:tsacdop/widgets/image_cache_helper.dart';
import 'package:tuple/tuple.dart';

class MenuBar extends StatefulWidget {
  final EpisodeBrief? episodeItem;
  final String? heroTag;
  final bool? hide;
  final double bottomPadding;
  const MenuBar({
    this.episodeItem,
    this.heroTag,
    this.hide,
    this.bottomPadding = 0.0,
    super.key,
  });
  @override
  MenuBarState createState() => MenuBarState();
}

class MenuBarState extends State<MenuBar> {
  final _dbHelper = DBHelper();
  final GlobalKey _heartKey = GlobalKey();
  OverlayEntry? _heartOverlay;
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
  void dispose() {
    _removeHeartOverlay();
    super.dispose();
  }

  void _removeHeartOverlay() {
    _heartOverlay?.remove();
    _heartOverlay = null;
  }

  Future<void> _showHeartAnimation() async {
    _removeHeartOverlay();
    if (!mounted) return;
    final entry = _createOverlayEntry();
    _heartOverlay = entry;
    Overlay.of(context).insert(entry);
    await Future.delayed(const Duration(milliseconds: 1600));
    if (_heartOverlay == entry) {
      _removeHeartOverlay();
    }
  }

  @override
  Widget build(BuildContext context) {
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final s = context.s;
    final episode = widget.episodeItem!;
    final hideAvatar = widget.hide ?? false;

    return Material(
      color: episode.cardColor(context),
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: context.outlineVariant.withValues(alpha: 0.4),
              width: 1,
            ),
          ),
        ),
        padding: EdgeInsets.only(bottom: widget.bottomPadding),
        child: SizedBox(
          height: 56.0,
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      if (hideAvatar)
                        const Padding(
                          padding: EdgeInsets.only(left: 14, right: 6),
                          child: SizedBox(width: 32, height: 32),
                        )
                      else
                        Hero(
                          tag: episode.enclosureUrl + (widget.heroTag ?? ''),
                          child: Padding(
                            padding: const EdgeInsets.only(left: 14, right: 6),
                            child: CircleAvatar(
                              radius: 16,
                              backgroundImage: resizedEpisodeAvatar(
                                episode,
                                32,
                                context,
                              ),
                            ),
                          ),
                        ),
                      FutureBuilder<bool>(
                        future: _likedFuture,
                        initialData: false,
                        builder: (context, snapshot) {
                          final isLiked = snapshot.data ?? false;
                          return _buttonOnMenu(
                            key: _heartKey,
                            tooltip: isLiked ? s.liked : s.like,
                            child: Icon(
                              isLiked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 22,
                              color: isLiked
                                  ? context.error
                                  : context.onSurfaceVariant,
                            ),
                            onTap: () async {
                              if (isLiked) {
                                await _setUnliked(episode.enclosureUrl);
                              } else {
                                await _saveLiked(episode.enclosureUrl);
                                _showHeartAnimation();
                              }
                            },
                          );
                        },
                      ),
                      DownloadButton(episode: episode),
                      Selector<AudioPlayerNotifier, bool>(
                        selector: (_, audio) =>
                            audio.playlists.isNotEmpty &&
                            audio.queue.episodes.contains(episode),
                        builder: (_, inPlaylist, _) {
                          return _buttonOnMenu(
                            tooltip: s.playNext,
                            child: Icon(
                              inPlaylist
                                  ? Icons.playlist_add_check_rounded
                                  : Icons.playlist_add_rounded,
                              size: 22,
                              color: inPlaylist
                                  ? context.accentColor
                                  : context.onSurfaceVariant,
                            ),
                            onTap: () {
                              if (inPlaylist) {
                                audio.delFromPlaylist(episode);
                                Fluttertoast.showToast(
                                  msg: s.toastRemovePlaylist,
                                  gravity: ToastGravity.BOTTOM,
                                );
                              } else {
                                audio.addToPlaylist(episode);
                                Fluttertoast.showToast(
                                  msg: s.toastAddPlaylist,
                                  gravity: ToastGravity.BOTTOM,
                                );
                              }
                            },
                          );
                        },
                      ),
                      FutureBuilder<int>(
                        future: _listenedFuture,
                        initialData: 0,
                        builder: (context, snapshot) {
                          final isListened = (snapshot.data ?? 0) != 0;
                          return _buttonOnMenu(
                            tooltip: isListened
                                ? s.markNotListened
                                : s.markListened,
                            child: Center(
                              child: SizedBox(
                                width: 22,
                                height: 20,
                                child: CustomPaint(
                                  painter: ListenedAllPainter(
                                    isListened
                                        ? context.accentColor
                                        : context.onSurfaceVariant,
                                    stroke: 2.0,
                                  ),
                                ),
                              ),
                            ),
                            onTap: () {
                              if (isListened) {
                                _markNotListened(episode.enclosureUrl);
                                Fluttertoast.showToast(
                                  msg: s.markNotListened,
                                  gravity: ToastGravity.BOTTOM,
                                );
                              } else {
                                _markListened(episode);
                                Fluttertoast.showToast(
                                  msg: s.markListened,
                                  gravity: ToastGravity.BOTTOM,
                                );
                              }
                            },
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
              Selector<AudioPlayerNotifier, Tuple2<EpisodeBrief?, bool>>(
                selector: (_, audio) =>
                    Tuple2(audio.episode, audio.playerRunning),
                builder: (_, data, _) {
                  if (episode == data.item1 && data.item2) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 24, left: 12),
                      child: SizedBox(
                        width: 20,
                        height: 16,
                        child: WaveLoader(color: context.accentColor),
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () {
                          audio.episodeLoad(episode);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                s.play.toUpperCase(),
                                style: TextStyle(
                                  color: context.accentColor,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                Icons.play_arrow_rounded,
                                size: 22,
                                color: context.accentColor,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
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

  Widget _buttonOnMenu({
    Key? key,
    required Widget child,
    required String tooltip,
    VoidCallback? onTap,
  }) => Tooltip(
    key: key,
    message: tooltip,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: SizedBox(width: 48, height: 48, child: Center(child: child)),
      ),
    ),
  );

  OverlayEntry _createOverlayEntry() {
    final heartBox =
        _heartKey.currentContext?.findRenderObject() as RenderBox? ??
        context.findRenderObject() as RenderBox?;
    final offset = heartBox?.localToGlobal(Offset.zero) ?? Offset.zero;
    final buttonWidth = heartBox?.size.width ?? 48.0;
    return OverlayEntry(
      builder: (context) => Positioned(
        left: offset.dx + (buttonWidth - 70) / 2,
        top: offset.dy - 76,
        child: const IgnorePointer(
          child: SizedBox(
            width: 70,
            height: 100,
            child: HeartOpen(width: 50, height: 80),
          ),
        ),
      ),
    );
  }
}
