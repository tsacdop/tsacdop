import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';

import '../state/podcast_group.dart';
import '../type/podcastlocal.dart';
import '../util/extension_helper.dart';
import '../widgets/general_dialog.dart';
import '../widgets/image_cache_helper.dart';
import 'podcast_settings.dart';

class PodcastGroupList extends StatefulWidget {
  final PodcastGroup? group;
  const PodcastGroupList({this.group, super.key});
  @override
  _PodcastGroupListState createState() => _PodcastGroupListState();
}

class _PodcastGroupListState extends State<PodcastGroupList> {
  PodcastGroup? _group;
  @override
  void initState() {
    super.initState();
    _group = widget.group;
  }

  @override
  void didUpdateWidget(PodcastGroupList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.group != widget.group) {
      setState(() => _group = widget.group);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    final podcasts = _group?.podcasts ?? const <PodcastLocal>[];
    if (_group == null || podcasts.isEmpty) {
      return ColoredBox(
        color: context.background,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.podcasts_rounded,
                  size: 48,
                  color: context.onSurfaceVariant.withValues(alpha: 0.45),
                ),
                const SizedBox(height: 12),
                Text(
                  context.s.noPodcastGroup,
                  textAlign: TextAlign.center,
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: context.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return ColoredBox(
      color: context.background,
      child: ReorderableListView.builder(
        buildDefaultDragHandles: false,
        padding: EdgeInsets.only(bottom: 96 + bottomPadding),
        proxyDecorator: (child, index, animation) {
          return Material(
            elevation: 6,
            color: context.primaryColor,
            shadowColor: Colors.black26,
            child: child,
          );
        },
        onReorderItem: (oldIndex, newIndex) {
          setState(() {
            _group!.reorderGroup(oldIndex, newIndex);
          });
          context.read<GroupList>().addToOrderChanged(_group);
        },
        itemCount: podcasts.length,
        itemBuilder: (context, index) {
          final podcastLocal = podcasts[index];
          return ColoredBox(
            key: ValueKey(podcastLocal.id ?? podcastLocal.rssUrl),
            color: context.primaryColor,
            child: _PodcastCard(
              podcastLocal: podcastLocal,
              group: _group,
              index: index,
            ),
          );
        },
      ),
    );
  }
}

class _PodcastCard extends StatefulWidget {
  final PodcastLocal? podcastLocal;
  final PodcastGroup? group;
  final int index;
  const _PodcastCard({
    this.podcastLocal,
    this.group,
    required this.index,
  });
  @override
  __PodcastCardState createState() => __PodcastCardState();
}

class __PodcastCardState extends State<_PodcastCard> {
  bool _addGroup = false;
  late List<PodcastGroup?> _selectedGroups;
  List<PodcastGroup?> _belongGroups = const [];

  @override
  void initState() {
    super.initState();
    _belongGroups = context.read<GroupList>().getPodcastGroup(
      widget.podcastLocal!.id,
    );
    _selectedGroups = List<PodcastGroup?>.from(_belongGroups);
  }

  void _toggleGroupEditor() {
    setState(() {
      _addGroup = !_addGroup;
      if (_addGroup) {
        _selectedGroups = List<PodcastGroup?>.from(_belongGroups);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final groupList = context.read<GroupList>();
    return Selector<GroupList, String>(
      selector: (_, gl) => gl
          .getPodcastGroup(widget.podcastLocal!.id)
          .map((g) => '${g?.id ?? ''}:${g?.name ?? ''}')
          .join('|'),
      builder: (context, _, _) {
        _belongGroups = groupList.getPodcastGroup(widget.podcastLocal!.id);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: _toggleGroupEditor,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      ReorderableDragStartListener(
                        index: widget.index,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            color: context.onSurfaceVariant,
                            size: 22,
                          ),
                        ),
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Image(
                            image: resizedPodcastAvatar(
                              widget.podcastLocal!,
                              48,
                              context,
                            ),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              widget.podcastLocal!.title ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (_belongGroups.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: _belongGroups.map((group) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: context.surfaceContainerHigh,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      group?.name ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.textTheme.labelSmall
                                          ?.copyWith(
                                            color: context.onSurfaceVariant,
                                          ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _addGroup ? Icons.expand_less_rounded : Icons.add,
                          color: _addGroup
                              ? context.accentColor
                              : context.onSurfaceVariant,
                        ),
                        tooltip: s.groups(1),
                        onPressed: _toggleGroupEditor,
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.more_vert,
                          color: context.onSurfaceVariant,
                        ),
                        tooltip: s.menu,
                        onPressed: () =>
                            generalSheet(
                              context,
                              title: widget.podcastLocal!.title,
                              child: PodcastSetting(
                                podcastLocal: widget.podcastLocal,
                              ),
                            ).then((value) {
                              if (mounted) setState(() {});
                            }),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              ),
            ),
            if (_addGroup)
              Container(
                width: double.infinity,
                color: context.surfaceContainerLow,
                padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: <Widget>[
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: groupList.groups.map<Widget>((group) {
                          final isSelected = _selectedGroups.contains(group);
                          return FilterChip(
                            key: ValueKey<String>(group!.id),
                            label: Text(group.name ?? ''),
                            selected: isSelected,
                            onSelected: (value) {
                              setState(() {
                                if (!value) {
                                  _selectedGroups.remove(group);
                                } else if (!_selectedGroups.contains(group)) {
                                  _selectedGroups.add(group);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconButton(
                          icon: Icon(
                            Icons.close_rounded,
                            color: context.onSurfaceVariant,
                          ),
                          tooltip: s.cancel,
                          onPressed: () => setState(() {
                            _addGroup = false;
                            _selectedGroups = List<PodcastGroup?>.from(
                              _belongGroups,
                            );
                          }),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.check_rounded,
                            color: context.accentColor,
                          ),
                          tooltip: s.confirm,
                          onPressed: () async {
                            if (_selectedGroups.isNotEmpty) {
                              final updated = List<PodcastGroup?>.from(
                                _selectedGroups,
                              );
                              setState(() {
                                _addGroup = false;
                              });
                              await groupList.changeGroup(
                                widget.podcastLocal!,
                                updated,
                              );
                              Fluttertoast.showToast(
                                msg: s.toastSettingSaved,
                                gravity: ToastGravity.BOTTOM,
                              );
                            } else {
                              Fluttertoast.showToast(
                                msg: s.toastOneGroup,
                                gravity: ToastGravity.BOTTOM,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            Divider(
              height: 1,
              thickness: 1,
              color: context.outlineVariant.withValues(alpha: 0.4),
            ),
          ],
        );
      },
    );
  }
}

class RenameGroup extends StatefulWidget {
  final PodcastGroup? group;
  const RenameGroup({this.group, super.key});
  @override
  _RenameGroupState createState() => _RenameGroupState();
}

class _RenameGroupState extends State<RenameGroup> {
  late final TextEditingController _controller;
  late String _newName;
  int _error = 0;

  @override
  void initState() {
    super.initState();
    _newName = widget.group?.name ?? '';
    _controller = TextEditingController(text: _newName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(GroupList groupList) {
    final trimmed = _newName.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = 2);
      return;
    }
    if (trimmed == widget.group!.name) {
      Navigator.of(context).pop();
      return;
    }
    final existingNames = groupList.groups.map((e) => e?.name).toList();
    if (existingNames.contains(trimmed)) {
      setState(() => _error = 1);
      return;
    }
    final newGroup = PodcastGroup(
      trimmed,
      color: widget.group!.color,
      id: widget.group!.id,
      podcastList: widget.group!.podcastList,
    );
    groupList.updateGroup(newGroup);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final groupList = Provider.of<GroupList>(context, listen: false);
    final s = context.s;
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(18)),
      ),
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
      title: SizedBox(
        width: context.width - 160,
        child: Text(s.editGroupName),
      ),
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
              filled: true,
              focusedBorder: UnderlineInputBorder(
                borderSide: BorderSide(color: context.accentColor, width: 2.0),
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
              _newName = value;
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
    );
  }
}
