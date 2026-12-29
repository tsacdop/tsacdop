//Forked from https://github.com/cdharris/flutter_duration_picker
//Copyright https://github.com/cdharris
//License MIT https://github.com/cdharris/flutter_duration_picker/blob/master/LICENSE

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

const Duration _kDialAnimateDuration = Duration(milliseconds: 200);

const double _kDurationPickerWidthPortrait = 328.0;
const double _kDurationPickerWidthLandscape = 512.0;

const double _kDurationPickerHeightPortrait = 380.0;
const double _kDurationPickerHeightLandscape = 304.0;

const double _kTwoPi = 2 * math.pi;
const double _kPiByTwo = math.pi / 2;

const double _kCircleTop = _kPiByTwo;

class _DialPainter extends CustomPainter {
  const _DialPainter({
    required this.context,
    required this.labels,
    required this.backgroundColor,
    required this.innerColor,
    required this.accentColor,
    required this.onAccentColor,
    required this.theta,
    required this.textDirection,
    required this.selectedValue,
    required this.pct,
    required this.multiplier,
    required this.secondHand,
  });

  final List<TextPainter> labels;
  final Color backgroundColor;
  final Color innerColor;
  final Color accentColor;
  final Color onAccentColor;
  final double theta;
  final TextDirection textDirection;
  final int? selectedValue;
  final BuildContext context;

  final double pct;
  final int multiplier;
  final int secondHand;

  @override
  void paint(Canvas canvas, Size size) {
    const epsilon = .001;
    const sweep = _kTwoPi - epsilon;
    const startAngle = -math.pi / 2.0;

    const handleRadius = 12.0;
    const outerPadding = 8.0;
    final radius = math.max(24.0, size.shortestSide / 2.0 - outerPadding);
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final trackWidth = math.max(12.0, radius * 0.14);
    final innerRadius = math.max(12.0, radius - trackWidth);
    final trackCenterRadius = radius - trackWidth / 2.0;

    final pctTheta = (0.25 - (theta % _kTwoPi) / _kTwoPi) % 1.0;

    // Draw the background outer track ring
    canvas.drawCircle(center, radius, Paint()..color = backgroundColor);

    // Draw a subtle translucent ring for each completed minute
    for (var i = 0; i < multiplier; i = i + 1) {
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = accentColor.withValues(alpha: (i == 0) ? 0.22 : 0.08),
      );
    }

    // Draw the inner background face
    canvas.drawCircle(center, innerRadius, Paint()..color = innerColor);

    // Get the offset point for an angle value of theta and distance r
    Offset getOffsetForTheta(double angle, double r) {
      return center + Offset(r * math.cos(angle), -r * math.sin(angle));
    }

    // Draw elapsed arc along the outer track before painting handle
    final elapsedPainter = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = accentColor.withValues(alpha: 0.45)
      ..isAntiAlias = true
      ..strokeWidth = trackWidth;

