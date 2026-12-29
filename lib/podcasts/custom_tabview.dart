import 'package:flutter/material.dart';
import 'package:tsacdop/util/extension_helper.dart';

class CustomTabView extends StatefulWidget {
  final int itemCount;
  final IndexedWidgetBuilder tabBuilder;
  final IndexedWidgetBuilder pageBuilder;
  final ValueChanged<int?>? onPositionChange;
  final ValueChanged<double>? onScroll;
  final int? initPosition;

  const CustomTabView({
    super.key,
    required this.itemCount,
    required this.tabBuilder,
    required this.pageBuilder,
    this.onPositionChange,
    this.onScroll,
    this.initPosition,
  });

  @override
  _CustomTabsState createState() => _CustomTabsState();
}

class _CustomTabsState extends State<CustomTabView>
    with TickerProviderStateMixin {
  late TabController controller;
  late int _currentCount;
  late int _currentPosition;

  @override
  void initState() {
    super.initState();
    _currentPosition = (widget.initPosition ?? 0).clamp(
      0,
      widget.itemCount > 0 ? widget.itemCount - 1 : 0,
    );
    _currentCount = widget.itemCount;
    controller = TabController(
      length: widget.itemCount,
      vsync: this,
      initialIndex: _currentPosition,
    );
    controller.addListener(onPositionChange);
    controller.animation?.addListener(onScroll);
  }

  @override
  void didUpdateWidget(CustomTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_currentCount != widget.itemCount) {
      controller.animation?.removeListener(onScroll);
      controller.removeListener(onPositionChange);
      controller.dispose();

      if (widget.initPosition != null) {
        _currentPosition = widget.initPosition!;
      }

      if (_currentPosition > widget.itemCount - 1) {
        _currentPosition = widget.itemCount - 1;
        if (_currentPosition < 0) _currentPosition = 0;
        if (widget.onPositionChange != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              widget.onPositionChange?.call(_currentPosition);
            }
          });
        }
      }

      _currentCount = widget.itemCount;
      controller = TabController(
        length: widget.itemCount,
        vsync: this,
        initialIndex: _currentPosition,
      );
      controller.addListener(onPositionChange);
      controller.animation?.addListener(onScroll);
    } else if (widget.initPosition != null &&
        widget.initPosition != oldWidget.initPosition) {
      final target = widget.initPosition!.clamp(
        0,
        widget.itemCount > 0 ? widget.itemCount - 1 : 0,
      );
      controller.animateTo(target);
    }
  }

  @override
  void dispose() {
    controller.animation?.removeListener(onScroll);
    controller.removeListener(onPositionChange);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          alignment: Alignment.centerLeft,
          height: 56.0,
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: TabBar(
            dividerHeight: 0,
            indicatorSize: TabBarIndicatorSize.label,
            padding: const EdgeInsets.symmetric(horizontal: 10.0),
            labelPadding: const EdgeInsets.symmetric(horizontal: 6.0),
            indicatorPadding: EdgeInsets.zero,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            overlayColor: const WidgetStatePropertyAll<Color>(
              Colors.transparent,
            ),
            splashFactory: NoSplash.splashFactory,
            controller: controller,
            labelColor: context.onPrimary,
            unselectedLabelColor: context.onSurfaceVariant,
            indicator: BoxDecoration(
              borderRadius: const BorderRadius.all(Radius.circular(18)),
              color: context.accentColor,
            ),
            tabs: List.generate(
              widget.itemCount,
              (index) => widget.tabBuilder(context, index),
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: controller,
            children: List.generate(
              widget.itemCount,
              (index) => widget.pageBuilder(context, index),
            ),
          ),
        ),
      ],
    );
  }

  void onPositionChange() {
    if (controller.index != _currentPosition) {
      _currentPosition = controller.index;
      widget.onPositionChange?.call(_currentPosition);
    }
  }

  void onScroll() {
    final animation = controller.animation;
    if (animation != null) {
      widget.onScroll?.call(animation.value);
    }
  }
}
