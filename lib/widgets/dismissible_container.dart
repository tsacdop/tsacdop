import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/audio_state.dart';
import '../type/episodebrief.dart';
import '../util/extension_helper.dart';
import 'custom_widget.dart';
import 'image_cache_helper.dart';

class DismissibleContainer extends StatefulWidget {
  final EpisodeBrief? episode;
  final ValueChanged<bool>? onRemove;
  const DismissibleContainer({this.episode, this.onRemove, super.key});

  @override
  State<DismissibleContainer> createState() => _DismissibleContainerState();
}

class _DismissibleContainerState extends State<DismissibleContainer> {
  @override
  Widget build(BuildContext context) {
    final episode = widget.episode;
    if (episode == null) return const SizedBox.shrink();
    final s = context.s;
    final errorContainer = context.colorScheme.errorContainer;
    final onErrorContainer = context.colorScheme.onErrorContainer;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Dismissible(
          key: ValueKey('${episode.enclosureUrl}dis'),
          background: Container(
            color: errorContainer,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            child: Icon(Icons.delete_outline, color: onErrorContainer),
          ),
          secondaryBackground: Container(
            color: errorContainer,
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.symmetric(horizontal: 20.0),
            child: Icon(Icons.delete_outline, color: onErrorContainer),
          ),
          onDismissed: (_) async {
            final audio = context.read<AudioPlayerNotifier>();
            final messenger = ScaffoldMessenger.of(context);
            final onRemove = widget.onRemove;
            final removeMsg = s.toastRemovePlaylist;
            final undoLabel = s.undo;

            final index = await audio.delFromPlaylist(episode);
            onRemove?.call(true);

            messenger.removeCurrentSnackBar();
            messenger.showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(removeMsg),
                action: SnackBarAction(
                  label: undoLabel,
                  onPressed: () async {
                    await audio.addToPlaylistAt(episode, index);
                    onRemove?.call(false);
                  },
                ),
              ),
            );
          },
          child: EpisodeCard(
            episode,
            isPlaying: false,
            canReorder: true,
            showDivider: false,
            onTap: () async {
              final audio = context.read<AudioPlayerNotifier>();
              final onRemove = widget.onRemove;
              await audio.episodeLoad(episode);
              onRemove?.call(true);
            },
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

class EpisodeCard extends StatelessWidget {
  final EpisodeBrief episode;
  final Color? tileColor;
  final VoidCallback? onTap;
  final bool? isPlaying;
  final bool canReorder;
  final bool showDivider;
  final bool havePadding;
  const EpisodeCard(
    this.episode, {
    this.tileColor,
    this.onTap,
    this.isPlaying,
    this.canReorder = false,
    this.showDivider = true,
    this.havePadding = false,
    super.key,
  });

  String _formatDuration(BuildContext context) {
    final duration = episode.duration ?? 0;
    if (duration <= 0) return '';
    if (duration < 60) return context.s.secCount(duration);
    return context.s.minsCount(duration ~/ 60);
  }

  String _formatSize() {
    final length = episode.enclosureLength ?? 0;
    if (length <= 0) return '';
    final mb = length ~/ 1000000;
    return mb > 0 ? '$mb MB' : '<1 MB';
  }

  @override
  Widget build(BuildContext context) {
    final c = episode.backgroudColor(context);
    final playing = isPlaying ?? false;
    final durationText = _formatDuration(context);
    final sizeText = _formatSize();
    final hasSubtitle =
        episode.explicit == 1 ||
        durationText.isNotEmpty ||
        sizeText.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ListTile(
          tileColor: tileColor,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 8,
          ),
          onTap: onTap,
          title: Text(
            episode.title ?? '',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
              color: context.onSurface,
            ),
          ),
          leading: Row(
            mainAxisAlignment: MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (canReorder && !havePadding)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(
                    Icons.unfold_more,
                    size: 20,
                    color: context.onSurfaceVariant,
                  ),
                )
              else if (havePadding)
                const SizedBox(width: 26),
              CircleAvatar(
                radius: 20,
                backgroundColor: c.withValues(alpha: 0.4),
                backgroundImage: resizedEpisodeAvatar(episode, 40, context),
              ),
            ],
          ),
          subtitle: hasSubtitle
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
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'E',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                              color: context.colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      if (durationText.isNotEmpty)
                        episodeTag(
                          durationText,
                          context.colorScheme.secondaryContainer,
                          textColor: context.colorScheme.onSecondaryContainer,
                        ),
                      if (sizeText.isNotEmpty)
                        episodeTag(
                          sizeText,
                          context.surfaceContainerHighest,
                          textColor: context.onSurfaceVariant,
                        ),
                    ],
                  ),
                )
              : null,
          trailing: playing
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: SizedBox(
                    height: 20,
                    width: 20,
                    child: WaveLoader(color: context.accentColor),
                  ),
                )
              : null,
        ),
        if (showDivider) const Divider(height: 1),
      ],
    );
  }
}
