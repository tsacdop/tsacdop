import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../util/extension_helper.dart';

enum SlideDirection { up, down }

class AudioPanel extends StatefulWidget {
  final Widget miniPanel;
  final Widget expandedPanel;
  final Widget? optionPanel;
  final double minHeight;
  final double maxHeight;
  final double? expandHeight;
  final ValueChanged<bool>? onExpandedChanged;

  const AudioPanel({
    required this.miniPanel,
    required this.expandedPanel,
    this.optionPanel,
    this.minHeight = 70,
    this.maxHeight = 300,
    this.expandHeight,
    this.onExpandedChanged,
    super.key,
  });

  @override
  AudioPanelState createState() => AudioPanelState();
}

class AudioPanelState extends State<AudioPanel> with TickerProviderStateMixin {
  static const Duration _snapDuration = Duration(milliseconds: 260);
  static const double _crossfadeSpan = 30.0;
  static const double _dragThreshold = 30.0;
  static const double _flingVelocityThreshold = 350.0;
  static const double _fastFlingVelocityThreshold = 1200.0;

  late final AnimationController _animController;
  late final CurvedAnimation _curvedAnimation;
  late final ValueNotifier<double> _heightNotifier;

  Tween<double> _heightTween = Tween<double>(begin: 0, end: 0);
  double _currentHeight = 0;
  double _targetHeight = 0;
  double _dragStartHeight = 0;
  double _dragStartGlobalY = 0;
  double _dragDelta = 0;
  bool _isDragging = false;
  bool _reportedExpanded = false;

  double get _effectiveExpandHeight =>
      math.max(widget.expandHeight ?? widget.maxHeight, widget.maxHeight);

  @override
  void initState() {
    super.initState();
    _currentHeight = widget.minHeight;
    _targetHeight = widget.minHeight;
    _heightNotifier = ValueNotifier<double>(_currentHeight);
    _animController = AnimationController(vsync: this, duration: _snapDuration);
    _curvedAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
    _animController.addListener(_onAnimTick);
  }

  @override
  void dispose() {
    _animController.removeListener(_onAnimTick);
    _curvedAnimation.dispose();
    _animController.dispose();
    _heightNotifier.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AudioPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final expandH = _effectiveExpandHeight;
    if (oldWidget.minHeight != widget.minHeight &&
        !_reportedExpanded &&
        !_isDragging &&
        !_animController.isAnimating) {
      _targetHeight = widget.minHeight;
      _setCurrentHeight(widget.minHeight);
    } else if (_currentHeight > expandH || _currentHeight < widget.minHeight) {
      final clamped = _currentHeight.clamp(widget.minHeight, expandH);
      _targetHeight = _targetHeight.clamp(widget.minHeight, expandH);
      _setCurrentHeight(clamped);
    }
  }

  void _onAnimTick() {
    if (_isDragging) return;
    _setCurrentHeight(
      _heightTween
          .evaluate(_curvedAnimation)
          .clamp(widget.minHeight, _effectiveExpandHeight),
    );
  }

  void _setCurrentHeight(double value) {
    _currentHeight = value;
    _heightNotifier.value = value;
  }

  void _animateTo(double target) {
    final clamped = target.clamp(widget.minHeight, _effectiveExpandHeight);
    final start = _currentHeight;
    _animController.stop();
    _targetHeight = clamped;
    _notifyExpandedChanged();
    if ((start - clamped).abs() < 0.5) {
      _setCurrentHeight(clamped);
      return;
    }
    _heightTween = Tween<double>(begin: start, end: clamped);
    _animController.forward(from: 0.0);
  }

  void backToMini() {
    _animateTo(widget.minHeight);
  }

  void scrollToTop() {
    _animateTo(_effectiveExpandHeight);
  }

  void _notifyExpandedChanged() {
    final expanded = _targetHeight > widget.minHeight + 20;
    if (_reportedExpanded == expanded) return;
    _reportedExpanded = expanded;
    widget.onExpandedChanged?.call(expanded);
  }

  void _start(DragStartDetails event) {
    _isDragging = true;
    _animController.stop();
    _dragStartHeight = _currentHeight;
    _dragStartGlobalY = event.globalPosition.dy;
    _dragDelta = 0;
  }

  void _update(DragUpdateDetails event) {
    _dragDelta = _dragStartGlobalY - event.globalPosition.dy;
    final nextHeight = (_dragStartHeight + _dragDelta).clamp(
      widget.minHeight,
      _effectiveExpandHeight,
    );
    _setCurrentHeight(nextHeight);
  }

