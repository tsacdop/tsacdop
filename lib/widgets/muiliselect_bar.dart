import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';

import '../local_storage/key_value_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../state/audio_state.dart';
import '../state/download_state.dart';
import '../type/episodebrief.dart';
import '../type/play_histroy.dart';
import '../type/playlist.dart';
import '../util/extension_helper.dart';
import 'custom_widget.dart';
import 'general_dialog.dart';
import 'image_cache_helper.dart';

class MultiSelectMenuBar extends StatefulWidget {
  const MultiSelectMenuBar({
    this.selectedList,
    this.selectAll,
    this.onSelectAll,
    required this.onClose,
    this.onSelectAfter,
    this.onSelectBefore,
    this.hideFavorite = false,
    super.key,
  });
  final List<EpisodeBrief>? selectedList;
  final bool? selectAll;
  final ValueChanged<bool>? onSelectAll;
  final ValueChanged<bool> onClose;
  final ValueChanged<bool>? onSelectBefore;
  final ValueChanged<bool>? onSelectAfter;
  final bool hideFavorite;

  @override
  State<MultiSelectMenuBar> createState() => _MultiSelectMenuBarState();
}

/// Multi select menu bar.
class _MultiSelectMenuBarState extends State<MultiSelectMenuBar> {
  bool _liked = false;
  bool _marked = false;
  bool _inPlaylist = false;
  bool _downloaded = false;
  bool _showPlaylists = false;
  List<String> _selectedUrls = const [];
  final _dbHelper = DBHelper();
  final Map<String, Future<EpisodeBrief?>> _episodeFutures = {};

  static List<String> _extractUrls(List<EpisodeBrief>? list) {
    if (list == null || list.isEmpty) return const [];
    return [for (final e in list) e.enclosureUrl];
  }

  static bool _sameUrls(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _selectedUrls = _extractUrls(widget.selectedList);
  }

  @override
  void didUpdateWidget(MultiSelectMenuBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextUrls = _extractUrls(widget.selectedList);
    if (!_sameUrls(_selectedUrls, nextUrls)) {
      _selectedUrls = nextUrls;
      _liked = false;
      _marked = false;
      _downloaded = false;
      _inPlaylist = false;
      _showPlaylists = false;
    }
  }

  List<EpisodeBrief> get _selected => widget.selectedList ?? const [];

  Future<void> _saveLiked() async {
    await _dbHelper.setLikedBatch(
      [for (final episode in _selected) episode.enclosureUrl],
      true,
    );
    if (mounted) {
      setState(() => _liked = true);
      widget.onClose(false);
    }
  }

  Future<void> _setUnliked() async {
    await _dbHelper.setLikedBatch(
      [for (final episode in _selected) episode.enclosureUrl],
      false,
    );
    if (mounted) {
      setState(() => _liked = false);
      widget.onClose(false);
    }
  }

  Future<void> _markListened() async {
    await _dbHelper.saveHistoriesBatch([
      for (final episode in _selected)
        PlayHistory(episode.title, episode.enclosureUrl, 0, 1),
    ]);
    if (mounted) {
      setState(() => _marked = true);
      widget.onClose(false);
    }
  }

  Future<void> _markNotListened() async {
    await _dbHelper.markNotListenedBatch([
      for (final episode in _selected) episode.enclosureUrl,
    ]);
    if (mounted) {
      setState(() => _marked = false);
      widget.onClose(false);
    }
  }

  Future<void> _requestDownload() async {
    final downloadState = Provider.of<DownloadState>(context, listen: false);
    final episodes = List<EpisodeBrief>.from(_selected);
    final downloadUsingData = await KeyValueStorage(downloadUsingDataKey)
        .getBool(defaultValue: true, reverse: true);
    var dataConfirm = true;
    final result = await Connectivity().checkConnectivity();
    final usingData = result.contains(ConnectivityResult.mobile);
    if (downloadUsingData && usingData) {
      if (!mounted) return;
      dataConfirm = await _useDataConfirm();
    }
    if (dataConfirm) {
      for (final episode in episodes) {
        downloadState.startTask(episode);
      }
      if (mounted) {
        setState(() {
          _downloaded = true;
        });
      }
    }
  }