    if (pctTheta > 0.001) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: trackCenterRadius),
        startAngle,
        sweep * pctTheta,
        false,
        elapsedPainter,
      );
    }

    // Draw the handle AFTER the elapsed arc so there is no seam
    final handlePoint = getOffsetForTheta(theta, trackCenterRadius);
    canvas.drawCircle(
      handlePoint,
      handleRadius,
      Paint()
        ..color = accentColor
        ..isAntiAlias = true,
    );
    canvas.drawCircle(
      handlePoint,
      4.0,
      Paint()
        ..color = onAccentColor
        ..isAntiAlias = true,
    );

    // Paint the tick labels cleanly inside the inner circle
    final labelRadius = math.max(12.0, innerRadius - 18.0);
    final labelThetaIncrement = -_kTwoPi / labels.length;
    var labelTheta = _kPiByTwo;
    for (final label in labels) {
      final labelOffset = Offset(-label.width / 2.0, -label.height / 2.0);
      label.paint(
        canvas,
        getOffsetForTheta(labelTheta, labelRadius) + labelOffset,
      );
      labelTheta += labelThetaIncrement;
    }

    // Draw centered duration readout with clean vertical spacing
    final theme = Theme.of(context);
    final minutes = (multiplier == 0) ? '' : '${multiplier}m ';
    final valueText = '$minutes$secondHand';
    final valueFontSize = math.min(radius * 0.24, 24.0);
    final unitFontSize = math.min(radius * 0.13, 13.0);

    final textDurationValuePainter = TextPainter(
      textAlign: TextAlign.center,
      text: TextSpan(
        text: valueText,
        style: theme.textTheme.headlineMedium?.copyWith(
          fontSize: valueFontSize,
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      textDirection: textDirection,
    )..layout();

    final textUnitPainter = TextPainter(
      textAlign: TextAlign.center,
      text: TextSpan(
        text: 'sec',
        style: theme.textTheme.bodyMedium?.copyWith(
          fontSize: unitFontSize,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      textDirection: textDirection,
    )..layout();

    const spacing = 4.0;
    final totalHeight =
        textDurationValuePainter.height + spacing + textUnitPainter.height;
    final valueTop = center.dy - totalHeight / 2.0;

    textDurationValuePainter.paint(
      canvas,
      Offset(center.dx - textDurationValuePainter.width / 2.0, valueTop),
    );
    textUnitPainter.paint(
      canvas,
      Offset(
        center.dx - textUnitPainter.width / 2.0,
        valueTop + textDurationValuePainter.height + spacing,
      ),
    );
  }

  @override
  bool shouldRepaint(_DialPainter oldPainter) {
    return oldPainter.labels != labels ||
        oldPainter.backgroundColor != backgroundColor ||
        oldPainter.innerColor != innerColor ||
        oldPainter.accentColor != accentColor ||
        oldPainter.onAccentColor != onAccentColor ||
        oldPainter.theta != theta ||
        oldPainter.multiplier != multiplier ||
        oldPainter.secondHand != secondHand;
  }
}

class _Dial extends StatefulWidget {
  const _Dial({
    required this.duration,
    required this.onChanged,
    this.snapToMins = 1.0,
  });

  final Duration duration;
  final ValueChanged<Duration>? onChanged;

  /// The resolution of mins of the dial, i.e. if snapToMins = 5.0, only durations of 5min intervals will be selectable.
  final double? snapToMins;
  @override
  _DialState createState() => _DialState();
}

class _DialState extends State<_Dial> with SingleTickerProviderStateMixin {
  @override
  void initState() {
    super.initState();
    _thetaController = AnimationController(
      vsync: this,
      duration: _kDialAnimateDuration,
    );
    _thetaTween = Tween<double>(begin: _getThetaForDuration(widget.duration));
    _theta = _thetaTween!.animate(
      CurvedAnimation(parent: _thetaController!, curve: Curves.fastOutSlowIn),
    )..addListener(() => setState(() {}));
    _thetaController!.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _minutes = _minuteHand(_turningAngle);
        _seconds = _secondHand(_turningAngle);
        setState(() {});
      }
    });

    _turningAngle = _kPiByTwo - widget.duration.inSeconds / 60.0 * _kTwoPi;
    _minutes = _minuteHand(_turningAngle);
    _seconds = _secondHand(_turningAngle);
  }

  @override
  void didUpdateWidget(_Dial oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration && !_dragging) {
      _turningAngle = math.min(
        _kPiByTwo,
        _kPiByTwo - widget.duration.inSeconds / 60.0 * _kTwoPi,
      );
      _minutes = _minuteHand(_turningAngle);
      _seconds = _secondHand(_turningAngle);
      _animateTo(_getThetaForDuration(widget.duration));
    }
  }

  late ThemeData themeData;
  MaterialLocalizations? localizations;
  MediaQueryData? media;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    assert(debugCheckHasMediaQuery(context));
    themeData = Theme.of(context);
    localizations = MaterialLocalizations.of(context);
    media = MediaQuery.of(context);
  }

  @override
  void dispose() {
    _thetaController!.dispose();
    super.dispose();
  }

  Tween<double>? _thetaTween;
  late Animation<double> _theta;
  AnimationController? _thetaController;

  final double _pct = 0.0;
  int _seconds = 0;
  bool _dragging = false;
  int _minutes = 0;
  double _turningAngle = 0.0;

  static double _nearest(double target, double a, double b) {
    return ((target - a).abs() < (target - b).abs()) ? a : b;
  }

  void _animateTo(double targetTheta) {
    final currentTheta = _theta.value;
    var beginTheta = _nearest(
      targetTheta,
      currentTheta,
      currentTheta + _kTwoPi,
    );
    beginTheta = _nearest(targetTheta, beginTheta, currentTheta - _kTwoPi);
    _thetaTween!
      ..begin = beginTheta
      ..end = targetTheta;
    _thetaController!
      ..value = 0.0
      ..forward();
  }

  double _getThetaForDuration(Duration duration) {
    return (_kPiByTwo - (duration.inSeconds % 60) / 60.0 * _kTwoPi) % _kTwoPi;
  }

  Duration _notifyOnChangedIfNeeded() {
    _minutes = _minuteHand(_turningAngle);
    _seconds = _secondHand(_turningAngle);

    final d = _angleToDuration(_turningAngle);
    widget.onChanged?.call(d);
    return d;
  }

  void _updateThetaForPan() {
    setState(() {
      final offset = _position! - _center!;
      final angle = (math.atan2(offset.dx, offset.dy) - _kPiByTwo) % _kTwoPi;

      // Stop accidental abrupt CCW pans past 0s when on the first turn.
      if (angle >= _kCircleTop &&
          _theta.value <= _kCircleTop &&
          _theta.value >= 0.1 &&
          _minutes == 0) {
        return;
      }

      _thetaTween!
        ..begin = angle
        ..end = angle;
    });
  }

  Offset? _position;
  Offset? _center;

  void _handlePanStart(DragStartDetails details) {
    assert(!_dragging);
    _dragging = true;
    _thetaController?.stop();
    final RenderBox box = context.findRenderObject() as RenderBox;
    _position = box.globalToLocal(details.globalPosition);
    _center = box.size.center(Offset.zero);
    _notifyOnChangedIfNeeded();
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    final oldTheta = _theta.value;
    _position = _position! + details.delta;
    _updateThetaForPan();
    final newTheta = _theta.value;
    _updateTurningAngle(oldTheta, newTheta);
    if (_turningAngle >= _kPiByTwo) {
      setState(() {
        _thetaTween!
          ..begin = _kPiByTwo
          ..end = _kPiByTwo;
      });
    }
    _notifyOnChangedIfNeeded();
  }

  int _minuteHand(double angle) {
    return math.max(0, _angleToDuration(angle).inMinutes);
  }

  int _secondHand(double angle) {
    final total = math.max(0.0, _angleToSeconds(angle));
    return (total % 60.0).toInt();
  }

  Duration _angleToDuration(double angle) {
    return _secondToDuration(math.max(0.0, _angleToSeconds(angle)));
  }

  Duration _secondToDuration(double seconds) {
    final clamped = math.max(0.0, seconds);
    return Duration(
      minutes: (clamped ~/ 60).toInt(),
      seconds: (clamped % 60.0).toInt(),
    );
  }

  double _angleToSeconds(double angle) {
    final dialAngle = _kPiByTwo - angle;
    return dialAngle / _kTwoPi * 60.0;
  }

  void _updateTurningAngle(double oldTheta, double newTheta) {
    double delta;
    if (newTheta > 1.5 * math.pi && oldTheta < 0.5 * math.pi) {
      delta = -((_kTwoPi - newTheta) + oldTheta);
    } else if (newTheta < 0.5 * math.pi && oldTheta > 1.5 * math.pi) {
      delta = (_kTwoPi - oldTheta) + newTheta;
    } else {
      delta = newTheta - oldTheta;
    }
    _turningAngle = math.min(_kPiByTwo, _turningAngle + delta);
  }

  void _handlePanEnd(DragEndDetails details) {
    assert(_dragging);
    _dragging = false;
    _position = null;
    _center = null;
  }

  void _handleTapUp(TapUpDetails details) {
    final RenderBox box = context.findRenderObject() as RenderBox;
    _position = box.globalToLocal(details.globalPosition);
    _center = box.size.center(Offset.zero);
    final offset = _position! - _center!;
    final targetTheta =
        (math.atan2(offset.dx, offset.dy) - _kPiByTwo) % _kTwoPi;
    final tappedSeconds = ((0.25 - targetTheta / _kTwoPi) % 1.0) * 60.0;
    final totalSeconds = (_minutes * 60.0) + tappedSeconds;
    _turningAngle = math.min(
      _kPiByTwo,
      _kPiByTwo - (totalSeconds / 60.0) * _kTwoPi,
    );
    _notifyOnChangedIfNeeded();
    _animateTo(targetTheta);
    _dragging = false;
    _position = null;
    _center = null;
  }

  List<TextPainter> _buildSeconds(TextTheme textTheme, Color labelColor) {
    final style = textTheme.labelMedium?.copyWith(
      color: labelColor,
      fontWeight: FontWeight.w500,
    );

    const secondsMarkerValues = <Duration>[
      Duration(seconds: 0),
      Duration(seconds: 5),
      Duration(seconds: 10),
      Duration(seconds: 15),
      Duration(seconds: 20),
      Duration(seconds: 25),
      Duration(seconds: 30),
      Duration(seconds: 35),
      Duration(seconds: 40),
      Duration(seconds: 45),
      Duration(seconds: 50),
      Duration(seconds: 55),
    ];

    final labels = <TextPainter>[];
    for (final duration in secondsMarkerValues) {
      final painter = TextPainter(
        text: TextSpan(style: style, text: duration.inSeconds.toString()),
        textDirection: TextDirection.ltr,
      )..layout();
      labels.add(painter);
    }
    return labels;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final backgroundColor = colorScheme.surfaceContainerHigh;
    final innerColor = theme.brightness == Brightness.light
        ? colorScheme.surfaceContainerLowest
        : colorScheme.surfaceContainerLow;

    int? selectedDialValue;
    _minutes = _minuteHand(_turningAngle);
    _seconds = _secondHand(_turningAngle);

    return GestureDetector(
      excludeFromSemantics: true,
      onPanStart: _handlePanStart,
      onPanUpdate: _handlePanUpdate,
      onPanEnd: _handlePanEnd,
      onTapUp: _handleTapUp,
      child: CustomPaint(
        painter: _DialPainter(
          pct: _pct,
          multiplier: _minutes,
          secondHand: _seconds,
          context: context,
          selectedValue: selectedDialValue,
          labels: _buildSeconds(theme.textTheme, colorScheme.onSurfaceVariant),
          backgroundColor: backgroundColor,
          innerColor: innerColor,
          accentColor: colorScheme.primary,
          onAccentColor: colorScheme.onPrimary,
          theta: _theta.value,
          textDirection: Directionality.of(context),
        ),
      ),
    );
  }
}

