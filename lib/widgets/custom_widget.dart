import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../type/episodebrief.dart';
import '../util/extension_helper.dart';
import 'episodegrid.dart';
import 'image_cache_helper.dart';

const kTwoPi = math.pi * 2;
const kPi = math.pi;
const kHalfPi = math.pi / 2;

//Layout change indicator
class LayoutPainter extends CustomPainter {
  double? scale;
  Color? color;
  LayoutPainter(this.scale, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const strokeWidth = 1.4;
    final paint = Paint()
      ..color = color ?? Colors.grey
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final s = scale ?? 0.0;
    final count = s >= 2.0 ? 1 : (s >= 0.5 ? 2 : 3);
    final inset = strokeWidth / 2;
    final usableWidth = (size.width - strokeWidth).clamp(0.0, size.width);
    final usableHeight = (size.height - strokeWidth).clamp(0.0, size.height);
    final gap = count > 1 ? (size.width * 0.1).clamp(2.0, 4.0) : 0.0;
    final rectWidth = (usableWidth - gap * (count - 1)) / count;
    final radius = Radius.circular((usableHeight * 0.25).clamp(1.5, 3.0));

    for (var i = 0; i < count; i++) {
      final left = inset + i * (rectWidth + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, inset, rectWidth, usableHeight),
          radius,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(LayoutPainter oldDelegate) {
    return oldDelegate.scale != scale || oldDelegate.color != color;
  }
}

/// Multi select button.
class MultiSelectPainter extends CustomPainter {
  Color color;
  MultiSelectPainter({required this.color});
  @override
  void paint(Canvas canvas, Size size) {
    var paint = Paint()
      ..color = color
      ..strokeWidth = 1.0
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round;
    final x = size.width / 2;
    final y = size.height / 2;
    var path = Path();
    path.moveTo(0, 0);
    path.lineTo(x, 0);
    path.lineTo(x, y * 2);
    path.lineTo(x * 2, y * 2);
    path.lineTo(x * 2, y);
    path.lineTo(0, y);
    path.lineTo(0, 0);
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(MultiSelectPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

//Dark sky used in sleep timer
class StarSky extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    Offset normalize(Offset p) =>
        Offset(p.dx / 450.0 * size.width, p.dy / 270.0 * size.height);

    final points = [
      const Offset(50, 100),
      const Offset(150, 75),
      const Offset(250, 250),
      const Offset(130, 200),
      const Offset(270, 150),
    ].map(normalize).toList();
    final pisces = [
      const Offset(9, 4),
      const Offset(11, 5),
      const Offset(7, 6),
      const Offset(10, 7),
      const Offset(8, 8),
      const Offset(9, 13),
      const Offset(12, 17),
      const Offset(5, 19),
      const Offset(7, 19),
    ].map((e) => normalize(e * 10)).toList();
    final orion = [
      const Offset(3, 1),
      const Offset(6, 1),
      const Offset(1, 4),
      const Offset(2, 4),
      const Offset(2, 7),
      const Offset(10, 8),
      const Offset(3, 10),
      const Offset(8, 10),
      const Offset(19, 11),
      const Offset(11, 13),
      const Offset(18, 14),
      const Offset(5, 19),
      const Offset(7, 19),
      const Offset(9, 18),
      const Offset(15, 19),
      const Offset(16, 18),
      const Offset(2, 25),
      const Offset(10, 26),
    ].map((e) => normalize(Offset(e.dx * 10 + 250, e.dy * 10))).toList();

    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    final fullPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.butt
      ..style = PaintingStyle.fill;
    void drawStar(Offset center, double radius) {
      canvas.drawCircle(center, radius, paint);
      final path = Path()
        ..addOval(Rect.fromCircle(center: center, radius: radius * 2));
      canvas.drawShadow(path.shift(const Offset(0, -6)), Colors.white, 6, true);
    }

    void drawBigStar(Offset center, double radius) {
      final path = Path();
      path.moveTo(center.dx - radius * 1.5, center.dy);
      path.quadraticBezierTo(
        center.dx - radius * 0.2,
        center.dy - radius * 0.2,
        center.dx,
        center.dy - radius * 2,
      );
      path.quadraticBezierTo(
        center.dx + radius * 0.2,
        center.dy - radius * 0.2,
        center.dx + radius * 1.5,
        center.dy,
      );
      path.quadraticBezierTo(
        center.dx + radius * 0.2,
        center.dy + radius * 0.2,
        center.dx,
        center.dy + radius * 2,
      );
      path.quadraticBezierTo(
        center.dx - radius * 0.2,
        center.dy + radius * 0.2,
        center.dx - radius * 1.5,
        center.dy,
      );
      path.close();

      canvas.drawPath(path, fullPaint);
      canvas.drawShadow(
        path.shift(const Offset(0, -6)),
        Colors.white,
        10,
        true,
      );
    }

    for (final center in pisces) {
      drawStar(center, 2);
    }
    for (final center in orion) {
      drawStar(center, 2);
    }
    for (final center in points) {
      drawBigStar(center, 4);
      drawStar(center, 2);
    }
  }

  @override
  bool shouldRepaint(StarSky oldDelegate) {
    return false;
  }
}

//Listened indicator
class ListenedPainter extends CustomPainter {
  final Color? _color;
  double stroke;
  ListenedPainter(this._color, {this.stroke = 1.0});
  @override
  void paint(Canvas canvas, Size size) {
    var paint = Paint()
      ..color = _color!
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    var path = Path();
    path.moveTo(size.width / 6, size.height * 3 / 8);
    path.lineTo(size.width / 6, size.height * 5 / 8);
    path.moveTo(size.width / 3, size.height / 4);
    path.lineTo(size.width / 3, size.height * 3 / 4);
    path.moveTo(size.width / 2, size.height / 8);
    path.lineTo(size.width / 2, size.height * 7 / 8);
    path.moveTo(size.width * 5 / 6, size.height * 3 / 8);
    path.lineTo(size.width * 5 / 6, size.height * 5 / 8);
    path.moveTo(size.width * 2 / 3, size.height / 4);
    path.lineTo(size.width * 2 / 3, size.height * 3 / 4);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(ListenedPainter oldDelegate) {
    return oldDelegate._color != _color || oldDelegate.stroke != stroke;
  }
}

//Listened Completely indicator
class ListenedAllPainter extends CustomPainter {
  final Color? color;
  final double stroke;
  ListenedAllPainter(this.color, {this.stroke = 1.0});
  @override
  void paint(Canvas canvas, Size size) {
    var paint = Paint()
      ..color = color!
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    var path = Path();
    path.moveTo(size.width / 6, size.height * 3 / 8);
    path.lineTo(size.width / 6, size.height * 5 / 8);
    path.moveTo(size.width / 3, size.height / 4);
    path.lineTo(size.width / 3, size.height * 3 / 4);
    path.moveTo(size.width / 2, size.height * 3 / 8);
    path.lineTo(size.width / 2, size.height * 5 / 8);
    path.moveTo(size.width * 2 / 3, size.height * 4 / 9);
    path.lineTo(size.width * 2 / 3, size.height * 5 / 9);
    path.moveTo(size.width / 2, size.height * 3 / 4);
    path.lineTo(size.width * 2 / 3, size.height * 7 / 8);
    path.lineTo(size.width * 7 / 8, size.height * 5 / 8);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(ListenedAllPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.stroke != stroke;
  }
}

//Mark Listened indicator
class MarkListenedPainter extends CustomPainter {
  final Color color;
  double stroke;
  MarkListenedPainter(this.color, {this.stroke = 1.0});
  @override
  void paint(Canvas canvas, Size size) {
    var paint = Paint()
      ..color = color
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    var path = Path();
    path.moveTo(size.width / 6, size.height * 3 / 8);
    path.lineTo(size.width / 6, size.height * 5 / 8);
    path.moveTo(size.width / 3, size.height / 4);
    path.lineTo(size.width / 3, size.height * 3 / 4);
    path.moveTo(size.width / 2, size.height * 3 / 8);
    path.lineTo(size.width / 2, size.height * 5 / 8);
    // _path.moveTo(size.width * 2 / 3, size.height * 4 / 9);
    // _path.lineTo(size.width * 2 / 3, size.height * 5 / 9);
    path.moveTo(size.width / 2, size.height * 13 / 18);
    path.lineTo(size.width * 5 / 6, size.height * 13 / 18);
    path.moveTo(size.width * 2 / 3, size.height * 5 / 9);
    path.lineTo(size.width * 2 / 3, size.height * 8 / 9);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(MarkListenedPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.stroke != stroke;
  }
}

/// Hide listened painter.
class HideListenedPainter extends CustomPainter {
  Color? color;
  Color? backgroundColor;
  double? fraction;
  double stroke;
  final Animation<double>? _animation;
  HideListenedPainter({
    this.color,
    this.stroke = 1.0,
    this.backgroundColor,
    this.fraction,
    Animation<double>? animation,
  }) : _animation = animation,
       super(repaint: animation);
  @override
  void paint(Canvas canvas, Size size) {
    final currentFraction = _animation?.value ?? fraction ?? 0.0;
    var paint = Paint()
      ..color = color!
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    var linePaint = Paint()
      ..color = backgroundColor!
      ..strokeWidth = stroke * 2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    var path = Path();

    path.moveTo(size.width / 6, size.height * 3 / 8);
    path.lineTo(size.width / 6, size.height * 5 / 8);
    path.moveTo(size.width / 3, size.height / 4);
    path.lineTo(size.width / 3, size.height * 3 / 4);
    path.moveTo(size.width / 2, size.height / 8);
    path.lineTo(size.width / 2, size.height * 7 / 8);
    path.moveTo(size.width * 5 / 6, size.height * 3 / 8);
    path.lineTo(size.width * 5 / 6, size.height * 5 / 8);
    path.moveTo(size.width * 2 / 3, size.height / 4);
    path.lineTo(size.width * 2 / 3, size.height * 3 / 4);

    canvas.drawPath(path, paint);
    if (currentFraction > 0) {
      canvas.drawLine(
        Offset(size.width, size.height) / 5,
        Offset(size.width, size.height) / 5 +
            Offset(size.width, size.height) * 3 / 5 * currentFraction,
        linePaint,
      );
    }
  }

  @override
  bool shouldRepaint(HideListenedPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate._animation != _animation ||
        oldDelegate.color != color ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.stroke != stroke;
  }
}

class HideListened extends StatefulWidget {
  final bool? hideListened;
  const HideListened({this.hideListened, super.key});
  @override
  State<HideListened> createState() => _HideListenedState();
}

class _HideListenedState extends State<HideListened>
    with SingleTickerProviderStateMixin {
  late Animation<double> _animation;
  late AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 400),
    );
    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(_controller);
    if (widget.hideListened!) _controller.value = 1.0;
  }

  @override
  void didUpdateWidget(HideListened oldWidget) {
    if (oldWidget.hideListened != widget.hideListened) {
      if (widget.hideListened!) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
    super.didUpdateWidget(oldWidget);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: HideListenedPainter(
          animation: _animation,
          color: context.textColor,
          backgroundColor: context.accentColor,
        ),
      ),
    );
  }
}

//Add new episode to playlist
class AddToPlaylistPainter extends CustomPainter {
  final Color color;
  final Color textColor;
  AddToPlaylistPainter(this.color, this.textColor);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(0, size.height / 5)
      ..lineTo(size.width * 4 / 7, size.height / 5)
      ..moveTo(0, size.height / 2)
      ..lineTo(size.width * 4 / 7, size.height / 2)
      ..moveTo(0, size.height * 4 / 5)
      ..lineTo(size.width * 3 / 7, size.height * 4 / 5);

    canvas.drawPath(path, paint);

    final fontSize = (size.shortestSide * 0.48).clamp(8.0, 14.0);
    final textPainter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: 'N',
        style: TextStyle(
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600,
          color: textColor,
          fontSize: fontSize,
          height: 1.0,
        ),
      ),
    )..layout();
    try {
      final dx = (size.width - textPainter.width).clamp(0.0, size.width);
      final dy = (size.height - textPainter.height).clamp(0.0, size.height);
      textPainter.paint(canvas, Offset(dx, dy));
    } finally {
      textPainter.dispose();
    }
  }

  @override
  bool shouldRepaint(AddToPlaylistPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.textColor != textColor;
  }
}

