import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../util/extension_helper.dart';

class SettingsSheet extends StatefulWidget {
  const SettingsSheet({this.height, this.child, super.key});
  final double? height;
  final Widget? child;
  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet>
    with TickerProviderStateMixin {
  late Animation<double> _animation;
  late AnimationController _slowController;
  late double _maxHeight;
  double _currentHeight = 0;
  double _dragStartGlobalY = 0;
  double _dragStartHeight = 0;

  @override
  void initState() {
    super.initState();
    _maxHeight = math.max(widget.height ?? 320.0, 1.0);
    _slowController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        if (mounted) {
          setState(() {
            _currentHeight = _animation.value;
          });
        }
      });
    _animateTo(_maxHeight);
  }

  void _animateTo(double target, {VoidCallback? onDone}) {
    _animation = Tween<double>(
      begin: _currentHeight,
      end: target.clamp(0.0, _maxHeight),
    ).animate(
      CurvedAnimation(parent: _slowController, curve: Curves.easeOutCubic),
    );
    _slowController.forward(from: 0.0).whenCompleteOrCancel(() {
      if (mounted && onDone != null) onDone();
    });
  }

  @override
  void dispose() {
    _slowController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_currentHeight / _maxHeight).clamp(0.0, 1.0);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SizedBox(
        height: context.height,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: _dismiss,
                child: Container(
                  color: Colors.black.withValues(alpha: 0.54 * progress),
                ),
              ),
            ),
            GestureDetector(
              onVerticalDragStart: _start,
              onVerticalDragUpdate: _update,
              onVerticalDragEnd: _end,
              child: Material(
                color: context.colorScheme.surfaceContainerLow,
                surfaceTintColor: Colors.transparent,
                clipBehavior: Clip.antiAlias,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                elevation: 6,
                child: SizedBox(
                  width: double.infinity,
                  height: _currentHeight.clamp(0.0, _maxHeight),
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          height: 4,
                          width: 36,
                          margin: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            color: context.outlineVariant,
                          ),
                        ),
                        if (widget.child != null)
                          Expanded(child: widget.child!),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _dismiss() {
    _animateTo(0, onDone: () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _start(DragStartDetails event) {
    _slowController.stop();
    _dragStartGlobalY = event.globalPosition.dy;
    _dragStartHeight = _currentHeight;
  }

  void _update(DragUpdateDetails event) {
    final delta = _dragStartGlobalY - event.globalPosition.dy;
    setState(() {
      _currentHeight = (_dragStartHeight + delta).clamp(0.0, _maxHeight);
    });
  }

  void _end(DragEndDetails event) {
    final velocity = event.primaryVelocity ?? 0;
    if (velocity > 300 || _currentHeight < _maxHeight - 50) {
      _dismiss();
    } else {
      _animateTo(_maxHeight);
    }
  }
}
