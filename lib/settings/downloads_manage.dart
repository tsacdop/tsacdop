import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:line_icons/line_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../local_storage/download_storage.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../state/download_state.dart';
import '../type/episodebrief.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';

class DownloadsManage extends StatefulWidget {
  const DownloadsManage({super.key});

  @override
  State<DownloadsManage> createState() => _DownloadsManageState();
}

class _DownloadsManageState extends State<DownloadsManage> {
  final DBHelper _dbHelper = DBHelper();

  int _size = 0;
  int _mode = 0;
  int _fileNum = 0;
  bool _clearing = false;
  bool _onlyListened = false;
  final Set<String> _selectedUrls = <String>{};
  int _storageScan = 0;

  late Future<({List<EpisodeBrief> episodes, Map<String, int> listened})>
  _episodesFuture;
  List<EpisodeBrief> _cachedEpisodes = const [];

  @override
  void initState() {
    super.initState();
    _episodesFuture = _loadEpisodes(_mode);
    _getStorageSize();
  }

  Future<({List<EpisodeBrief> episodes, Map<String, int> listened})>
  _loadEpisodes(int mode) async {
    final episodes = await _dbHelper.getDownloadedEpisode(mode);
    final listened = <String, int>{};
    await Future.wait(
      episodes.map((ep) async {
        listened[ep.enclosureUrl] = await _dbHelper.isListened(ep.enclosureUrl);
      }),
    );
    _cachedEpisodes = episodes;
    return (episodes: episodes, listened: listened);
  }

  void _reloadEpisodes() {
    setState(() {
      _episodesFuture = _loadEpisodes(_mode);
    });
  }

  Future<void> _getStorageSize() async {
    final scan = ++_storageScan;
    final dirs = await getExternalStorageDirectories();
    final usage = await measureDownloadStorage(dirs ?? []);
    if (mounted && scan == _storageScan) {
      setState(() {
        _size = usage.bytes;
        _fileNum = usage.files;
      });
    }
  }