/// Remove new flag icon.
class RemoveNewFlagPainter extends CustomPainter {
  final Color? color;
  final Color textColor;
  RemoveNewFlagPainter(this.color, this.textColor);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color ?? Colors.grey
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(size.width * 3 / 5, size.height / 5)
      ..lineTo(size.width * 4 / 5, size.height * 2 / 5)
      ..lineTo(size.width * 2 / 5, size.height * 4 / 5)
      ..lineTo(size.width / 5, size.height * 3 / 5)
      ..lineTo(size.width * 3 / 5, size.height / 5)
      ..moveTo(size.width * 2 / 5, size.height * 2 / 5)
      ..lineTo(size.width * 3 / 5, size.height * 3 / 5);

    canvas.drawPath(path, paint);

    final fontSize = (size.shortestSide * 0.45).clamp(8.0, 14.0);
    final textPainter = TextPainter(
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: 'N',
        style: TextStyle(
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600,
          color: textColor,
          fontSize: fontSize,
          height: 1.0,
        ),
      ),
    )..layout();
    try {
      final dx = (size.width - textPainter.width).clamp(0.0, size.width);
      final dy = (size.height - textPainter.height).clamp(0.0, size.height);
      textPainter.paint(canvas, Offset(dx, dy));
    } finally {
      textPainter.dispose();
    }
  }

  @override
  bool shouldRepaint(RemoveNewFlagPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.textColor != textColor;

  @override
  bool shouldRebuildSemantics(RemoveNewFlagPainter oldDelegate) => false;
}