  Future<bool> _useDataConfirm() async {
    var ifUseData = false;
    final s = context.s;
    await generalDialog(
      context,
      title: Text(s.cellularConfirm),
      content: Text(s.cellularConfirmDes),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: Text(
            s.cancel,
            style: TextStyle(color: context.onSurfaceVariant),
          ),
        ),
        TextButton(
          onPressed: () {
            ifUseData = true;
            Navigator.of(context).pop();
          },
          child: Text(s.confirm, style: TextStyle(color: context.accentColor)),
        ),
      ],
    );
    return ifUseData;
  }

  Future<EpisodeBrief?> _getEpisode(String url) {
    return _episodeFutures.putIfAbsent(
      url,
      () => _dbHelper.getRssItemWithUrl(url),
    );
  }

  Future<void> _showNewPlaylistDialog(
    BuildContext context,
    List<EpisodeBrief> episodes,
  ) async {
    final s = context.s;
    final audio = context.read<AudioPlayerNotifier>();
    var playlistName = '';
    var errorCode = 0; // 1 = existed, 2 = empty

    await generalDialog(
      context,
      title: Text(s.createNewPlaylist),
      content: StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final errorText = switch (errorCode) {
            1 => s.playlistExisted,
            2 => s.playlistNameEmpty,
            _ => null,
          };
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  hintText: s.createNewPlaylist,
                  filled: true,
                  fillColor: dialogContext.surfaceContainerHighest,
                  errorText: errorText,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: dialogContext.outlineVariant),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: dialogContext.outlineVariant),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: dialogContext.accentColor,
                      width: 2.0,
                    ),
                  ),
                ),
                cursorRadius: const Radius.circular(2),
                autofocus: true,
                maxLines: 1,
                textInputAction: TextInputAction.done,
                onChanged: (value) {
                  playlistName = value;
                  if (errorCode != 0) {
                    setDialogState(() => errorCode = 0);
                  }
                },
                onSubmitted: (_) {
                  final trimmed = playlistName.trim();
                  if (trimmed.isEmpty) {
                    setDialogState(() => errorCode = 2);
                    return;
                  }
                  if (audio.playlistExisted(trimmed)) {
                    setDialogState(() => errorCode = 1);
                    return;
                  }
                  final episodesList = episodes
                      .map((e) => e.enclosureUrl)
                      .toList();
                  final playlist = Playlist(
                    trimmed,
                    episodeList: episodesList,
                    episodes: episodes,
                  );
                  audio.addPlaylist(playlist);
                  Navigator.of(dialogContext).pop();
                },
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(
                      s.cancel,
                      style: TextStyle(color: dialogContext.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: () {
                      final trimmed = playlistName.trim();
                      if (trimmed.isEmpty) {
                        setDialogState(() => errorCode = 2);
                        return;
                      }
                      if (audio.playlistExisted(trimmed)) {
                        setDialogState(() => errorCode = 1);
                        return;
                      }
                      final episodesList = episodes
                          .map((e) => e.enclosureUrl)
                          .toList();
                      final playlist = Playlist(
                        trimmed,
                        episodeList: episodesList,
                        episodes: episodes,
                      );
                      audio.addPlaylist(playlist);
                      Navigator.of(dialogContext).pop();
                    },
                    child: Text(
                      s.confirm,
                      style: TextStyle(color: dialogContext.accentColor),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buttonOnMenu({
    required String tooltip,
    required Widget child,
    VoidCallback? onTap,
  }) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10.0),
            child: Center(child: child),
          ),
        ),
      ),
    ),
  );

  Widget _selectionChip({
    required BuildContext context,
    required String label,
    required VoidCallback onPressed,
    bool selected = false,
  }) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        foregroundColor: selected ? context.onPrimary : context.onSurface,
        backgroundColor: selected ? context.accentColor : Colors.transparent,
        side: BorderSide(
          color: selected ? context.accentColor : context.outlineVariant,
        ),
        shape: const StadiumBorder(),
      ),
      onPressed: onPressed,
      child: Text(
        label,
        maxLines: 1,
        style: context.textTheme.labelMedium?.copyWith(
          color: selected ? context.onPrimary : context.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _playlistList() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        height: 52,
        child: Selector<AudioPlayerNotifier, List<Playlist>>(
          selector: (_, audio) => audio.playlists,
          builder: (context, data, _) {
            return Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    for (final p in data)
                      if (p.name == 'Queue')
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4.0),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                setState(() => _showPlaylists = false);
                                _showNewPlaylistDialog(context, _selected);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8.0,
                                  vertical: 6.0,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        height: 32,
                                        width: 32,
                                        color: context.surfaceContainerHighest,
                                        child: Icon(
                                          Icons.add,
                                          size: 18,
                                          color: context.accentColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'New',
                                      style: context.textTheme.bodyMedium
                                          ?.copyWith(color: context.onSurface),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4.0),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                context
                                    .read<AudioPlayerNotifier>()
                                    .addEpisodesToPlaylist(
                                      p,
                                      episodes: _selected,
                                    );
                                setState(() {
                                  _showPlaylists = false;
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8.0,
                                  vertical: 6.0,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: Container(
                                        height: 32,
                                        width: 32,
                                        color: context.surfaceContainerHighest,
                                        child: p.episodeList.isEmpty
                                            ? Icon(
                                                Icons.queue_music,
                                                size: 18,
                                                color: context.onSurfaceVariant,
                                              )
                                            : FutureBuilder<EpisodeBrief?>(
                                                future: _getEpisode(
                                                  p.episodeList.first,
                                                ),
                                                builder: (_, snapshot) {
                                                  if (snapshot.data != null) {
                                                    return Image(
                                                      height: 32,
                                                      width: 32,
                                                      fit: BoxFit.cover,
                                                      image:
                                                          resizedEpisodeAvatar(
                                                            snapshot.data!,
                                                            32,
                                                            context,
                                                          ),
                                                    );
                                                  }
                                                  return Icon(
                                                    Icons.queue_music,
                                                    size: 18,
                                                    color: context
                                                        .onSurfaceVariant,
                                                  );
                                                },
                                              ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      p.name ?? '',
                                      style: context.textTheme.bodyMedium
                                          ?.copyWith(color: context.onSurface),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      const Divider(height: 1),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final audio = context.read<AudioPlayerNotifier>();
    final selected = _selected;
    final inactiveColor = context.onSurfaceVariant;
    final closeTooltip = MaterialLocalizations.of(context).closeButtonTooltip;

    return Material(
      color: context.surfaceContainerLow,
      elevation: 6,
      surfaceTintColor: Colors.transparent,
      child: SafeArea(
        top: false,
        child: AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Divider(height: 1),
              if (widget.selectAll != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        s.selected(selected.length),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.textTheme.titleMedium?.copyWith(
                          color: context.accentColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (selected.length == 1 &&
                                    widget.onSelectBefore != null) ...[
                                  _selectionChip(
                                    context: context,
                                    label: 'Before',
                                    onPressed: () =>
                                        widget.onSelectBefore!(true),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                if (selected.length == 1 &&
                                    widget.onSelectAfter != null) ...[
                                  _selectionChip(
                                    context: context,
                                    label: 'After',
                                    onPressed: () =>
                                        widget.onSelectAfter!(true),
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                _selectionChip(
                                  context: context,
                                  label: s.all,
                                  selected: widget.selectAll!,
                                  onPressed: () =>
                                      widget.onSelectAll?.call(
                                        !widget.selectAll!,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_showPlaylists) _playlistList(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (!widget.hideFavorite)
                              _buttonOnMenu(
                                tooltip: _liked ? s.unlike : s.like,
                                child: Icon(
                                  _liked
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  size: 22,
                                  color: _liked
                                      ? context.colorScheme.error
                                      : inactiveColor,
                                ),
                                onTap: () async {
                                  if (selected.isNotEmpty) {
                                    if (!_liked) {
                                      await _saveLiked();
                                      Fluttertoast.showToast(
                                        msg: s.liked,
                                        gravity: ToastGravity.BOTTOM,
                                      );
                                    } else {
                                      await _setUnliked();
                                      Fluttertoast.showToast(
                                        msg: s.unliked,
                                        gravity: ToastGravity.BOTTOM,
                                      );
                                    }
                                    audio.setEpisodeState = true;
                                  }
                                },
                              ),
                            _buttonOnMenu(
                              tooltip: _downloaded ? s.downloaded : s.download,
                              child: SizedBox(
                                height: 22,
                                width: 22,
                                child: CustomPaint(
                                  painter: _downloaded
                                      ? DownloadPainter(
                                          color: context.accentColor,
                                          fraction: 1,
                                          progressColor: context.accentColor,
                                          progress: 1,
                                        )
                                      : DownloadPainter(
                                          color: inactiveColor,
                                          fraction: 0,
                                          progressColor: context.accentColor,
                                        ),
                                ),
                              ),
                              onTap: () {
                                if (selected.isNotEmpty && !_downloaded) {
                                  _requestDownload();
                                }
                              },
                            ),
                            _buttonOnMenu(
                              tooltip: _inPlaylist ? s.remove : s.later,
                              child: Icon(
                                _inPlaylist
                                    ? Icons.playlist_add_check
                                    : Icons.playlist_add,
                                size: 22,
                                color: _inPlaylist
                                    ? context.accentColor
                                    : inactiveColor,
                              ),
                              onTap: () async {
                                if (selected.isNotEmpty) {
                                  if (!_inPlaylist) {
                                    for (final episode in selected) {
                                      audio.addToPlaylist(episode);
                                    }
                                    Fluttertoast.showToast(
                                      msg: s.toastAddPlaylist,
                                      gravity: ToastGravity.BOTTOM,
                                    );
                                    if (mounted) {
                                      setState(() => _inPlaylist = true);
                                    }
                                  } else {
                                    for (final episode in selected) {
                                      audio.delFromPlaylist(episode);
                                    }
                                    Fluttertoast.showToast(
                                      msg: s.toastRemovePlaylist,
                                      gravity: ToastGravity.BOTTOM,
                                    );
                                    if (mounted) {
                                      setState(() => _inPlaylist = false);
                                    }
                                  }
                                }
                              },
                            ),
                            _buttonOnMenu(
                              tooltip: _marked
                                  ? s.markNotListened
                                  : s.markListened,
                              child: SizedBox(
                                height: 22,
                                width: 22,
                                child: CustomPaint(
                                  painter: ListenedAllPainter(
                                    _marked
                                        ? context.accentColor
                                        : inactiveColor,
                                    stroke: 2.0,
                                  ),
                                ),
                              ),
                              onTap: () async {
                                if (selected.isNotEmpty) {
                                  if (!_marked) {
                                    await _markListened();
                                    Fluttertoast.showToast(
                                      msg: s.markListened,
                                      gravity: ToastGravity.BOTTOM,
                                    );
                                  } else {
                                    await _markNotListened();
                                    Fluttertoast.showToast(
                                      msg: s.markNotListened,
                                      gravity: ToastGravity.BOTTOM,
                                    );
                                  }
                                }
                              },
                            ),
                            _buttonOnMenu(
                              tooltip: s.playlists,
                              child: Icon(
                                Icons.add_box_outlined,
                                size: 22,
                                color: _showPlaylists
                                    ? context.accentColor
                                    : inactiveColor,
                              ),
                              onTap: () {
                                if (selected.isNotEmpty) {
                                  setState(() {
                                    _showPlaylists = !_showPlaylists;
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.selectAll == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8.0),
                        child: Text(
                          s.selected(selected.length),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.textTheme.titleMedium?.copyWith(
                            color: context.accentColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    _buttonOnMenu(
                      tooltip: closeTooltip,
                      child: Icon(
                        Icons.close,
                        size: 22,
                        color: inactiveColor,
                      ),
                      onTap: () => widget.onClose(true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