/// A duration picker designed to appear inside a popup dialog.
class _DurationPickerDialog extends StatefulWidget {
  const _DurationPickerDialog({required this.initialTime, this.snapToMins});

  final Duration initialTime;
  final double? snapToMins;

  @override
  _DurationPickerDialogState createState() => _DurationPickerDialogState();
}

class _DurationPickerDialogState extends State<_DurationPickerDialog> {
  @override
  void initState() {
    super.initState();
    _selectedDuration = widget.initialTime;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    localizations = MaterialLocalizations.of(context);
  }

  Duration? get selectedDuration => _selectedDuration;
  Duration? _selectedDuration;

  late MaterialLocalizations localizations;

  void _handleTimeChanged(Duration value) {
    setState(() {
      _selectedDuration = value;
    });
  }

  void _handleCancel() {
    Navigator.pop(context);
  }

  void _handleOk() {
    Navigator.pop(context, _selectedDuration);
  }

  @override
  Widget build(BuildContext context) {
    assert(debugCheckHasMediaQuery(context));
    final theme = Theme.of(context);

    final Widget picker = Padding(
      padding: const EdgeInsets.all(16.0),
      child: AspectRatio(
        aspectRatio: 1.0,
        child: _Dial(
          duration: _selectedDuration!,
          onChanged: _handleTimeChanged,
          snapToMins: widget.snapToMins,
        ),
      ),
    );

    final Widget actions = Padding(
      padding: const EdgeInsets.only(right: 12.0, bottom: 8.0, left: 12.0),
      child: OverflowBar(
        alignment: MainAxisAlignment.end,
        spacing: 8.0,
        children: <Widget>[
          TextButton(
            onPressed: _handleCancel,
            child: Text(
              localizations.cancelButtonLabel,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: _handleOk,
            child: Text(
              localizations.okButtonLabel,
              style: TextStyle(color: theme.colorScheme.primary),
            ),
          ),
        ],
      ),
    );

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.0)),
      clipBehavior: Clip.antiAlias,
      backgroundColor:
          theme.dialogTheme.backgroundColor ??
          theme.colorScheme.surfaceContainerHigh,
      child: OrientationBuilder(
        builder: (context, orientation) {
          final Widget pickerAndActions = Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Expanded(child: picker),
              actions,
            ],
          );