//Wave play indicator
class WavePainter extends CustomPainter {
  final double _fraction;
  final Color _color;
  final Animation<double>? _animation;
  final bool _animate;
  WavePainter(
    this._fraction,
    this._color, {
    Animation<double>? animation,
    bool animate = true,
  }) : _animation = animation,
       _animate = animate,
       super(repaint: animate ? animation : null);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const strokeWidth = 2.0;
    final inset = strokeWidth / 2;
    final usableWidth = (size.width - strokeWidth).clamp(0.0, size.width);
    final halfHeight = size.height / 2;
    final maxHalfExtent = (halfHeight - inset).clamp(0.0, halfHeight);

    final fraction = _animate ? (_animation?.value ?? _fraction) : _fraction;
    final value = fraction < 0.5 ? fraction : 1 - fraction;
    final paint = Paint()
      ..color = _color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    const weights = [0.2, 0.8, 0.5, 0.6, 0.2];
    final path = Path();
    for (var i = 0; i < weights.length; i++) {
      final x = inset + usableWidth * (i / (weights.length - 1));
      final extent = (size.height * value * weights[i]).clamp(
        0.0,
        maxHalfExtent,
      );
      path.moveTo(x, halfHeight - extent);
      path.lineTo(x, halfHeight + extent);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(WavePainter oldDelegate) {
    return oldDelegate._fraction != _fraction ||
        oldDelegate._color != _color ||
        oldDelegate._animate != _animate ||
        oldDelegate._animation != _animation;
  }
}

class WaveLoader extends StatefulWidget {
  final Color? color;
  final bool animate;
  const WaveLoader({this.color, this.animate = true, super.key});
  @override
  State<WaveLoader> createState() => _WaveLoaderState();
}

class _WaveLoaderState extends State<WaveLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    if (widget.animate) {
      _controller.repeat();
    }
  }

  @override
  void didUpdateWidget(WaveLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) {
      if (widget.animate) {
        _controller.repeat();
      } else {
        _controller.stop();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: WavePainter(
          widget.animate ? 0.0 : 0.25,
          widget.color ?? Colors.white,
          animation: _controller,
          animate: widget.animate,
        ),
      ),
    );
  }
}

