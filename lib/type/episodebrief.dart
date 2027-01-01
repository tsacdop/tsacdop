import 'package:cached_network_image/cached_network_image.dart';
import 'package:equatable/equatable.dart';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import '../util/extension_helper.dart';
import 'media_cache.dart';

class EpisodeBrief extends Equatable {
  final String? title;
  final String description;
  final int? pubDate;
  final int? enclosureLength;
  final String enclosureUrl;
  final String? feedTitle;
  final String? primaryColor;
  final int? liked;
  final String? downloaded;
  final int? duration;
  final int? explicit;
  final String? imagePath;
  final String? mediaId;
  final int? isNew;
  final int? skipSecondsStart;
  final int? skipSecondsEnd;
  final int? downloadDate;
  final String? episodeImage;
  final String? chapterLink;
  const EpisodeBrief(
    this.title,
    this.enclosureUrl,
    this.enclosureLength,
    this.pubDate,
    this.feedTitle,
    this.primaryColor,
    this.duration,
    this.explicit,
    this.imagePath,
    this.isNew, {
    this.mediaId,
    this.liked,
    this.downloaded,
    this.skipSecondsStart,
    this.skipSecondsEnd,
    this.description = '',
    this.downloadDate = 0,
    this.chapterLink = '',
    this.episodeImage = '',
  });

  MediaItem toMediaItem() {
    final artUri = (imagePath != null && imagePath!.isNotEmpty)
        ? Uri.file(imagePath!)
        : (episodeImage != null && episodeImage!.isNotEmpty
            ? Uri.tryParse(episodeImage!)
            : null);
    return MediaItem(
      id: mediaId!,
      title: title!,
      artist: feedTitle,
      album: feedTitle,
      duration: Duration.zero,
      artUri: artUri,
      extras: {
        'skipSecondsStart': skipSecondsStart,
        'skipSecondsEnd': skipSecondsEnd,
        if (primaryColor != null) 'primaryColor': primaryColor,
        if (duration != null) 'durationSeconds': duration,
      },
    );
  }

  ImageProvider get avatarImage {
    final localImage = imagePath;
    if (cachedLocalFileExists(localImage)) {
      return cachedFileImage(localImage!);
    }
    final epImage = episodeImage;
    if (cachedLocalFileExists(epImage)) {
      return cachedFileImage(epImage!);
    }
    if (epImage != null && epImage.isNotEmpty) {
      return CachedNetworkImageProvider(epImage);
    }
    return backupAvatarImage;
  }

  Color backgroudColor(BuildContext context) {
    return cachedBackgroundColor(
      primaryColor,
      context.brightness,
      context.accentColor,
    );
  }

  Color cardColor(BuildContext context) {
    return cachedCardColor(
      primaryColor,
      context.brightness,
      context.accentColor,
    );
  }

  EpisodeBrief copyWith({String? mediaId}) => EpisodeBrief(
    title,
    enclosureUrl,
    enclosureLength,
    pubDate,
    feedTitle,
    primaryColor,
    duration,
    explicit,
    imagePath,
    isNew,
    mediaId: mediaId ?? this.mediaId,
    downloaded: downloaded,
    skipSecondsStart: skipSecondsStart,
    skipSecondsEnd: skipSecondsEnd,
    description: description,
    downloadDate: downloadDate,
  );

  @override
  List<Object?> get props => [enclosureUrl, title];
}
