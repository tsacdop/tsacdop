import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:linkify/linkify.dart';
import 'package:provider/provider.dart';
import 'package:tsacdop/local_storage/sqflite_localpodcast.dart';
import 'package:tsacdop/state/audio_state.dart';
import 'package:tsacdop/state/setting_state.dart';
import 'package:tsacdop/type/episodebrief.dart';
import 'package:tsacdop/util/extension_helper.dart';

class ShowNote extends StatefulWidget {
  final EpisodeBrief? episode;
  const ShowNote({this.episode, super.key});

  @override
  State<ShowNote> createState() => _ShowNoteState();
}

class _ShowNoteState extends State<ShowNote> {
  static final _emptyParagraphRegExp = RegExp(r'\s?<p>(<br\s*/?>)?</p>\s?');
  static final _htmlTagRegExp = RegExp(r'<[^>]+>');
  static final _anchorOpenRegExp = RegExp(r'^<a\b', caseSensitive: false);
  static final _anchorCloseRegExp = RegExp(r'^</a\b', caseSensitive: false);
  static final _timestampRegExp = RegExp(
    r'''(?<!["'=\d:])(\d{1,2}:\d{2}(?::\d{2})?)(?!\d)''',
  );

  late Future<String> _descriptionFuture;
  String? _cachedRawDescription;
  String? _cachedTimestampDescription;

  @override
  void initState() {
    super.initState();
    _descriptionFuture = _getSDescription(widget.episode!.enclosureUrl);
  }

