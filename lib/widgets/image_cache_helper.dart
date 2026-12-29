import 'package:flutter/widgets.dart';

import '../type/episodebrief.dart';
import '../type/podcastlocal.dart';

/// Computes a bounded physical pixel dimension for image decode caching
/// (`cacheWidth`, `memCacheWidth`, or [ResizeImage]) based on logical size
/// and device pixel ratio.
int cacheDimension(BuildContext context, double logicalSize) {
  if (!logicalSize.isFinite || logicalSize <= 0) return 128;
  final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
  return (logicalSize * dpr).round().clamp(1, 1024);
}

/// Returns a [ResizeImage]-wrapped provider for an [EpisodeBrief]'s avatar
/// sized to [logicalSize] logical pixels so full-resolution podcast artwork
/// is never decoded into memory for small thumbnails.
ImageProvider<Object> resizedEpisodeAvatar(
  EpisodeBrief episode,
  double logicalSize,
  BuildContext context,
) {
  final cachePx = cacheDimension(context, logicalSize);
  return ResizeImage.resizeIfNeeded(cachePx, null, episode.avatarImage);
}

/// Returns a [ResizeImage]-wrapped provider for a [PodcastLocal]'s avatar
/// sized to [logicalSize] logical pixels.
ImageProvider<Object> resizedPodcastAvatar(
  PodcastLocal podcast,
  double logicalSize,
  BuildContext context,
) {
  final cachePx = cacheDimension(context, logicalSize);
  return ResizeImage.resizeIfNeeded(cachePx, null, podcast.avatarImage);
}
