import 'dart:math' as math;

import 'package:collection/collection.dart' show IterableExtension;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/audio_state.dart';
import '../type/episodebrief.dart';
import '../type/playlist.dart';
import '../util/extension_helper.dart';
import '../widgets/general_dialog.dart';
import '../widgets/image_cache_helper.dart';

class PlaylistDetail extends StatefulWidget {
  final Playlist playlist;
  const PlaylistDetail(this.playlist, {super.key});

  @override
  _PlaylistDetailState createState() => _PlaylistDetailState();
}

class _PlaylistDetailState extends State<PlaylistDetail> {
  final Map<String, EpisodeBrief> _selectedByUrl = {};

  void _toggleSelect(EpisodeBrief episode) {
    setState(() {
      if (_selectedByUrl.containsKey(episode.enclosureUrl)) {
        _selectedByUrl.remove(episode.enclosureUrl);
      } else {
        _selectedByUrl[episode.enclosureUrl] = episode;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    final hasSelection = _selectedByUrl.isNotEmpty;
    return Scaffold(
      backgroundColor: context.background,
      appBar: AppBar(
        backgroundColor: context.background,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: s.back,
          onPressed: () {
            Navigator.maybePop(context);
          },
        ),
        title: Text(
          hasSelection
              ? s.selected(_selectedByUrl.length)
              : (widget.playlist.isQueue
                    ? s.queue
                    : (widget.playlist.name ?? '')),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (hasSelection)
            IconButton(
              tooltip: s.remove,
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () {
                final toRemove = _selectedByUrl.values.toList();
                context.read<AudioPlayerNotifier>().removeEpisodeFromPlaylist(
                  widget.playlist,
                  episodes: toRemove,
                );
                setState(_selectedByUrl.clear);
              },
            ),
          if (hasSelection)
            IconButton(
              tooltip: s.clear,
              icon: const Icon(Icons.deselect_rounded),
              onPressed: () {
                setState(_selectedByUrl.clear);
              },
            ),
          IconButton(
            tooltip: s.menu,
            icon: const Icon(Icons.more_vert),
            onPressed: () {
              final audio = context.read<AudioPlayerNotifier>();
              final navigator = Navigator.of(context);
              generalSheet(
                context,
                title: widget.playlist.isQueue ? s.queue : widget.playlist.name,
                child: _PlaylistSetting(widget.playlist),
              ).then((value) {
                if (!mounted) return;
                if (!audio.playlists.contains(widget.playlist)) {
                  navigator.pop();
                  return;
                }
                setState(() {});
              });
            },
          ),
        ],
      ),
      body: Selector<AudioPlayerNotifier, List<Playlist>>(
        selector: (_, audio) => audio.playlists,
        builder: (_, data, _) {
          final playlist = data.firstWhereOrNull((e) => e == widget.playlist);
          final episodes =
              playlist?.episodes.whereType<EpisodeBrief>().toList() ??
              const <EpisodeBrief>[];

          if (episodes.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.playlist_play_rounded,
                      size: 48,
                      color: context.onSurfaceVariant.withValues(alpha: 0.45),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      s.noEpisodeRecent,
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

          return ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: EdgeInsets.only(bottom: 16 + bottomPadding),
            proxyDecorator: (child, index, animation) {
              return Material(
                elevation: 6,
                color: context.primaryColor,
                shadowColor: Colors.black26,
                child: child,
              );
            },
            onReorderItem: (oldIndex, newIndex) {
              if (widget.playlist.isQueue) {
                context.read<AudioPlayerNotifier>().reorderPlaylist(
                  oldIndex,
                  newIndex,
                );
              } else {
                context.read<AudioPlayerNotifier>().reorderEpisodesInPlaylist(
                  widget.playlist,
                  oldIndex: oldIndex,
                  newIndex: newIndex,
                );
              }
              setState(() {});
            },
            scrollDirection: Axis.vertical,
            itemCount: episodes.length,
            itemBuilder: (context, index) {
              final episode = episodes[index];
              final isSelected = _selectedByUrl.containsKey(
                episode.enclosureUrl,
              );
              return _PlaylistItem(
                episode,
                key: ValueKey(episode.enclosureUrl),
                index: index,
                isSelected: isSelected,
                onToggle: _toggleSelect,
              );
            },
          );
        },
      ),
    );
  }
}

class _PlaylistItem extends StatefulWidget {
  final EpisodeBrief episode;
  final int index;
  final bool isSelected;
  final ValueChanged<EpisodeBrief> onToggle;
  const _PlaylistItem(
    this.episode, {
    required this.index,
    required this.isSelected,
    required this.onToggle,
    super.key,
  });

  @override
  __PlaylistItemState createState() => __PlaylistItemState();
}

class __PlaylistItemState extends State<_PlaylistItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
      value: widget.isSelected ? 1.0 : 0.0,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubic,
    );
  }

  @override
  void didUpdateWidget(covariant _PlaylistItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isSelected != widget.isSelected) {
      if (widget.isSelected) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatDuration(BuildContext context, int seconds) {
    if (seconds < 60) return '${seconds}s';
    return context.s.minsCount(seconds ~/ 60);
  }

  String _formatSize(int bytes) {
    if (bytes < 1000000) {
      final kb = (bytes / 1000).round();
      return '${kb < 1 ? 1 : kb} KB';
    }
    return '${bytes ~/ 1000000} MB';
  }

  Widget _episodeChip({
    required String text,
    required Color backgroundColor,
    required Color foregroundColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(
        text,
        style: context.textTheme.labelSmall?.copyWith(
          color: foregroundColor,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final episode = widget.episode;
    final c = episode.backgroudColor(context);
    final duration = episode.duration ?? 0;
    final enclosureLength = episode.enclosureLength ?? 0;
    final avatarChild = CircleAvatar(
      radius: 20,
      backgroundColor: c.withValues(alpha: 0.35),
      backgroundImage: resizedEpisodeAvatar(episode, 40, context),
    );
    return Material(
      color: widget.isSelected
          ? context.priamryContainer.withValues(alpha: 0.35)
          : context.primaryColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 8,
            ),
            onTap: () => widget.onToggle(episode),
            leading: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ReorderableDragStartListener(
                  index: widget.index,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 10, top: 8, bottom: 8),
                    child: Icon(
                      Icons.drag_handle_rounded,
                      color: context.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                ),
                RepaintBoundary(
                  child: AnimatedBuilder(
                    animation: _animation,
                    child: avatarChild,
                    builder: (context, child) {
                      final fraction = _animation.value;
                      return Transform(
                        alignment: FractionalOffset.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.001)
                          ..rotateY(math.pi * fraction),
                        child: fraction < 0.5
                            ? child
                            : CircleAvatar(
                                radius: 20,
                                backgroundColor: context.accentColor,
                                child: Transform(
                                  alignment: FractionalOffset.center,
                                  transform: Matrix4.identity()
                                    ..setEntry(3, 2, 0.001)
                                    ..rotateY(math.pi),
                                  child: Icon(
                                    Icons.done_rounded,
                                    color: context.onPrimary,
                                    size: 20,
                                  ),
                                ),
                              ),
                      );
                    },
                  ),
                ),
              ],
            ),
            title: Text(
              episode.title ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle:
                (episode.explicit == 1 || duration > 0 || enclosureLength > 0)
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        if (episode.explicit == 1)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: context.colorScheme.errorContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'E',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: context.colorScheme.onErrorContainer,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (duration > 0)
                          _episodeChip(
                            text: _formatDuration(context, duration),
                            backgroundColor:
                                context.colorScheme.secondaryContainer,
                            foregroundColor:
                                context.colorScheme.onSecondaryContainer,
                          ),
                        if (enclosureLength > 0)
                          _episodeChip(
                            text: _formatSize(enclosureLength),
                            backgroundColor:
                                context.colorScheme.tertiaryContainer,
                            foregroundColor:
                                context.colorScheme.onTertiaryContainer,
                          ),
                      ],
                    ),
                  )
                : null,
          ),
          Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: context.outlineVariant.withValues(alpha: 0.4),
          ),
        ],
      ),
    );
  }
}