  @override
  void didUpdateWidget(covariant ShowNote oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episode?.enclosureUrl != widget.episode?.enclosureUrl) {
      _cachedRawDescription = null;
      _cachedTimestampDescription = null;
      _descriptionFuture = _getSDescription(widget.episode!.enclosureUrl);
    }
  }

  static String _escapeHtml(String text) {
    return text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  String _linkifyTextSegment(String segment) {
    return segment.replaceAllMapped(_timestampRegExp, (match) {
      final time = match.group(1)!;
      if (_getTimeStamp('#t=$time') == null) return match.group(0)!;
      return '<a rel="nofollow" href="#t=$time">$time</a>';
    });
  }

  String _withTimestamps(String rawDescription) {
    if (_cachedRawDescription == rawDescription &&
        _cachedTimestampDescription != null) {
      return _cachedTimestampDescription!;
    }
    if (rawDescription.contains('#t=')) {
      _cachedRawDescription = rawDescription;
      _cachedTimestampDescription = rawDescription;
      return rawDescription;
    }

    final buffer = StringBuffer();
    var lastIndex = 0;
    var anchorDepth = 0;

    for (final tagMatch in _htmlTagRegExp.allMatches(rawDescription)) {
      if (tagMatch.start > lastIndex) {
        final segment = rawDescription.substring(lastIndex, tagMatch.start);
        buffer.write(
          anchorDepth == 0 ? _linkifyTextSegment(segment) : segment,
        );
      }
      final tag = tagMatch.group(0)!;
      if (_anchorOpenRegExp.hasMatch(tag)) {
        anchorDepth++;
      } else if (_anchorCloseRegExp.hasMatch(tag) && anchorDepth > 0) {
        anchorDepth--;
      }
      buffer.write(tag);
      lastIndex = tagMatch.end;
    }

    if (lastIndex < rawDescription.length) {
      final tail = rawDescription.substring(lastIndex);
      buffer.write(anchorDepth == 0 ? _linkifyTextSegment(tail) : tail);
    }

    final result = buffer.toString();
    _cachedRawDescription = rawDescription;
    _cachedTimestampDescription = result;
    return result;
  }

  void _handleLinkOrAnchor(
    String? url,
    AudioPlayerNotifier audio,
    bool isPlayingThisEpisode,
  ) {
    if (url == null || url.isEmpty) return;
    if (url.startsWith('#t=')) {
      final seconds = _getTimeStamp(url);
      if (seconds != null) {
        if (isPlayingThisEpisode) {
          audio.seekTo(seconds * 1000);
        } else if (widget.episode != null) {
          audio.episodeLoad(widget.episode, startPosition: seconds * 1000);
        }
      }
    } else if (!url.startsWith('#')) {
      url.launchUrl;
    }
  }

  @override
  Widget build(BuildContext context) {
    final audio = context.read<AudioPlayerNotifier>();
    final s = context.s;
    return FutureBuilder<String>(
      future: _descriptionFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          );
        }
        final rawDescription = snapshot.data ?? '';
        if (rawDescription.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    Icons.notes_rounded,
                    size: 44,
                    color: context.onSurfaceVariant.withValues(alpha: 0.45),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.noShownote,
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
        return Selector<AudioPlayerNotifier, bool>(
          selector: (_, audio) => audio.episode == widget.episode,
          builder: (_, isPlayingThisEpisode, _) {
            final description = _withTimestamps(rawDescription);
            return Selector<SettingState, TextStyle>(
              selector: (_, settings) => settings.showNoteFontStyle,
              builder: (_, fontStyle, _) => SelectionArea(
                child: Html(
                  style: {
                    'html': Style.fromTextStyle(
                      fontStyle.copyWith(fontSize: 15, color: context.onSurface),
                    ).copyWith(
                      lineHeight: LineHeight.number(1.6),
                      padding: HtmlPaddings.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      margin: Margins.zero,
                    ),
                    'body': Style(margin: Margins.zero, padding: HtmlPaddings.zero),
                    'p': Style(margin: Margins.only(bottom: 12)),
                    'a': Style(
                      color: context.accentColor,
                      textDecoration: TextDecoration.underline,
                      textDecorationColor: context.accentColor.withValues(
                        alpha: 0.55,
                      ),
                    ),
                    'img': Style(
                      width: Width(100, Unit.percent),
                      margin: Margins.symmetric(vertical: 8),
                    ),
                    'blockquote': Style(
                      margin: Margins.symmetric(vertical: 10),
                      padding: HtmlPaddings.only(
                        left: 12,
                        top: 8,
                        right: 12,
                        bottom: 8,
                      ),
                      backgroundColor: context.surfaceContainerLow,
                      border: Border(
                        left: BorderSide(color: context.accentColor, width: 3),
                      ),
                    ),
                    'code': Style(
                      backgroundColor: context.surfaceContainerHigh,
                      color: context.onSurface,
                      fontFamily: 'monospace',
                      fontSize: FontSize(13.5),
                      padding: HtmlPaddings.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                    ),
                    'pre': Style(
                      backgroundColor: context.surfaceContainerHigh,
                      color: context.onSurface,
                      fontFamily: 'monospace',
                      fontSize: FontSize(13.5),
                      padding: HtmlPaddings.all(12),
                      margin: Margins.symmetric(vertical: 8),
                    ),
                    'hr': Style(
                      border: Border(
                        bottom: BorderSide(
                          color: context.outlineVariant,
                          width: 1,
                        ),
                      ),
                      margin: Margins.symmetric(vertical: 12),
                    ),
                  },
                  data: description,
                  onLinkTap: (url, _, _) =>
                      _handleLinkOrAnchor(url, audio, isPlayingThisEpisode),
                  onAnchorTap: (url, _, _) =>
                      _handleLinkOrAnchor(url, audio, isPlayingThisEpisode),
                ),
              ),
            );
          },
        );
      },
    );
  }

  int? _getTimeStamp(String url) {
    if (!url.startsWith('#t=')) return null;
    final time = url.substring(3).trim();
    final data = time.split(':');
    if (data.length == 3) {
      final h = int.tryParse(data[0]);
      final m = int.tryParse(data[1]);
      final s = int.tryParse(data[2]);
      if (h == null || m == null || s == null || m >= 60 || s >= 60) {
        return null;
      }
      return h * 3600 + m * 60 + s;
    } else if (data.length == 2) {
      final m = int.tryParse(data[0]);
      final s = int.tryParse(data[1]);
      if (m == null || s == null || s >= 60) {
        return null;
      }
      return m * 60 + s;
    }
    return null;
  }

  Future<String> _getSDescription(String url) async {
    final dbHelper = DBHelper();
    final raw = await dbHelper.getDescription(url);
    if (raw == null || raw.isEmpty) return '';
    var description = raw
        .replaceAll(_emptyParagraphRegExp, '')
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (description.isEmpty) return '';
    if (!description.contains('<')) {
      final linkList = linkify(
        description,
        options: const LinkifyOptions(humanize: false),
        linkifiers: const [UrlLinkifier(), EmailLinkifier()],
      );
      final buffer = StringBuffer();
      for (final element in linkList) {
        if (element is UrlElement) {
          buffer.write(
            '<a rel="nofollow" href="${_escapeHtml(element.url)}">${_escapeHtml(element.text)}</a>',
          );
        } else if (element is EmailElement) {
          final address = _escapeHtml(element.emailAddress);
          buffer.write(
            '<a rel="nofollow" href="mailto:$address">${_escapeHtml(element.text)}</a>',
          );
        } else {
          buffer.write(_escapeHtml(element.text).replaceAll('\n', '<br>'));
        }
      }
      description = buffer.toString();
      await dbHelper.saveEpisodeDes(url, description: description);
    }
    return description;
  }
}