  void _end(DragEndDetails event) {
    _isDragging = false;
    final velocity = event.primaryVelocity ?? 0.0;
    final h = _currentHeight;
    final minH = widget.minHeight;
    final midH = widget.maxHeight;
    final maxH = _effectiveExpandHeight;

    double destination;
    if (velocity < -_flingVelocityThreshold) {
      // Fling up
      if (_dragStartHeight < midH - 20 &&
          h < midH + 40 &&
          velocity > -_fastFlingVelocityThreshold) {
        destination = midH;
      } else {
        destination = maxH;
      }
    } else if (velocity > _flingVelocityThreshold) {
      // Fling down
      if (_dragStartHeight > midH + 20 &&
          h > midH - 40 &&
          velocity < _fastFlingVelocityThreshold) {
        destination = midH;
      } else {
        destination = minH;
      }
    } else if (_dragDelta.abs() < _dragThreshold) {
      // Small nudge — stay on the nearest anchor to where drag started
      destination = _nearestAnchor(_dragStartHeight, minH, midH, maxH);
    } else if (_dragDelta > 0) {
      // Meaningful drag up
      if (_dragStartHeight < midH - 20) {
        destination = h > midH + 40 ? maxH : midH;
      } else {
        destination = maxH;
      }
    } else {
      // Meaningful drag down
      if (_dragStartHeight > midH + 20) {
        destination = h < midH - 40 ? minH : midH;
      } else {
        destination = minH;
      }
    }

    _animateTo(destination);
  }

  double _nearestAnchor(double value, double minH, double midH, double maxH) {
    final dMin = (value - minH).abs();
    final dMid = (value - midH).abs();
    final dMax = (value - maxH).abs();
    if (dMin <= dMid && dMin <= dMax) return minH;
    if (dMid <= dMax) return midH;
    return maxH;
  }

  @override
  Widget build(BuildContext context) {
    final miniPanel = RepaintBoundary(child: widget.miniPanel);
    final expandedPanel = RepaintBoundary(child: widget.expandedPanel);
    final primaryColor = context.primaryColor;
    final outlineVariant = context.outlineVariant;
    final isLight = context.brightness == Brightness.light;
    final expandH = _effectiveExpandHeight;
    final crossfadePoint = widget.minHeight + _crossfadeSpan;
    final expandedFadeSpan = math.max(
      1.0,
      math.min(60.0, widget.maxHeight - crossfadePoint),
    );
    final scrimSpan = math.max(1.0, widget.maxHeight - widget.minHeight);

    final expandedDecoration = BoxDecoration(
      color: primaryColor,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20.0)),
      border: Border(
        top: BorderSide(
          color: outlineVariant.withValues(alpha: 0.5),
          width: 0.75,
        ),
      ),
      boxShadow: [
        BoxShadow(
          offset: const Offset(0, -4),
          blurRadius: 16,
          color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.32),
        ),
      ],
    );

    final dragHandle = SizedBox(
      height: 16,
      child: Center(
        child: Container(
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: outlineVariant,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _heightNotifier,
      builder: (context, _) {
        final animVal = _heightNotifier.value.clamp(widget.minHeight, expandH);
        final isMini = animVal < crossfadePoint;
        final scrimT = ((animVal - widget.minHeight) / scrimSpan).clamp(
          0.0,
          1.0,
        );
        final miniOpacity = ((crossfadePoint - animVal) / _crossfadeSpan).clamp(
          0.0,
          1.0,
        );
        final expandedOpacity = ((animVal - crossfadePoint) / expandedFadeSpan)
            .clamp(0.0, 1.0);

        return Stack(
          children: <Widget>[
            if (animVal > widget.minHeight + 1)
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: backToMini,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.5 * scrimT),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.bottomCenter,
              child: GestureDetector(
                onVerticalDragStart: _start,
                onVerticalDragUpdate: _update,
                onVerticalDragEnd: _end,
                child: SizedBox(
                  height: animVal,
                  child: isMini
                      ? ColoredBox(
                          color: primaryColor,
                          child: Opacity(opacity: miniOpacity, child: miniPanel),
                        )
                      : Container(
                          decoration: expandedDecoration,
                          clipBehavior: Clip.antiAlias,
                          child: SingleChildScrollView(
                            physics: const NeverScrollableScrollPhysics(),
                            child: Opacity(
                              opacity: expandedOpacity,
                              child: SizedBox(
                                height: math.max(
                                  widget.maxHeight,
                                  math.min(animVal, expandH),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    dragHandle,
                                    Expanded(child: expandedPanel),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