  Future<void> _delSelectedEpisodes() async {
    if (_clearing || _selectedUrls.isEmpty) return;
    setState(() => _clearing = true);
    final downloader = Provider.of<DownloadState>(context, listen: false);
    final toDelete = _cachedEpisodes
        .where((e) => _selectedUrls.contains(e.enclosureUrl))
        .toList();
    try {
      for (final episode in toDelete) {
        await downloader.delTask(episode);
        if (!mounted) return;
        setState(() => _selectedUrls.remove(episode.enclosureUrl));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${context.s.delete}: ${context.s.statusFail}'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _clearing = false;
          _episodesFuture = _loadEpisodes(_mode);
        });
      }
      await _getStorageSize();
    }
  }

  String _downloadDateToString(
    BuildContext context, {
    int? downloadDate,
    int? pubDate,
  }) {
    final s = context.s;
    final timestamp = (downloadDate != null && downloadDate > 0)
        ? downloadDate
        : (pubDate ?? 0);
    if (timestamp <= 0) return '';
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp, isUtc: true);
    final difference = DateTime.now().toUtc().difference(date);
    if (difference.inHours < 24) {
      return s.hoursAgo(difference.inHours.clamp(0, 23));
    } else if (difference.inDays < 7) {
      return s.daysAgo(difference.inDays);
    } else {
      return DateFormat.yMMMd().format(date.toLocal());
    }
  }

  int _sumSelectedBytes() {
    if (_selectedUrls.isEmpty) return 0;
    var sum = 0;
    for (final episode in _cachedEpisodes) {
      if (_selectedUrls.contains(episode.enclosureUrl)) {
        sum += episode.enclosureLength ?? 0;
      }
    }
    return sum;
  }

  String _formatSize(int bytes) {
    final mb = bytes / 1000000;
    if (mb >= 1000) {
      return '${(bytes / 1000000000).toStringAsFixed(1)} GB';
    }
    return '${mb.round()} MB';
  }

  IconData _sortIconForMode(int mode) => switch (mode) {
    0 => Icons.schedule_rounded,
    1 => Icons.history_rounded,
    2 => Icons.storage_rounded,
    3 => Icons.sort_by_alpha_rounded,
    4 => Icons.podcasts_rounded,
    _ => Icons.sort_rounded,
  };

  void _toggleSelection(EpisodeBrief episode) {
    setState(() {
      if (_selectedUrls.contains(episode.enclosureUrl)) {
        _selectedUrls.remove(episode.enclosureUrl);
      } else {
        _selectedUrls.add(episode.enclosureUrl);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final totalMb = _size / 1000000;
    final totalSizeNumber = totalMb < 1000
        ? totalMb.round().toString()
        : (_size / 1000000000).toStringAsFixed(1);
    final totalSizeUnit = totalMb < 1000 ? ' MB' : ' GB';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(s.settingsManageDownload),
          leading: CustomBackButton(),
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: context.background,
        ),
        body: Stack(
          children: <Widget>[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: double.infinity,
                  color: context.surfaceContainerLow,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      RichText(
                        text: TextSpan(
                          text: 'Total ',
                          style: context.textTheme.titleMedium?.copyWith(
                            color: context.onSurfaceVariant,
                          ),
                          children: <TextSpan>[
                            TextSpan(
                              text: _fileNum.toString(),
                              style: GoogleFonts.cairo(
                                textStyle: TextStyle(
                                  color: context.accentColor,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            TextSpan(
                              text: _fileNum == 1 ? ' episode · ' : ' episodes · ',
                              style: context.textTheme.titleMedium?.copyWith(
                                color: context.onSurfaceVariant,
                              ),
                            ),
                            TextSpan(
                              text: totalSizeNumber,
                              style: GoogleFonts.cairo(
                                textStyle: TextStyle(
                                  color: context.onSurface,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            TextSpan(
                              text: totalSizeUnit,
                              style: context.textTheme.titleMedium?.copyWith(
                                color: context.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Material(
                            color: context.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(10),
                            clipBehavior: Clip.antiAlias,
                            child: PopupMenuButton<int>(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 4,
                              tooltip: s.homeSubMenuSortBy,
                              onSelected: (value) {
                                if (_mode != value) {
                                  _mode = value;
                                  _reloadEpisodes();
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 0,
                                  child: Text(s.newestFirst),
                                ),
                                PopupMenuItem(
                                  value: 1,
                                  child: Text(s.oldestFirst),
                                ),
                                PopupMenuItem(
                                  value: 2,
                                  child: Text(s.size),
                                ),
                                PopupMenuItem(
                                  value: 3,
                                  child: Text(s.sortEpisodeTitle),
                                ),
                                PopupMenuItem(
                                  value: 4,
                                  child: Text(s.sortPodcastName),
                                ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Icon(
                                      _sortIconForMode(_mode),
                                      size: 18,
                                      color: context.onSurface,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      s.homeSubMenuSortBy,
                                      style: context.textTheme.labelLarge,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Material(
                            color: _onlyListened
                                ? context.accentColor.withValues(alpha: 0.14)
                                : context.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(10),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => setState(() {
                                _onlyListened = !_onlyListened;
                              }),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: _onlyListened
                                        ? context.accentColor
                                        : Colors.transparent,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _onlyListened
                                          ? Icons.check_box_rounded
                                          : Icons
                                                .check_box_outline_blank_rounded,
                                      size: 18,
                                      color: _onlyListened
                                          ? context.accentColor
                                          : context.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      s.listened,
                                      style: context.textTheme.labelLarge
                                          ?.copyWith(
                                            color: _onlyListened
                                                ? context.accentColor
                                                : context.onSurface,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: FutureBuilder<
                    ({List<EpisodeBrief> episodes, Map<String, int> listened})
                  >(
                    future: _episodesFuture,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Center(
                          child: SizedBox(
                            height: 28,
                            width: 28,
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                        );
                      }
                      final allEpisodes = snapshot.data!.episodes;
                      final listenedMap = snapshot.data!.listened;
                      final episodes = _onlyListened
                          ? allEpisodes
                                .where(
                                  (e) => (listenedMap[e.enclosureUrl] ?? 0) > 0,
                                )
                                .toList()
                          : allEpisodes;

                      if (episodes.isEmpty) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.download_done_rounded,
                                  size: 48,
                                  color: context.onSurfaceVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  s.noEpisodeDownload,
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

                      return ListView.separated(
                        padding: EdgeInsets.only(bottom: 88 + bottomInset),
                        itemCount: episodes.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final episode = episodes[index];
                          final isSelected = _selectedUrls.contains(
                            episode.enclosureUrl,
                          );
                          final bytes = episode.enclosureLength ?? 0;
                          final dateLabel = _downloadDateToString(
                            context,
                            downloadDate: episode.downloadDate,
                            pubDate: episode.pubDate,
                          );
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 4,
                            ),
                            onTap: () => _toggleSelection(episode),
                            leading: CircleAvatar(
                              backgroundImage: episode.avatarImage,
                            ),
                            title: Text(
                              episode.title ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Row(
                              children: [
                                if (dateLabel.isNotEmpty)
                                  Flexible(
                                    child: Text(
                                      dateLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.textTheme.bodySmall,
                                    ),
                                  ),
                                if (dateLabel.isNotEmpty && bytes > 0)
                                  const SizedBox(width: 12),
                                if (bytes > 0)
                                  Text(
                                    _formatSize(bytes),
                                    style: context.textTheme.bodySmall,
                                  ),
                              ],
                            ),
                            trailing: Checkbox(
                              value: isSelected,
                              onChanged: (_) => _toggleSelection(episode),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
            AnimatedPositioned(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              left: 0,
              right: 0,
              bottom: _selectedUrls.isEmpty ? -80 : 20 + bottomInset,
              child: Center(
                child: Material(
                  color: context.error,
                  borderRadius: BorderRadius.circular(24),
                  elevation: 4,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: _clearing ? null : _delSelectedEpisodes,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (_clearing)
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.colorScheme.onError,
                              ),
                            )
                          else
                            Icon(
                              LineIcons.alternateTrash,
                              size: 20,
                              color: context.colorScheme.onError,
                            ),
                          const SizedBox(width: 8),
                          Text(
                            _formatSize(_sumSelectedBytes()),
                            style: context.textTheme.labelLarge?.copyWith(
                              color: context.colorScheme.onError,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