          switch (orientation) {
            case Orientation.portrait:
              return SizedBox(
                width: _kDurationPickerWidthPortrait,
                height: _kDurationPickerHeightPortrait,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[Expanded(child: pickerAndActions)],
                ),
              );
            case Orientation.landscape:
              return SizedBox(
                width: _kDurationPickerWidthLandscape,
                height: _kDurationPickerHeightLandscape,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[Flexible(child: pickerAndActions)],
                ),
              );
          }
        },
      ),
    );
  }
}

/// Shows a dialog containing the duration picker.
Future<Duration?> showDurationPicker({
  required BuildContext context,
  required Duration initialTime,
  double? snapToMins,
}) async {
  return await showDialog<Duration>(
    context: context,
    builder: (context) =>
        _DurationPickerDialog(initialTime: initialTime, snapToMins: snapToMins),
  );
}

class DurationPicker extends StatelessWidget {
  final Duration duration;
  final ValueChanged<Duration>? onChange;
  final double? snapToMins;

  final double? width;
  final double? height;

  const DurationPicker({
    this.duration = const Duration(minutes: 0),
    required this.onChange,
    this.snapToMins,
    this.width,
    this.height,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width ?? _kDurationPickerWidthPortrait / 1.5,
      height: height ?? _kDurationPickerHeightPortrait / 1.5,
      child: _Dial(
        duration: duration,
        onChanged: onChange,
        snapToMins: snapToMins,
      ),
    );
  }
}
