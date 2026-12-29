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
  double? initSize;
  late double _startdy;
  double _move = 0;
  late AnimationController _controller;
  late AnimationController _slowController;
  late Animation<double> _animation;
  final ValueNotifier<int> _animationVersion = ValueNotifier<int>(0);
  late Listenable _panelListenable;
  SlideDirection? _slideDirection;
  double? _expandHeight;
  bool _reportedExpanded = false;

  @override
  void initState() {
    initSize = widget.minHeight;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 50),
    );
    _slowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _panelListenable = Listenable.merge([
      _controller,
      _slowController,
      _animationVersion,
    ]);
    _animation = Tween<double>(
      begin: 0,
      end: initSize,
    ).animate(_slowController);
    _controller.forward();
    _slideDirection = SlideDirection.up;
    super.initState();
    _expandHeight = widget.expandHeight;
  }

  @override
  void dispose() {
    _controller.dispose();
    _slowController.dispose();
    _animationVersion.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AudioPanel oldWidget) {
    if (oldWidget.maxHeight != widget.maxHeight ||
        oldWidget.expandHeight != widget.expandHeight) {
      _expandHeight = widget.expandHeight;
    }
    super.didUpdateWidget(oldWidget);
  }

  double? _getHeight() {
    if (_animation.value >= _expandHeight!) {
      return _expandHeight;
    } else if (_animation.value <= widget.minHeight) {
      return widget.minHeight;
    } else {
      return _animation.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    final miniPanel = RepaintBoundary(child: widget.miniPanel);
    final expandedPanel = RepaintBoundary(child: widget.expandedPanel);
    final primaryColor = context.primaryColor;
    final background = context.background;
    final isLight = context.brightness == Brightness.light;
    final shadowColor = isLight
        ? Colors.grey[400]!.withValues(alpha: 0.5)
        : Colors.grey[800]!;
    final expandedDecoration = BoxDecoration(
      color: primaryColor,
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(16.0),
        topRight: Radius.circular(16.0),
      ),
      boxShadow: [
        BoxShadow(offset: const Offset(0, -1), blurRadius: 1, color: shadowColor),
        BoxShadow(offset: const Offset(-1, 0), blurRadius: 1, color: shadowColor),
        BoxShadow(offset: const Offset(1, 0), blurRadius: 1, color: shadowColor),
      ],
    );

    return AnimatedBuilder(
      animation: _panelListenable,
      builder: (context, _) {
        final animVal = _animation.value;
        final isMini = animVal < widget.minHeight + 30;
        return Stack(
          children: <Widget>[
            Container(
              child: (animVal > widget.minHeight + 30)
                  ? Positioned.fill(
                      child: GestureDetector(
                        onTap: backToMini,
                        child: Container(
                          color: background.withValues(
                            alpha: 0.9 * math.min(animVal / widget.maxHeight, 1),
                          ),
                        ),
                      ),
                    )
                  : const Center(),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: GestureDetector(
                onVerticalDragStart: _start,
                onVerticalDragUpdate: _update,
                onVerticalDragEnd: (event) => _end(),
                child: SizedBox(
                  height: _getHeight(),
                  child: isMini
                      ? Container(
                          color: primaryColor,
                          child: animVal > widget.minHeight
                              ? Opacity(
                                  opacity:
                                      ((widget.minHeight + 30 - animVal) / 40)
                                          .clamp(0.0, 1.0),
                                  child: miniPanel,
                                )
                              : miniPanel,
                        )
                      : Container(
                          decoration: expandedDecoration,
                          child: SingleChildScrollView(
                            physics: const NeverScrollableScrollPhysics(),
                            child: animVal < (widget.maxHeight - 50)
                                ? Opacity(
                                    opacity:
                                        ((animVal - widget.minHeight) /
                                                (widget.maxHeight -
                                                    widget.minHeight -
                                                    50))
                                            .clamp(0.0, 1.0),
                                    child: SizedBox(
                                      height: math.max(
                                        widget.maxHeight,
                                        math.min(animVal, _expandHeight!),
                                      ),
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const SizedBox(height: 16),
                                          Expanded(child: expandedPanel),
                                        ],
                                      ),
                                    ),
                                  )
                                : SizedBox(
                                    height: math.max(
                                      widget.maxHeight,
                                      math.min(animVal, _expandHeight!),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const SizedBox(height: 16),
                                        Expanded(child: expandedPanel),
                                      ],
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

  void _bumpAnimation() {
    _animationVersion.value++;
  }

  void backToMini() {
    _animation = Tween<double>(
      begin: initSize,
      end: widget.minHeight,
    ).animate(_slowController);
    initSize = widget.minHeight;
    _bumpAnimation();
    _notifyExpandedChanged();
    _slowController.forward();
  }

  void scrollToTop() {
    _animation = Tween<double>(
      begin: initSize,
      end: _expandHeight,
    ).animate(_slowController);
    initSize = _expandHeight;
    _bumpAnimation();
    _notifyExpandedChanged();
    _slowController.forward();
  }

  void _notifyExpandedChanged() {
    final expanded = (initSize ?? widget.minHeight) > 100;
    if (_reportedExpanded == expanded) return;
    _reportedExpanded = expanded;
    widget.onExpandedChanged?.call(expanded);
  }

  void _start(DragStartDetails event) {
    _startdy = event.localPosition.dy;
    _animation = Tween<double>(
      begin: initSize,
      end: initSize,
    ).animate(_controller);
    _bumpAnimation();
    _controller.forward();
  }

  void _update(DragUpdateDetails event) {
    _move = _startdy - event.localPosition.dy;
    _animation = Tween<double>(
      begin: initSize,
      end: initSize! + _move,
    ).animate(_controller);
    _slideDirection = _move > 0 ? SlideDirection.up : SlideDirection.down;
    _bumpAnimation();
    _controller.forward();
  }

  Future<void> _end() async {
    if (_slideDirection == SlideDirection.up) {
      if (_move > 50) {
        if (_animation.value > widget.maxHeight + 20) {
          _animation = Tween<double>(
            begin: _animation.value,
            end: _expandHeight,
          ).animate(_slowController);
          initSize = _expandHeight;
          _bumpAnimation();
          _slowController.forward();
        } else {
          _animation = Tween<double>(
            begin: widget.maxHeight,
            end: widget.maxHeight,
          ).animate(_controller);
          initSize = widget.maxHeight;
          _bumpAnimation();
          _controller.forward();
        }
      } else {
        _animation = Tween<double>(
          begin: _animation.value,
          end: widget.minHeight,
        ).animate(_controller);
        initSize = widget.minHeight;
        _bumpAnimation();
        _controller.forward();
      }
    } else if (_slideDirection == SlideDirection.down) {
      if (_move > -50) {
        if (_animation.value > widget.maxHeight) {
          _animation = Tween<double>(
            begin: _animation.value,
            end: _expandHeight,
          ).animate(_slowController);
          initSize = _expandHeight;
        } else {
          _animation = Tween<double>(
            begin: _animation.value,
            end: widget.maxHeight,
          ).animate(_slowController);
          initSize = widget.maxHeight;
        }
        _bumpAnimation();
        _slowController.forward();
      } else {
        if (_animation.value > widget.maxHeight) {
          _animation = Tween<double>(
            begin: _animation.value,
            end: widget.maxHeight,
          ).animate(_slowController);
          initSize = widget.maxHeight;
        } else {
          _animation = Tween<double>(
            begin: _animation.value,
            end: widget.minHeight,
          ).animate(_controller);
          initSize = widget.minHeight;
        }
        _bumpAnimation();
        _controller.forward();
      }
    }
    if (_animation.value >= _expandHeight!) {
      initSize = _expandHeight;
      _bumpAnimation();
    } else if (_animation.value < widget.minHeight) {
      initSize = widget.minHeight;
      _bumpAnimation();
    }
    _notifyExpandedChanged();
  }
}

class _AudioPanelRoute extends StatefulWidget {
  const _AudioPanelRoute() : height = null, expandPanel = null;
  final Widget? expandPanel;
  final double? height;
  @override
  __AudioPanelRouteState createState() => __AudioPanelRouteState();
}

class __AudioPanelRouteState extends State<_AudioPanelRoute> {
  @override
  Widget build(BuildContext context) {
    return MediaQuery.removePadding(
      context: context,
      removeTop: true,
      child: Scaffold(
        body: Stack(
          children: <Widget>[
            Container(
              child: Positioned.fill(
                child: GestureDetector(
                  onTap: () => Navigator.pop(context),
                  // child:
                  // Container(
                  //   color: Theme.of(context)
                  //       .background
                  //       .withOpacity(0.8),
                  //
                  //),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                height: widget.height,
                decoration: BoxDecoration(
                  color: context.primaryColor,
                  boxShadow: [
                    BoxShadow(
                      offset: Offset(0, -1),
                      blurRadius: 1,
                      color: context.brightness == Brightness.light
                          ? Colors.grey[400]!.withValues(alpha: 0.5)
                          : Colors.grey[800]!,
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  physics: const NeverScrollableScrollPhysics(),
                  child: SizedBox(height: 300, child: widget.expandPanel),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