//Love shape
class LovePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    var path = Path();
    var paint = Paint()
      ..color = Colors.red
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    path.moveTo(size.width / 2, size.height / 6);
    path.quadraticBezierTo(size.width / 4, 0, size.width / 8, size.height / 6);
    path.quadraticBezierTo(
      0,
      size.height / 3,
      size.width / 8,
      size.height * 0.55,
    );
    path.quadraticBezierTo(
      size.width / 4,
      size.height * 0.8,
      size.width / 2,
      size.height,
    );
    path.quadraticBezierTo(
      size.width * 0.75,
      size.height * 0.8,
      size.width * 7 / 8,
      size.height * 0.55,
    );
    path.quadraticBezierTo(
      size.width,
      size.height / 3,
      size.width * 7 / 8,
      size.height / 6,
    );
    path.quadraticBezierTo(
      size.width * 3 / 4,
      0,
      size.width / 2,
      size.height / 6,
    );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(LovePainter oldDelegate) {
    return false;
  }
}

//Line buffer indicator
//Not used
class LinePainter extends CustomPainter {
  final double _fraction;
  late Paint _paint;
  final Color _maincolor;
  final Animation<double>? _animation;
  LinePainter(
    this._fraction,
    this._maincolor, {
    Animation<double>? animation,
  }) : _animation = animation,
       super(repaint: animation) {
    _paint = Paint()
      ..color = _maincolor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fraction = _animation?.value ?? _fraction;
    canvas.drawLine(
      Offset(0, size.height / 2.0),
      Offset(size.width * fraction, size.height / 2.0),
      _paint,
    );
  }

  @override
  bool shouldRepaint(LinePainter oldDelegate) {
    return oldDelegate._fraction != _fraction ||
        oldDelegate._maincolor != _maincolor ||
        oldDelegate._animation != _animation;
  }
}

class LineLoader extends StatefulWidget {
  const LineLoader({super.key});

  @override
  State<LineLoader> createState() => _LineLoaderState();
}

class _LineLoaderState extends State<LineLoader>
    with SingleTickerProviderStateMixin {
  late AnimationController controller;
  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 500),
    )..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: LinePainter(0.0, context.accentColor, animation: controller),
      ),
    );
  }
}

class ImageRotate extends StatefulWidget {
  final EpisodeBrief? episodeItem;
  final double size;
  final bool spinY;
  const ImageRotate({
    this.episodeItem,
    this.size = 36,
    this.spinY = false,
    super.key,
  });
  @override
  State<ImageRotate> createState() => _ImageRotateState();
}

