import 'dart:math' as math;

import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:line_icons/line_icons.dart';
import 'package:provider/provider.dart';

import '../state/podcast_group.dart';
import '../state/setting_state.dart';
import '../util/extension_helper.dart';
import '../util/pageroute.dart';
import '../widgets/custom_widget.dart';
import '../widgets/feature_discovery.dart';
import '../widgets/general_dialog.dart';
import 'custom_tabview.dart';
import 'podcast_group.dart';
import 'podcastlist.dart';

class PodcastManage extends StatefulWidget {
  const PodcastManage({super.key});

  @override
  _PodcastManageState createState() => _PodcastManageState();
}

class _PodcastManageState extends State<PodcastManage>
    with SingleTickerProviderStateMixin {
  bool _showSetting = false;
  late final AnimationController _menuController;
  late final Animation<double> _menuAnimation;
  late final Animation<Offset> _slideAnimation;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _menuController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    _menuAnimation = CurvedAnimation(
      parent: _menuController,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.25),
      end: Offset.zero,
    ).animate(_menuAnimation);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      FeatureDiscovery.discoverFeatures(context, const <String>{
        addGroupFeature,
        configureGroup,
        configurePodcast,
      });
    });
  }

  @override
  void dispose() {
    _menuController.dispose();
    super.dispose();
  }

  Future<void> _closeSpeedDial() async {
    await _menuController.reverse();
    if (mounted) {
      setState(() => _showSetting = false);
    }
  }

  Widget _speedDialPill({
    required IconData icon,
    required String label,
    required Color foregroundColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: context.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(22),
      elevation: 3,
      shadowColor: Colors.black26,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 42),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, color: foregroundColor, size: 18),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: context.textTheme.labelLarge?.copyWith(
                    color: foregroundColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final groupListState = context.read<GroupList>();
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          backgroundColor: context.background,
          scrolledUnderElevation: 0,
          title: Text(s.groups(2)),
          leading: const CustomBackButton(),
          systemOverlayStyle: context.overlay,
          actions: <Widget>[
            featureDiscoveryOverlay(
              context,
              featureId: addGroupFeature,
              tapTarget: const Icon(Icons.add),
              title: s.featureDiscoveryGroup,
              backgroundColor: context.accentColor,
              description: s.featureDiscoveryGroupDes,
              buttonColor: context.accentColor,
              child: IconButton(
                tooltip: s.newGroup,
                onPressed: () => showGeneralDialog(
                  context: context,
                  barrierDismissible: true,
                  barrierLabel: MaterialLocalizations.of(
                    context,
                  ).modalBarrierDismissLabel,
                  barrierColor: Colors.black54,
                  transitionDuration: const Duration(milliseconds: 200),
                  pageBuilder: (context, animation, secondaryAnimation) =>
                      const AddGroup(),
                ),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ),
            Selector<SettingState, bool?>(
              selector: (_, setting) => setting.openAllPodcastDefalt,
              builder: (_, data, _) {
                if (data ?? false) return const SizedBox.shrink();
                return IconButton(
                  tooltip: s.podcast(2),
                  onPressed: () => Navigator.push(
                    context,
                    ScaleRoute(page: const PodcastList()),
                  ),
                  icon: const Icon(Icons.all_out),
                );
              },
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: PopScope<void>(
            onPopInvokedWithResult: (didPop, result) {
              if (didPop) groupListState.clearOrderChanged();
            },
            child: Consumer<GroupList>(
              builder: (_, groupList, _) {
                final groups = groupList.groups;
                if (groups.isEmpty) return const SizedBox.shrink();
                final safeIndex = _index.clamp(0, groups.length - 1);
                return Stack(
                  children: <Widget>[
                    ColoredBox(
                      color: context.background,
                      child: CustomTabView(
                        itemCount: groups.length,
                        tabBuilder: (context, index) => Tab(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: Center(
                              child: Text(groups[index]?.name ?? ''),
                            ),
                          ),
                        ),
                        pageBuilder: (context, index) =>
                            featureDiscoveryOverlay(
                              context,
                              featureId: configurePodcast,
                              tapTarget: Text(s.podcast(1)),
                              title: s.featureDiscoveryGroupPodcast,
                              backgroundColor: context.accentColor,
                              buttonColor: context.accentColor,
                              description: s.featureDiscoveryGroupPodcastDes,
                              child: PodcastGroupList(
                                group: groups[index],
                                key: ValueKey<String>(groups[index]!.id),
                              ),
                            ),
                        onPositionChange: (value) {
                          final next = (value ?? 0).clamp(0, groups.length - 1);
                          if (next != _index && mounted) {
                            setState(() => _index = next);
                          }
                        },
                      ),
                    ),
                    if (_showSetting)
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _menuController,
                          builder: (context, _) => GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _closeSpeedDial,
                            child: ColoredBox(
                              color: Colors.black.withValues(
                                alpha:
                                    0.45 *
                                    math.min(_menuController.value * 1.5, 1.0),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_showSetting)
                      Positioned(
                        right: 24,
                        bottom: 92 + bottomPadding,
                        child: FadeTransition(
                          opacity: _menuAnimation,
                          child: SlideTransition(
                            position: _slideAnimation,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                _speedDialPill(
                                  icon: Icons.text_fields_rounded,
                                  label: s.editGroupName,
                                  foregroundColor: context.onSurface,
                                  onTap: () {
                                    _menuController.reverse();
                                    setState(() => _showSetting = false);
                                    if (safeIndex == 0) {
                                      Fluttertoast.showToast(
                                        msg: s.toastHomeGroupNotSupport,
                                        gravity: ToastGravity.BOTTOM,
                                      );
                                    } else {
                                      showGeneralDialog(
                                        context: context,
                                        barrierDismissible: true,
                                        barrierLabel: MaterialLocalizations.of(
                                          context,
                                        ).modalBarrierDismissLabel,
                                        barrierColor: Colors.black54,
                                        transitionDuration: const Duration(
                                          milliseconds: 220,
                                        ),
                                        pageBuilder:
                                            (
                                              context,
                                              animation,
                                              secondaryAnimation,
                                            ) => RenameGroup(
                                              group: groups[safeIndex],
                                            ),
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),
                                _speedDialPill(
                                  icon: Icons.delete_outline_rounded,
                                  label: s.remove,
                                  foregroundColor: context.error,
                                  onTap: () {
                                    _menuController.reverse();
                                    setState(() => _showSetting = false);
                                    if (safeIndex == 0) {
                                      Fluttertoast.showToast(
                                        msg: s.toastHomeGroupNotSupport,
                                        gravity: ToastGravity.BOTTOM,
                                      );
                                    } else {
                                      generalDialog(
                                        context,
                                        title: Text(s.removeConfirm),
                                        content: Text(s.groupRemoveConfirm),
                                        actions: <Widget>[
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(context).pop(),
                                            child: Text(
                                              s.cancel,
                                              style: TextStyle(
                                                color: context.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: () {
                                              final target = groups[safeIndex]!;
                                              if (safeIndex ==
                                                  groupList.groups.length - 1) {
                                                setState(() {
                                                  _index = math.max(
                                                    0,
                                                    safeIndex - 1,
                                                  );
                                                });
                                              }
                                              groupList.delGroup(target);
                                              Navigator.of(context).pop();
                                            },
                                            child: Text(
                                              s.confirm,
                                              style: TextStyle(
                                                color: context.error,
                                              ),
                                            ),
                                          ),
                                        ],
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 24,
                      bottom: 24 + bottomPadding,
                      child: _saveButton(groupList, safeIndex),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _saveButton(GroupList groupList, int safeIndex) {
    final s = context.s;
    final currentGroup = groupList.groups[safeIndex];
    final hasOrderChanges = groupList.orderChanged.contains(currentGroup);
    final bgColor = hasOrderChanges ? context.error : context.accentColor;
    final fgColor = hasOrderChanges
        ? context.colorScheme.onError
        : context.onPrimary;

    return featureDiscoveryOverlay(
      context,
      featureId: configureGroup,
      tapTarget: const Icon(Icons.menu),
      title: s.featureDiscoveryEditGroup,
      backgroundColor: context.accentColor,
      description: s.featureDiscoveryEditGroupDes,
      buttonColor: context.accentColor,
      child: Material(
        color: bgColor,
        shape: const CircleBorder(),
        elevation: 4,
        shadowColor: Colors.black38,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () async {
            if (!hasOrderChanges) {
              if (!_showSetting) {
                setState(() => _showSetting = true);
                _menuController.forward();
              } else {
                await _closeSpeedDial();
              }
            } else {
              groupList.saveOrder(currentGroup);
              groupList.drlFromOrderChanged(currentGroup!.name);
              Fluttertoast.showToast(
                msg: s.toastSettingSaved,
                gravity: ToastGravity.BOTTOM,
              );
            }
          },
          child: SizedBox(
            width: 56,
            height: 56,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(scale: animation, child: child),
                ),
                child: hasOrderChanges
                    ? Icon(
                        LineIcons.save,
                        key: const ValueKey('save'),
                        color: fgColor,
                        size: 26,
                      )
                    : AnimatedIcon(
                        key: const ValueKey('menu'),
                        color: fgColor,
                        icon: AnimatedIcons.menu_close,
                        progress: _menuController,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AddGroup extends StatefulWidget {
  const AddGroup({super.key});

  @override
  _AddGroupState createState() => _AddGroupState();
}

class _AddGroupState extends State<AddGroup> {
  late final TextEditingController _controller;
  String _newGroup = '';
  int _error = 0;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(GroupList groupList) {
    final trimmed = _newGroup.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = 2);
      return;
    }
    final existingNames = groupList.groups.map((e) => e?.name).toList();
    if (existingNames.contains(trimmed)) {
      setState(() => _error = 1);
      return;
    }
    groupList.addGroup(PodcastGroup(trimmed));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final groupList = Provider.of<GroupList>(context, listen: false);
    return SafeArea(
      top: false,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        elevation: 2,
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              s.cancel,
              style: TextStyle(color: context.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: () => _submit(groupList),
            child: Text(
              s.confirm,
              style: TextStyle(color: context.accentColor),
            ),
          ),
        ],
        title: SizedBox(width: context.width - 160, child: Text(s.newGroup)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                hintText: s.newGroup,
                filled: true,
                focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: context.accentColor,
                    width: 2.0,
                  ),
                ),
                enabledBorder: UnderlineInputBorder(
                  borderSide: BorderSide(
                    color: context.outlineVariant,
                    width: 1.5,
                  ),
                ),
              ),
              cursorRadius: const Radius.circular(2),
              autofocus: true,
              maxLines: 1,
              textInputAction: TextInputAction.done,
              controller: _controller,
              onChanged: (value) {
                _newGroup = value;
                if (_error != 0) {
                  setState(() => _error = 0);
                }
              },
              onSubmitted: (_) => _submit(groupList),
            ),
            if (_error != 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _error == 1 ? s.groupExisted : s.playlistNameEmpty,
                  style: context.textTheme.bodySmall?.copyWith(
                    color: context.error,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
