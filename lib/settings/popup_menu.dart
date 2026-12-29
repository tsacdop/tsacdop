import 'package:flare_flutter/flare_actor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:line_icons/line_icons.dart';

import '../local_storage/key_value_storage.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';

class PopupMenuSetting extends StatefulWidget {
  const PopupMenuSetting({super.key});

  @override
  State<PopupMenuSetting> createState() => _PopupMenuSettingState();
}

class _PopupMenuSettingState extends State<PopupMenuSetting> {
  final _popupMenuStorage = KeyValueStorage(episodePopupMenuKey);
  final _tapToOpenStorage = KeyValueStorage(tapToOpenPopupMenuKey);

  late Future<List<int>> _episodeMenuFuture;
  late Future<bool> _tapToOpenFuture;

  @override
  void initState() {
    super.initState();
    _episodeMenuFuture = _getEpisodeMenu();
    _tapToOpenFuture = _getTapToOpenPopupMenu();
  }

  Future<List<int>> _getEpisodeMenu() => _popupMenuStorage.getMenu();

  Future<bool> _getTapToOpenPopupMenu() =>
      _tapToOpenStorage.getBool(defaultValue: false);

  Future<void> _saveEpisodeMenu(List<int> list) async {
    await _popupMenuStorage.saveMenu(list);
    if (mounted) {
      setState(() {
        _episodeMenuFuture = Future.value(List<int>.of(list));
      });
    }
  }

  Future<void> _saveTapToOpenPopupMenu(bool boo) async {
    await _tapToOpenStorage.saveBool(boo);
    if (mounted) {
      setState(() {
        _tapToOpenFuture = Future.value(boo);
      });
    }
  }

  void _toggleMenuItem(List<int> menu, int e) {
    final updated = List<int>.of(menu);
    final index = updated.indexOf(e);
    if (index < 0) return;
    updated[index] = e >= 10 ? e - 10 : e + 10;
    _saveEpisodeMenu(updated);
  }

  Widget _popupMenuItem(
    List<int> menu,
    int e, {
    required Widget icon,
    required String text,
    String description = '',
  }) {
    final isLockedPlay = e == 0;
    return ListTile(
      key: ObjectKey(text),
      enabled: !isLockedPlay,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      leading: SizedBox(
        width: 24,
        height: 24,
        child: Center(child: icon),
      ),
      title: Text(text),
      subtitle: Text(description),
      onTap: isLockedPlay ? null : () => _toggleMenuItem(menu, e),
      trailing: Checkbox(
        value: e < 10,
        onChanged: isLockedPlay ? null : (_) => _toggleMenuItem(menu, e),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final isDark = context.brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(s.settingsPopupMenu),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: CustomBackButton(),
          backgroundColor: context.background,
        ),
        body: SafeArea(
          top: false,
          child: FutureBuilder<List<int>>(
            future: _episodeMenuFuture,
            initialData: const [0, 1, 12, 13, 14, 15],
            builder: (context, snapshot) {
              final menu = snapshot.data ?? const [0, 1, 12, 13, 14, 15];
              return ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  Container(
                    color: context.surfaceContainerLow,
                    height: 200,
                    child: const FlareActor(
                      'assets/longtap.flr',
                      alignment: Alignment.center,
                      animation: 'longtap',
                      fit: BoxFit.contain,
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                    child: Text(
                      s.settingsPopupMenu,
                      style: context.textTheme.titleSmall?.copyWith(
                        color: context.accentColor,
                      ),
                    ),
                  ),
                  FutureBuilder<bool>(
                    future: _tapToOpenFuture,
                    initialData: false,
                    builder: (context, tapSnapshot) {
                      final tapToOpen = tapSnapshot.data ?? false;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 4,
                        ),
                        onTap: () => _saveTapToOpenPopupMenu(!tapToOpen),
                        title: Text(s.settingsTapToOpenPopupMenu),
                        subtitle: Text(s.settingsTapToOpenPopupMenuDes),
                        trailing: Switch(
                          value: tapToOpen,
                          onChanged: _saveTapToOpenPopupMenu,
                        ),
                      );
                    },
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Divider(height: 1),
                  ),
                  for (final e in menu)
                    switch (e % 10) {
                      0 => _popupMenuItem(
                        menu,
                        e,
                        icon: Icon(
                          LineIcons.playCircle,
                          size: 22,
                          color: context.accentColor,
                        ),
                        text: s.play,
                        description: s.popupMenuPlayDes,
                      ),
                      1 => _popupMenuItem(
                        menu,
                        e,
                        icon: Icon(
                          LineIcons.clock,
                          size: 22,
                          color: isDark
                              ? Colors.cyan.shade300
                              : Colors.cyan.shade700,
                        ),
                        text: s.later,
                        description: s.popupMenuLaterDes,
                      ),
                      2 => _popupMenuItem(
                        menu,
                        e,
                        icon: Icon(
                          LineIcons.heart,
                          size: 22,
                          color: isDark
                              ? Colors.red.shade300
                              : Colors.red.shade600,
                        ),
                        text: s.like,
                        description: s.popupMenuLikeDes,
                      ),
                      3 => _popupMenuItem(
                        menu,
                        e,
                        icon: SizedBox(
                          width: 22,
                          height: 22,
                          child: CustomPaint(
                            painter: ListenedAllPainter(
                              isDark
                                  ? Colors.blue.shade300
                                  : Colors.blue.shade700,
                              stroke: 1.5,
                            ),
                          ),
                        ),
                        text: s.markListened,
                        description: s.popupMenuMarkDes,
                      ),
                      4 => _popupMenuItem(
                        menu,
                        e,
                        icon: Icon(
                          LineIcons.download,
                          size: 22,
                          color: isDark
                              ? Colors.green.shade300
                              : Colors.green.shade700,
                        ),
                        text: s.download,
                        description: s.popupMenuDownloadDes,
                      ),
                      5 => _popupMenuItem(
                        menu,
                        e,
                        icon: Icon(
                          LineIcons.lightningBolt,
                          size: 22,
                          color: isDark
                              ? Colors.amber.shade300
                              : Colors.amber.shade800,
                        ),
                        text: s.playNext,
                        description: s.playNextDes,
                      ),
                      _ => const SizedBox.shrink(),
                    },
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