class _ImageRotateState extends State<ImageRotate>
    with SingleTickerProviderStateMixin {
  static const Curve _ySpinCurve = Interval(
    0.0,
    0.62,
    curve: Cubic(0.76, 0.0, 0.24, 1.0),
  );
  late AnimationController _controller;

  Duration get _spinDuration =>
      Duration(milliseconds: widget.spinY ? 1300 : 2400);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _spinDuration)
      ..repeat();
  }

  @override
  void didUpdateWidget(covariant ImageRotate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spinY != widget.spinY) {
      _controller.duration = _spinDuration;
      _controller
        ..reset()
        ..repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final episode = widget.episodeItem;
    final avatar = SizedBox(
      width: widget.size,
      height: widget.size,
      child: episode != null
          ? CircleAvatar(
              backgroundColor: episode.backgroudColor(context),
              backgroundImage: resizedEpisodeAvatar(
                episode,
                widget.size,
                context,
              ),
            )
          : CircleAvatar(
              backgroundColor: context.surfaceContainerHighest,
              child: Icon(
                Icons.podcasts_rounded,
                size: widget.size * 0.55,
                color: context.onSurfaceVariant,
              ),
            ),
    );

    if (widget.spinY) {
      return RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          child: avatar,
          builder: (context, child) {
            final t = _ySpinCurve.transform(_controller.value);
            final angle = t * 2 * math.pi;
            return Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.002)
                ..rotateY(angle),
              child: child,
            );
          },
        ),
      );
    }

    return RepaintBoundary(
      child: RotationTransition(turns: _controller, child: avatar),
    );
  }
}

class LoveOpen extends StatefulWidget {
  const LoveOpen({super.key});

  @override
  State<LoveOpen> createState() => _LoveOpenState();
}