class _PlaylistSetting extends StatefulWidget {
  final Playlist playlist;
  const _PlaylistSetting(this.playlist);

  @override
  __PlaylistSettingState createState() => __PlaylistSettingState();
}

class __PlaylistSettingState extends State<_PlaylistSetting> {
  bool _clearConfirm = false;
  bool _removeConfirm = false;

  Widget _confirmStrip({
    required VoidCallback onCancel,
    required VoidCallback onConfirm,
  }) {
    final s = context.s;
    return Container(
      width: double.infinity,
      color: context.surfaceContainerHigh,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          TextButton(
            onPressed: onCancel,
            child: Text(
              s.cancel,
              style: TextStyle(color: context.onSurfaceVariant),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: context.error),
            onPressed: onConfirm,
            child: Text(
              s.confirm,
              style: TextStyle(
                color: context.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final textStyle = context.textTheme.bodyMedium;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!(widget.playlist.isLocal ?? false))
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            onTap: () {
              setState(() {
                _removeConfirm = false;
                _clearConfirm = !_clearConfirm;
              });
            },
            dense: true,
            leading: Icon(
              Icons.clear_all_outlined,
              size: 20,
              color: context.onSurfaceVariant,
            ),
            title: Text(s.clearAll, style: textStyle),
          ),
        if (_clearConfirm)
          _confirmStrip(
            onCancel: () => setState(() => _clearConfirm = false),
            onConfirm: () {
              context.read<AudioPlayerNotifier>().clearPlaylist(
                widget.playlist,
              );
              Navigator.of(context).pop();
            },
          ),
        if (widget.playlist.name != 'Queue')
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            onTap: () {
              setState(() {
                _clearConfirm = false;
                _removeConfirm = !_removeConfirm;
              });
            },
            dense: true,
            leading: Icon(Icons.delete_outline, color: context.error, size: 20),
            title: Text(
              s.remove,
              style: textStyle?.copyWith(
                color: context.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        if (_removeConfirm)
          _confirmStrip(
            onCancel: () => setState(() => _removeConfirm = false),
            onConfirm: () {
              context.read<AudioPlayerNotifier>().deletePlaylist(
                widget.playlist,
              );
              Navigator.of(context).pop();
            },
          ),
        if (widget.playlist.isQueue)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: context.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.defaultQueueReminder,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: context.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
