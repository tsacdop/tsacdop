import 'dart:io';

import 'package:flutter/material.dart';

import '../util/extension_helper.dart';

const AssetImage backupAvatarImage = AssetImage('assets/avatar_backup.png');

const Duration _fileExistsTtl = Duration(seconds: 30);
const int _maxFileCacheEntries = 512;
const int _maxColorCacheEntries = 256;

final Map<String, ({bool exists, int expiresAtMs, FileImage? image})>
    _fileExistsCache = {};
final Map<(String, Brightness), Color> _backgroundColorCache = {};
final Map<(int, Brightness), Color> _cardColorCache = {};
final Map<String, Color> _seedColorCache = {};

bool _isRemoteUrl(String path) {
  return path.startsWith('http://') || path.startsWith('https://');
}

/// Cached local-file existence check to avoid UI-thread `stat()` syscalls
/// during widget rebuilds and scrolling.
bool cachedLocalFileExists(String? path) {
  if (path == null || path.isEmpty || _isRemoteUrl(path)) return false;
  final nowMs = DateTime.now().millisecondsSinceEpoch;
  final cached = _fileExistsCache[path];
  if (cached != null && nowMs < cached.expiresAtMs) {
    return cached.exists;
  }
  final exists = File(path).existsSync();
  if (_fileExistsCache.length >= _maxFileCacheEntries) {
    _fileExistsCache.clear();
  }
  _fileExistsCache[path] = (
    exists: exists,
    expiresAtMs: nowMs + _fileExistsTtl.inMilliseconds,
    image: exists ? FileImage(File(path)) : null,
  );
  return exists;
}

/// Returns a cached [FileImage] for a local file path that exists.
FileImage cachedFileImage(String path) {
  final cached = _fileExistsCache[path];
  if (cached?.image != null) return cached!.image!;
  return FileImage(File(path));
}

/// Invalidates cached existence/image state for [path], or all entries if null.
void invalidateLocalFileExistsCache([String? path]) {
  if (path == null) {
    _fileExistsCache.clear();
  } else {
    _fileExistsCache.remove(path);
  }
}

Color cachedBackgroundColor(
  String? primaryColor,
  Brightness brightness,
  Color accentColor,
) {
  if (primaryColor == null || primaryColor.trim().isEmpty) {
    return accentColor;
  }
  final key = (primaryColor, brightness);
  final cached = _backgroundColorCache[key];
  if (cached != null) return cached;
  final color = brightness == Brightness.light
      ? primaryColor.colorizedark()
      : primaryColor.colorizeLight();
  if (_backgroundColorCache.length >= _maxColorCacheEntries) {
    _backgroundColorCache.clear();
  }
  _backgroundColorCache[key] = color;
  return color;
}

Color _deriveCardColor(Color seedColor, Brightness brightness) {
  final hsl = HSLColor.fromColor(seedColor);
  final isChromatic = hsl.saturation > 0.12;
  final tuned = hsl
      .withSaturation(
        isChromatic ? (hsl.saturation * 1.15).clamp(0.25, 0.85) : hsl.saturation,
      )
      .withLightness(0.48)
      .toColor();
  if (brightness == Brightness.light) {
    final alpha = isChromatic ? 0.24 : 0.18;
    return Color.alphaBlend(tuned.withValues(alpha: alpha), Colors.white);
  }
  final alpha = isChromatic ? 0.34 : 0.24;
  return Color.alphaBlend(
    tuned.withValues(alpha: alpha),
    const Color(0xFF14161A),
  );
}

Color cachedCardColor(
  String? primaryColor,
  Brightness brightness,
  Color accentColor,
) {
  final Color seedColor;
  if (primaryColor == null || primaryColor.trim().isEmpty) {
    seedColor = accentColor;
  } else {
    final cachedSeed = _seedColorCache[primaryColor];
    if (cachedSeed != null) {
      seedColor = cachedSeed;
    } else {
      seedColor = primaryColor.colorizedark();
      if (_seedColorCache.length >= _maxColorCacheEntries) {
        _seedColorCache.clear();
      }
      _seedColorCache[primaryColor] = seedColor;
    }
  }
  final key = (seedColor.toARGB32(), brightness);
  final cached = _cardColorCache[key];
  if (cached != null) return cached;
  final color = _deriveCardColor(seedColor, brightness);
  if (_cardColorCache.length >= _maxColorCacheEntries) {
    _cardColorCache.clear();
  }
  _cardColorCache[key] = color;
  return color;
}