class _LoveOpenState extends State<LoveOpen>
    with SingleTickerProviderStateMixin {
  late Animation<double> _animationA;
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 1000),
    );

    _animationA = Tween<double>(begin: 0.0, end: 1.0).animate(_controller);

    _controller.forward();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _controller.reset();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _littleHeart(double scale, double value, double angle) => Container(
    alignment: Alignment.centerLeft,
    padding: EdgeInsets.only(left: value),
    child: ScaleTransition(
      scale: _animationA,
      alignment: Alignment.center,
      child: Transform.rotate(
        angle: angle,
        child: SizedBox(
          height: 5 * scale,
          width: 6 * scale,
          child: CustomPaint(painter: LovePainter()),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Container(
        width: 50,
        height: 50,
        alignment: Alignment.center,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            Row(
              children: <Widget>[
                _littleHeart(0.5, 10, -math.pi / 6),
                _littleHeart(1.2, 3, 0),
              ],
            ),
            Row(
              children: <Widget>[
                _littleHeart(0.8, 6, math.pi * 1.5),
                _littleHeart(0.9, 24, math.pi / 2),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.start,
              children: <Widget>[
                _littleHeart(1, 8, -math.pi * 0.7),
                _littleHeart(0.8, 8, math.pi),
                _littleHeart(0.6, 3, -math.pi * 1.2),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

//Heart rise
class HeartSet extends StatefulWidget {
  final double? height;
  final double? width;
  const HeartSet({super.key, this.height, this.width});

  @override
  State<HeartSet> createState() => _HeartSetState();
}

class _HeartSetState extends State<HeartSet>
    with SingleTickerProviderStateMixin {
  late Animation<double> _animation;
  late AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: Duration(seconds: 2),
    );

    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(_controller);

    _controller.forward();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _controller.reset();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final heartColor = context.colorScheme.error;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          final value = _animation.value;
          return Container(
            height: widget.height ?? 40.0,
            width: widget.width ?? 40.0,
            alignment: Alignment(0.5, 1 - value),
            child: Icon(
              Icons.favorite,
              color: heartColor.withValues(alpha: 0.8),
              size: 20 * value,
            ),
          );
        },
      ),
    );
  }
}

class HeartOpen extends StatefulWidget {
  final double? height;
  final double? width;
  const HeartOpen({super.key, this.height, this.width});

  @override
  State<HeartOpen> createState() => _HeartOpenState();
}

class _HeartOpenState extends State<HeartOpen>
    with SingleTickerProviderStateMixin {
  late Animation<double> _animation;
  late AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );

    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(_controller);

    _controller.forward();
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _controller.reset();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _position(
    int i,
    double value,
    double width,
    double height,
    Color heartColor,
  ) {
    final scale = _list[i];
    final position = _list[i + 1];
    final opacity = value > 0.5 ? (2 - value * 2).clamp(0.0, 1.0) : 1.0;
    return Positioned(
      left: width * position,
      bottom: height * value * scale,
      child: Icon(
        Icons.favorite,
        color: heartColor.withValues(alpha: opacity),
        size: 20 * value * scale,
      ),
    );
  }

  final List<double> _list = List<double>.generate(
    20,
    (index) => math.Random().nextDouble(),
  );
  final List<int> _index = List<int>.generate(19, (index) => index);
  @override
  Widget build(BuildContext context) {
    final width = widget.width ?? 50.0;
    final height = widget.height ?? 80.0;
    final heartColor = context.colorScheme.error;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, _) {
          final value = _animation.value;
          return Stack(
            children: <Widget>[
              Container(
                height: height,
                width: width,
                alignment: Alignment(0.5, 1 - value),
                child: Icon(
                  Icons.favorite,
                  color: heartColor.withValues(alpha: 0.8),
                  size: 20 * value,
                ),
              ),
              ..._index.map<Widget>(
                (i) => _position(i, value, width, height, heartColor),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Icon using a painter.
class IconPainter extends StatelessWidget {
  const IconPainter(
    this.painter, {
    this.height = 10,
    this.width = 30,
    super.key,
  });
  final double height;
  final double width;
  final CustomPainter painter;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: width,
      child: CustomPaint(painter: painter),
    );
  }
}

/// A dot just a dot.
class DotIndicator extends StatelessWidget {
  const DotIndicator({this.radius = 8, this.color, super.key})
    : assert(radius > 0);
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: radius,
      height: radius,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color ?? context.accentColor,
      ),
    );
  }
}

///Download button.
class DownloadPainter extends CustomPainter {
  double? fraction;
  Color? color;
  Color? progressColor;
  double progress;
  double pauseProgress;
  double stroke;
  DownloadPainter({
    this.fraction,
    this.color,
    this.progressColor,
    this.progress = 0,
    this.stroke = 2,
    this.pauseProgress = 0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final resolvedColor = color ?? Colors.grey;
    final resolvedProgressColor = progressColor ?? resolvedColor;
    final resolvedFraction = fraction ?? 0.0;

    final paint = Paint()
      ..color = resolvedColor
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final circlePaint = Paint()
      ..color = resolvedColor.withAlpha(70)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final progressPaint = Paint()
      ..color = resolvedProgressColor
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    final width = size.width;
    final height = size.height;
    final center = Offset(width / 2, height / 2);
    final inset = stroke / 2;
    final arcRadius = (math.min(width, height) / 2 - inset).clamp(
      0.0,
      double.infinity,
    );

    if (pauseProgress == 0 && progress < 1) {
      final topY = (height * 0.16).clamp(inset, height * 0.35);
      final bottomY = height * 0.74;
      canvas.drawLine(Offset(width / 2, topY), Offset(width / 2, bottomY), paint);
      canvas.drawLine(
        Offset(width * 0.25, height * 0.48),
        Offset(width / 2, bottomY),
        paint,
      );
      canvas.drawLine(
        Offset(width * 0.75, height * 0.48),
        Offset(width / 2, bottomY),
        paint,
      );
    }

    if (resolvedFraction == 0) {
      final baseY = height - inset;
      canvas.drawLine(
        Offset(width * 0.2, baseY),
        Offset(width * 0.8, baseY),
        paint,
      );
    } else if (progress < 1) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: arcRadius),
        math.pi / 2,
        math.pi * resolvedFraction,
        false,
        circlePaint,
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: arcRadius),
        math.pi / 2,
        -math.pi * resolvedFraction,
        false,
        circlePaint,
      );
    }

    if (progress == 1) {
      canvas.drawLine(
        Offset(width * 0.2, height * 0.88),
        Offset(width * 0.8, height * 0.88),
        progressPaint,
      );
      canvas.drawLine(
        Offset(width * 0.2, height * 0.5),
        Offset(width * 0.42, height * 0.7),
        progressPaint,
      );
      canvas.drawLine(
        Offset(width * 0.8, height * 0.28),
        Offset(width * 0.42, height * 0.7),
        progressPaint,
      );
    }

    if (resolvedFraction == 1 && progress < 1) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: arcRadius),
        -math.pi / 2,
        math.pi * 2 * progress,
        false,
        progressPaint,
      );
    }

    if (pauseProgress > 0) {
      canvas.drawLine(
        Offset(
          width / 5 + height * 3 * pauseProgress / 20,
          height / 2 - height * pauseProgress / 5,
        ),
        Offset(
          width / 2 - height * 3 * pauseProgress / 20,
          height * 4 / 5 - height * pauseProgress / 10,
        ),
        paint,
      );
      canvas.drawLine(
        Offset(
          width * 4 / 5 - height * 3 * pauseProgress / 20,
          height / 2 - height * pauseProgress / 5,
        ),
        Offset(
          width / 2 + height * 3 * pauseProgress / 20,
          height * 4 / 5 - height * pauseProgress / 10,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(DownloadPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.progress != progress ||
        oldDelegate.pauseProgress != pauseProgress ||
        oldDelegate.color != color ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.stroke != stroke;
  }
}

/// Layout icon button.
class LayoutButton extends StatelessWidget {
  const LayoutButton({this.layout, this.onPressed, super.key});
  final Layout? layout;
  final ValueChanged<Layout>? onPressed;
  @override
  Widget build(BuildContext context) {
    return IconButton(
      padding: EdgeInsets.zero,
      tooltip: context.s.settingsLayout,
      onPressed: () {
        if (layout == Layout.three) {
          onPressed?.call(Layout.one);
        } else if (layout == Layout.two) {
          onPressed?.call(Layout.three);
        } else {
          onPressed?.call(Layout.two);
        }
      },
      icon: SizedBox(
        height: 12,
        width: 30,
        child: CustomPaint(
          painter: LayoutPainter(
            layout == Layout.three
                ? 0
                : layout == Layout.two
                ? 1
                : 4,
            context.textColor,
          ),
        ),
      ),
    );
  }
}

/// Remove scroll view overlay effect.
class NoGrowBehavior extends ScrollBehavior {
  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class Meteor extends CustomPainter {
  late final Paint _paint;
  Meteor({double strokeWidth = 2.0}) {
    _paint = Paint()
      ..color = Colors.white
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(Offset(0, 0), Offset(size.width, size.height), _paint);
  }

  @override
  bool shouldRepaint(Meteor oldDelegate) {
    return false;
  }
}

/// Used in sleep mode widget.
class MeteorLoader extends StatefulWidget {
  const MeteorLoader({super.key});

  @override
  State<MeteorLoader> createState() => _MeteorLoaderState();
}

class _MeteorLoaderState extends State<MeteorLoader>
    with SingleTickerProviderStateMixin {
  static const _tracks = <_MeteorTrack>[
    _MeteorTrack(0.04, 0.04, 0.28, 0.31, 0.00, 0.22, 0.70),
    _MeteorTrack(0.47, 0.02, 0.70, 0.30, 0.13, 0.19, 0.90),
    _MeteorTrack(0.72, 0.13, 0.94, 0.38, 0.27, 0.21, 0.65),
    _MeteorTrack(0.18, 0.30, 0.42, 0.60, 0.39, 0.20, 0.80),
    _MeteorTrack(0.56, 0.35, 0.80, 0.63, 0.52, 0.22, 0.72),
    _MeteorTrack(0.02, 0.54, 0.24, 0.80, 0.65, 0.19, 0.62),
    _MeteorTrack(0.67, 0.60, 0.91, 0.88, 0.77, 0.21, 0.85),
    _MeteorTrack(0.34, 0.66, 0.56, 0.92, 0.89, 0.18, 0.68),
  ];

  static final _painters = <Meteor>[
    for (final track in _tracks) Meteor(strokeWidth: 2.2 * track.scale),
  ];

  late final AnimationController controller;

  @override
  void initState() {
    super.initState();
    controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 4200),
    )..repeat();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return AnimatedBuilder(
                animation: controller,
                builder: (context, _) {
                  return Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      for (var i = 0; i < _tracks.length; i++)
                        _buildMeteor(
                          _tracks[i],
                          _painters[i],
                          constraints.biggest,
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMeteor(_MeteorTrack track, Meteor painter, Size area) {
    var phase = controller.value - track.delay;
    if (phase < 0) phase += 1;
    final progress = phase / track.duration;
    if (progress > 1) return const SizedBox.shrink();

    final visibility = math.sin(math.pi * progress);
    final left =
        (track.startX + (track.endX - track.startX) * progress) * area.width;
    final top =
        (track.startY + (track.endY - track.startY) * progress) * area.height;
    final height = 82.0 * track.scale;

    return Positioned(
      left: left,
      top: top,
      child: Opacity(
        opacity: visibility.clamp(0.0, 1.0),
        child: SizedBox(
          width: height * 0.48,
          height: height,
          child: CustomPaint(painter: painter),
        ),
      ),
    );
  }
}

class _MeteorTrack {
  const _MeteorTrack(
    this.startX,
    this.startY,
    this.endX,
    this.endY,
    this.delay,
    this.duration,
    this.scale,
  );

  final double startX;
  final double startY;
  final double endX;
  final double endY;
  final double delay;
  final double duration;
  final double scale;
}

/// Custom paint in player widget. Tab indicator.
class TabIndicator extends CustomPainter {
  double? fraction;
  double? indicatorSize;
  Color? color;
  Color? accentColor;
  int? index;
  TabIndicator({
    this.fraction,
    this.color,
    this.accentColor,
    this.indicatorSize,
    this.index,
  });

  @override
  void paint(Canvas canvas, Size size) {
    var paint = Paint()
      ..color = color!
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    var accentPaint = Paint()
      ..color = accentColor!
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;
    var leftStartE = Offset(indicatorSize!, size.height);
    var rightStartE = Offset(size.width - indicatorSize!, size.height);
    var startPoint = Offset(size.width / 2, 0);
    var leftStart = startPoint + (leftStartE - startPoint) * fraction!;
    var rightStart = startPoint + (rightStartE - startPoint) * fraction!;
    var leftEnd =
        startPoint +
        Offset(-size.height, size.height) +
        Offset(-(size.width / 2 - size.height) * fraction!, 0);
    var rightEnd =
        startPoint +
        Offset(size.height, size.height) +
        Offset((size.width / 2 - size.height) * fraction!, 0);
    canvas.drawLine(
      leftStart,
      leftEnd,
      index == 0 || fraction == 0 ? accentPaint : paint,
    );
    canvas.drawLine(
      rightStart,
      rightEnd,
      index == 2 || fraction == 0 ? accentPaint : paint,
    );
    if (fraction == 1) {
      canvas.drawLine(
        Offset(size.width / 2 - indicatorSize! / 2, size.height),
        Offset(size.width / 2 + indicatorSize! / 2, size.height),
        index == 1 || fraction == 0 ? accentPaint : paint,
      );
    }
  }

  @override
  bool shouldRepaint(TabIndicator oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.index != index ||
        oldDelegate.color != color ||
        oldDelegate.accentColor != accentColor;
  }
}

/// Custom back button
class CustomBackButton extends StatelessWidget {
  const CustomBackButton({super.key});
  @override
  Widget build(BuildContext context) {
    return IconButton(
      splashRadius: 20,
      icon: const BackButtonIcon(),
      tooltip: context.s.back,
      onPressed: () {
        Navigator.maybePop(context);
      },
    );
  }
}

// Episode tag widget.
Widget episodeTag(String text, Color? color, {Color? textColor}) {
  if (text.isEmpty) {
    return const SizedBox.shrink();
  }
  final bg = color ?? Colors.grey.shade300;
  final fg =
      textColor ??
      (ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
          ? Colors.white
          : Colors.black87);
  return Container(
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12.0),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 3.0),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12.0,
        fontWeight: FontWeight.w500,
        height: 1.2,
        color: fg,
      ),
    ),
  );
}

// Sleep time picker.
class SleepTimerPicker extends StatefulWidget {
  final ValueChanged<Duration>? onChange;
  const SleepTimerPicker({this.onChange, super.key});

  @override
  State<SleepTimerPicker> createState() => _SleepTimerPickerState();
}

class _SleepTimerPickerState extends State<SleepTimerPicker> {
  late int hour;
  late int minute;
  @override
  void initState() {
    _initTimer();
    super.initState();
  }

  void _initTimer() {
    final now = DateTime.now();
    final h = now.hour;
    final m = now.minute;
    if (m > 50) {
      hour = (h + 1) % 24;
      minute = 0;
    } else {
      hour = h;
      minute = m ~/ 10 * 10 + 10;
    }
  }

  Duration _getDuration() {
    final now = DateTime.now();
    final d =
        Duration(hours: hour, minutes: minute) -
        Duration(hours: now.hour, minutes: now.minute);
    if (d >= Duration.zero) {
      return d;
    } else {
      return const Duration(hours: 24) + d;
    }
  }

  @override
  Widget build(BuildContext context) {
    final digitStyle = TextStyle(
      fontSize: 44,
      fontWeight: FontWeight.w600,
      height: 1.1,
      color: context.onSurface,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: context.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  setState(() {
                    hour = hour >= 23 ? 0 : hour + 1;
                  });
                  widget.onChange?.call(_getDuration());
                },
                onLongPress: () {
                  setState(() {
                    hour = DateTime.now().hour;
                  });
                  widget.onChange?.call(_getDuration());
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Text(
                    hour.toString().padLeft(2, '0'),
                    style: digitStyle,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(':', style: digitStyle),
            ),
            Material(
              color: context.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  setState(() {
                    minute = minute >= 55 ? 0 : minute + 5;
                  });
                  widget.onChange?.call(_getDuration());
                },
                onLongPress: () {
                  setState(() {
                    minute = 0;
                  });
                  widget.onChange?.call(_getDuration());
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Text(
                    minute.toString().padLeft(2, '0'),
                    style: digitStyle,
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

class UpDownIndicator extends StatefulWidget {
  final bool? status;
  final Color color;
  const UpDownIndicator({this.status, this.color = Colors.white, super.key});

  @override
  State<UpDownIndicator> createState() => _UpDownIndicatorState();
}

class _UpDownIndicatorState extends State<UpDownIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);
    if (widget.status ?? false) {
      _controller.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant UpDownIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.status ?? false;
    final prev = oldWidget.status ?? false;
    if (next != prev) {
      if (next) {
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

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _animation,
        child: Icon(Icons.keyboard_arrow_down, color: widget.color),
        builder: (context, child) => Transform.rotate(
          angle: math.pi * _animation.value,
          child: child,
        ),
      ),
    );
  }
}

class CircleProgressIndicator extends CustomPainter {
  final int progress;
  final Color color;
  late Paint _paint;
  CircleProgressIndicator(this.progress, {required this.color}) {
    _paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.fill
      ..strokeCap = StrokeCap.round;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final center = Offset(size.width / 2, size.height / 2);
    final clamped = progress.clamp(0, 100);
    canvas.drawArc(
      Rect.fromCenter(center: center, height: size.height, width: size.width),
      -math.pi / 2,
      math.pi * 2 * (clamped / 100),
      true,
      _paint,
    );
  }

  @override
  bool shouldRepaint(CircleProgressIndicator oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}
