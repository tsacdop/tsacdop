import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher_string.dart';

import '../generated/l10n.dart';

extension ContextExtension on BuildContext {
  ColorScheme get colorScheme => Theme.of(this).colorScheme;
  Color get accentColor => colorScheme.primary;
  Color get primaryColor => brightness == Brightness.light
      ? colorScheme.surfaceContainerLowest
      : colorScheme.surfaceContainerLow;
  Color get priamryContainer => colorScheme.primaryContainer;
  Color get onPrimary => colorScheme.onPrimary;
  Color get background => colorScheme.surface;
  Color get surfaceContainer => colorScheme.surfaceContainer;
  Color get surfaceContainerLow => colorScheme.surfaceContainerLow;
  Color get surfaceContainerHigh => colorScheme.surfaceContainerHigh;
  Color get surfaceContainerHighest => colorScheme.surfaceContainerHighest;
  Color get onSurface => colorScheme.onSurface;
  Color get onSurfaceVariant => colorScheme.onSurfaceVariant;
  Color get outlineVariant => colorScheme.outlineVariant;
  Color get tertiary => colorScheme.tertiary;
  Color get tertiaryContainer => colorScheme.tertiaryContainer;
  Color get onTertiary => colorScheme.onTertiary;
  Color get secondary => colorScheme.secondary;
  Color get onsecondary => colorScheme.onSecondary;
  Color get error => colorScheme.error;
  Color get primaryColorDark => colorScheme.surfaceContainerHighest;
  Color get textColor => colorScheme.onSurface;
  Color get dialogBackgroundColor =>
      Theme.of(this).dialogTheme.backgroundColor ??
      colorScheme.surfaceContainerHigh;
  Brightness get brightness => Theme.of(this).brightness;
  Brightness get iconBrightness =>
      brightness == Brightness.dark ? Brightness.light : Brightness.dark;
  double get width => MediaQuery.of(this).size.width;
  double get height => MediaQuery.of(this).size.height;
  double get paddingTop => MediaQuery.of(this).padding.top;
  TextTheme get textTheme => Theme.of(this).textTheme;
  SystemUiOverlayStyle get overlay => SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: iconBrightness,
    statusBarBrightness: brightness,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: iconBrightness,
    systemNavigationBarContrastEnforced: false,
  );
  S get s => S.of(this);
}

extension IntExtension on int {
  String toDate(BuildContext context) {
    final s = context.s;
    final date = DateTime.fromMillisecondsSinceEpoch(this, isUtc: true);
    final difference = DateTime.now().toUtc().difference(date);
    if (difference.inMinutes < 30) {
      return s.minsAgo(difference.inMinutes);
    } else if (difference.inMinutes < 60) {
      return s.hoursAgo(0);
    } else if (difference.inHours < 24) {
      return s.hoursAgo(difference.inHours);
    } else if (difference.inDays < 7) {
      return s.daysAgo(difference.inDays);
    } else {
      return DateFormat.yMMMd().format(
        DateTime.fromMillisecondsSinceEpoch(this, isUtc: true).toLocal(),
      );
    }
  }

  String get toTime =>
      '${(this ~/ 60).toString().padLeft(2, '0')}:${(truncate() % 60).toString().padLeft(2, '0')}';

  String toInterval(BuildContext context) {
    if (isNegative) return '';
    final s = context.s;
    var interval = Duration(milliseconds: this);
    if (interval.inHours <= 48) {
      return s.publishedDaily;
    } else if (interval.inDays > 2 && interval.inDays <= 14) {
      return s.publishedWeekly;
    } else if (interval.inDays > 14 && interval.inDays < 60) {
      return s.publishedMonthly;
    } else {
      return s.publishedYearly;
    }
  }
}

extension StringExtension on String {
  Future get launchUrl async {
    if (await canLaunchUrlString(this)) {
      await launchUrlString(this);
    } else {
      developer.log('Could not launch $this');
      Fluttertoast.showToast(
        msg: '$this Invalid Link',
        gravity: ToastGravity.TOP,
      );
    }
  }

  Color colorizedark() {
    Color c;
    final color = _rgbValues() ?? const <int>[0, 150, 136];
    if (color[0] > 200 && color[1] > 200 && color[2] > 200) {
      c = Color.fromRGBO(255 - color[0], 255 - color[1], 255 - color[2], 1.0);
    } else {
      c = Color.fromRGBO(
        color[0],
        color[1] > 200 ? 190 : color[1],
        color[2] > 200 ? 190 : color[2],
        1,
      );
    }
    return c;
  }

  Color colorizeLight() {
    Color c;
    final color = _rgbValues() ?? const <int>[0, 150, 136];
    if (color[0] < 50 && color[1] < 50 && color[2] < 50) {
      c = Color.fromRGBO(255 - color[0], 255 - color[1], 255 - color[2], 1.0);
    } else {
      c = Color.fromRGBO(
        color[0] < 50 ? 100 : color[0],
        color[1] < 50 ? 100 : color[1],
        color[2] < 50 ? 100 : color[2],
        1.0,
      );
    }
    return c;
  }

  List<int>? _rgbValues() {
    try {
      final decoded = json.decode(this);
      if (decoded is! List || decoded.length < 3) return null;

      final values = <int>[];
      for (final component in decoded.take(3)) {
        if (component is! num) return null;
        values.add(component.round().clamp(0, 255));
      }
      return values;
    } on FormatException {
      return null;
    }
  }
}
