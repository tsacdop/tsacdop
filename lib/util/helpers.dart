import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

String? _cachedDateFormatLocale;
DateFormat? _cachedDateFormat;

Future<ui.Image> getImageFromProvider(ImageProvider imageProvider) async {
  final ImageStream stream = imageProvider.resolve(
    const ImageConfiguration(devicePixelRatio: 1.0),
  );
  final Completer<ui.Image> imageCompleter = Completer<ui.Image>();
  late ImageStreamListener listener;
  listener = ImageStreamListener(
    (ImageInfo info, bool synchronousCall) {
      stream.removeListener(listener);
      if (!imageCompleter.isCompleted) {
        imageCompleter.complete(info.image);
      }
    },
    onError: (Object exception, StackTrace? stackTrace) {
      stream.removeListener(listener);
      if (!imageCompleter.isCompleted) {
        imageCompleter.completeError(exception, stackTrace);
      }
    },
  );
  stream.addListener(listener);
  return imageCompleter.future;
}

String formateDate(int timeStamp) {
  final locale = Intl.getCurrentLocale();
  if (_cachedDateFormat == null || _cachedDateFormatLocale != locale) {
    _cachedDateFormatLocale = locale;
    _cachedDateFormat = DateFormat.yMMMd();
  }
  return _cachedDateFormat!.format(
    DateTime.fromMillisecondsSinceEpoch(timeStamp),
  );
}
