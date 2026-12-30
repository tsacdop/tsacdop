import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:provider/provider.dart';
import 'package:tuple/tuple.dart';

import '../home/audioplayer.dart';
import '../local_storage/key_value_storage.dart';
import '../state/audio_state.dart';
import '../state/setting_state.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_dropdown.dart';
import '../widgets/custom_time_picker.dart';
import '../widgets/custom_widget.dart';

const List<int> kSecondsToSelect = [5, 10, 15, 20, 25, 30, 45, 60];
const List<double> kSpeedToSelect = [
  0.5,
  0.6,
  0.8,
  0.9,
  1.0,
  1.1,
  1.2,
  1.5,
  2.0,
  2.5,
  3.0,
  3.5,
  4.0,
  4.5,
  5.0,
];

class PlaySetting extends StatefulWidget {
  const PlaySetting({super.key});

  @override
  State<PlaySetting> createState() => _PlaySettingState();
}

class _PlaySettingState extends State<PlaySetting> {
  late Future<bool> _markListenedSkipFuture;

  @override
  void initState() {
    super.initState();
    _markListenedSkipFuture = _getMarkListenedSkip();
  }

  Widget _sectionHeader(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
    child: Text(
      title,
      style: context.textTheme.titleSmall?.copyWith(color: context.accentColor),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final settings = context.read<SettingState>();
    final audio = context.read<AudioPlayerNotifier>();
    final s = context.s;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(s.play),
          leading: CustomBackButton(),
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: context.background,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _sectionHeader(context, s.notificationSetting),
                const _NotificationLayout(),
                const Divider(height: 1),
                _sectionHeader(context, s.homeMenuPlaylist),
                Selector<SettingState, bool>(
                  selector: (_, settings) => settings.autoPlay ?? true,
                  builder: (_, data, _) => ListTile(
                    onTap: () => settings.setAutoPlay = !data,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    title: Text(s.settingsMenuAutoPlay),
                    subtitle: Text(s.settingsAutoPlayDes),
                    trailing: Switch(
                      value: data,
                      onChanged: (boo) => settings.setAutoPlay = boo,
                    ),
                  ),
                ),
                FutureBuilder<bool>(
                  initialData: false,
                  future: _markListenedSkipFuture,
                  builder: (context, snapshot) {
                    final value = snapshot.data ?? false;
                    return ListTile(
                      onTap: () => _saveMarkListenedSkip(!value),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: Text(s.settingsMarkListenedSkip),
                      subtitle: Text(s.settingsMarkListenedSkipDes),
                      trailing: Switch(
                        value: value,
                        onChanged: _saveMarkListenedSkip,
                      ),
                    );
                  },
                ),
                const Divider(height: 1),
                _sectionHeader(context, s.playback),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsFastForwardSec),
                  subtitle: Text(s.settingsFastForwardSecDes),
                  trailing: Selector<SettingState, int>(
                    selector: (_, settings) =>
                        settings.fastForwardSeconds ?? 30,
                    builder: (_, data, _) {
                      final safeVal = kSecondsToSelect.contains(data)
                          ? data
                          : 30;
                      return MyDropdownButton<int>(
                        hint: Text(s.secCount(safeVal)),
                        underline: const SizedBox.shrink(),
                        elevation: 1,
                        displayItemCount: 5,
                        isDense: true,
                        value: safeVal,
                        onChanged: (int value) =>
                            settings.setFastForwardSeconds = value,
                        items: kSecondsToSelect.map<DropdownMenuItem<int>>((e) {
                          return DropdownMenuItem<int>(
                            value: e,
                            child: Text(s.secCount(e)),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsRewindSec),
                  subtitle: Text(s.settingsRewindSecDes),
                  trailing: Selector<SettingState, int>(
                    selector: (_, settings) => settings.rewindSeconds ?? 10,
                    builder: (_, data, _) {
                      final safeVal = kSecondsToSelect.contains(data)
                          ? data
                          : 10;
                      return MyDropdownButton<int>(
                        hint: Text(s.secCount(safeVal)),
                        underline: const SizedBox.shrink(),
                        elevation: 1,
                        displayItemCount: 5,
                        isDense: true,
                        value: safeVal,
                        onChanged: (int value) =>
                            settings.setRewindSeconds = value,
                        items: kSecondsToSelect.map<DropdownMenuItem<int>>((e) {
                          return DropdownMenuItem<int>(
                            value: e,
                            child: Text(s.secCount(e)),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsBoostVolume),
                  subtitle: Text(s.settingsBoostVolumeDes),
                  trailing: Selector<AudioPlayerNotifier, int>(
                    selector: (_, audio) => audio.volumeGain,
                    builder: (_, volumeGain, _) {
                      const options = [2000, 3000, 4000];
                      final safeGain = options.contains(volumeGain)
                          ? volumeGain
                          : 2000;
                      return MyDropdownButton<int>(
                        hint: Text(_volumeEffect(context, safeGain)),
                        underline: const SizedBox.shrink(),
                        elevation: 1,
                        displayItemCount: 5,
                        isDense: true,
                        value: safeGain,
                        onChanged: (int value) => audio.setVolumeGain = value,
                        items: options.map<DropdownMenuItem<int>>((e) {
                          return DropdownMenuItem<int>(
                            value: e,
                            child: Text(_volumeEffect(context, e)),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                const _SpeedList(),
                Selector<AudioPlayerNotifier, bool>(
                  selector: (_, audio) => audio.resumeOnHeadphone,
                  builder: (_, enabled, _) => ListTile(
                    onTap: () =>
                        audio.setResumeOnHeadphone(enabled: !enabled),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    title: Text(s.settingsResumeOnHeadphone),
                    subtitle: Text(s.settingsResumeOnHeadphoneDes),
                    trailing: Switch(
                      value: enabled,
                      onChanged: (value) =>
                          audio.setResumeOnHeadphone(enabled: value),
                    ),
                  ),
                ),
                const Divider(height: 1),
                _sectionHeader(context, s.sleepTimer),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsSTDefaultTime),
                  subtitle: Text(s.settingsSTDefautTimeDes),
                  trailing: Selector<SettingState, int>(
                    selector: (_, settings) => settings.defaultSleepTimer ?? 30,
                    builder: (_, data, _) {
                      final safeMin = kMinsToSelect.contains(data) ? data : 30;
                      return MyDropdownButton<int>(
                        hint: Text(s.minsCount(safeMin)),
                        underline: const SizedBox.shrink(),
                        elevation: 1,
                        displayItemCount: 5,
                        isDense: true,
                        value: safeMin,
                        onChanged: (int value) =>
                            settings.setDefaultSleepTimer = value,
                        items: kMinsToSelect.map<DropdownMenuItem<int>>((e) {
                          return DropdownMenuItem<int>(
                            value: e,
                            child: Text(s.minsCount(e)),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
                Selector<SettingState, bool>(
                  selector: (_, settings) => settings.autoSleepTimer ?? false,
                  builder: (_, isAutoSleep, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        onTap: () => settings.setAutoSleepTimer = !isAutoSleep,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 4,
                        ),
                        title: Text(s.settingsSTAuto),
                        subtitle: Text(s.settingsSTAutoDes),
                        trailing: Switch(
                          value: isAutoSleep,
                          onChanged: (boo) => settings.setAutoSleepTimer = boo,
                        ),
                      ),
                      Opacity(
                        opacity: isAutoSleep ? 1.0 : 0.45,
                        child: IgnorePointer(
                          ignoring: !isAutoSleep,
                          child: Column(
                            children: [
                              ListTile(
                                enabled: isAutoSleep,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 4,
                                ),
                                title: Text(s.settingsSTMode),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: _modeWidget(context),
                                ),
                              ),
                              ListTile(
                                enabled: isAutoSleep,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 4,
                                ),
                                title: Text(s.schedule),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: _scheduleWidget(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _volumeEffect(BuildContext context, int i) {
    final s = context.s;
    if (i == 2000) {
      return s.playerHeightShort;
    } else if (i == 3000) {
      return s.playerHeightMed;
    }
    return s.playerHeightTall;
  }

  Future<bool> _getMarkListenedSkip() async {
    final storage = KeyValueStorage(markListenedAfterSkipKey);
    return storage.getBool(defaultValue: false);
  }

  Future<void> _saveMarkListenedSkip(bool boo) async {
    final storage = KeyValueStorage(markListenedAfterSkipKey);
    await storage.saveBool(boo);
    if (mounted) {
      setState(() {
        _markListenedSkipFuture = Future.value(boo);
      });
    }
  }

  Widget _modeWidget(BuildContext context) {
    final settings = Provider.of<SettingState>(context, listen: false);
    return Selector<SettingState, Tuple2<int, int>>(
      selector: (_, settings) => Tuple2(
        settings.autoSleepTimerMode ?? 0,
        settings.defaultSleepTimer ?? 30,
      ),
      builder: (_, data, _) {
        final mode = data.item1;
        final mins = data.item2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Material(
              color: mode == 0
                  ? context.accentColor
                  : context.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => settings.setAutoSleepTimerMode = 0,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    context.s.endOfEpisode,
                    style: context.textTheme.labelLarge?.copyWith(
                      color: mode == 0 ? context.onPrimary : context.onSurface,
                    ),
                  ),
                ),
              ),
            ),
            Material(
              color: mode == 1
                  ? context.accentColor
                  : context.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => settings.setAutoSleepTimerMode = 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    context.s.minsCount(mins),
                    style: context.textTheme.labelLarge?.copyWith(
                      color: mode == 1 ? context.onPrimary : context.onSurface,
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

  Widget _scheduleWidget(BuildContext context) {
    final settings = Provider.of<SettingState>(context, listen: false);
    final s = context.s;
    return Selector<SettingState, Tuple2<int, int>>(
      selector: (_, settings) => Tuple2(
        settings.autoSleepTimerStart ?? 1380,
        settings.autoSleepTimerEnd ?? 360,
      ),
      builder: (_, data, _) {
        final startMinutes = data.item1;
        final endMinutes = data.item2;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Material(
              color: context.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () async {
                  final timeOfDay = await showCustomTimePicker(
                    context: context,
                    cancelText: s.cancel,
                    confirmText: s.confirm,
                    helpText: '',
                    initialTime: TimeOfDay(
                      hour: startMinutes ~/ 60,
                      minute: startMinutes % 60,
                    ),
                  );
                  if (timeOfDay != null) {
                    final nextStart = timeOfDay.hour * 60 + timeOfDay.minute;
                    if (nextStart != endMinutes) {
                      settings.setAutoSleepTimerStart = nextStart;
                    } else {
                      Fluttertoast.showToast(
                        msg: s.toastTimeEqualEnd,
                        gravity: ToastGravity.BOTTOM,
                      );
                    }
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    s.from(startMinutes.toTime),
                    style: context.textTheme.labelLarge?.copyWith(
                      color: context.onSurface,
                    ),
                  ),
                ),
              ),
            ),
            Icon(
              Icons.arrow_forward_rounded,
              size: 16,
              color: context.onSurfaceVariant,
            ),
            Material(
              color: context.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () async {
                  final timeOfDay = await showCustomTimePicker(
                    context: context,
                    cancelText: s.cancel,
                    confirmText: s.confirm,
                    helpText: '',
                    initialTime: TimeOfDay(
                      hour: endMinutes ~/ 60,
                      minute: endMinutes % 60,
                    ),
                  );
                  if (timeOfDay != null) {
                    final nextEnd = timeOfDay.hour * 60 + timeOfDay.minute;
                    if (nextEnd != startMinutes) {
                      settings.setAutoSleepTimerEnd = nextEnd;
                    } else {
                      Fluttertoast.showToast(
                        msg: s.toastTimeEqualStart,
                        gravity: ToastGravity.BOTTOM,
                      );
                    }
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    s.to(endMinutes.toTime),
                    style: context.textTheme.labelLarge?.copyWith(
                      color: context.onSurface,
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

class _NotificationLayout extends StatefulWidget {
  const _NotificationLayout();

  @override
  __NotificationLayoutState createState() => __NotificationLayoutState();
}

class __NotificationLayoutState extends State<_NotificationLayout> {
  late Future<int> _layoutFuture;

  @override
  void initState() {
    super.initState();
    _layoutFuture = _getNotificationLayout();
  }

  Future<int> _getNotificationLayout() async {
    final storage = KeyValueStorage(notificationLayoutKey);
    return storage.getInt(defaultValue: 0);
  }

  Future<void> _setNotificationLayout(int index) async {
    final storage = KeyValueStorage(notificationLayoutKey);
    await storage.saveInt(index);
    if (mounted) {
      setState(() {
        _layoutFuture = Future.value(index);
      });
    }
  }

  Widget _notificationIcon(
    IconData icon,
    String des, {
    required bool isSelected,
  }) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            color: isSelected ? context.accentColor : context.onSurface,
          ),
          const SizedBox(height: 6),
          Text(
            des,
            style: context.textTheme.labelSmall?.copyWith(
              color: context.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _notificationOptions(int index, {required int selected}) {
    final s = context.s;
    final isSelected = index == selected;
    final playPauseLabel = '${s.play} | ${s.pause}';
    final items = switch (index) {
      0 => [
        (Icons.pause_circle_filled, playPauseLabel),
        (Icons.fast_forward, s.fastForward),
        (Icons.skip_next, s.skipToNext),
        (Icons.close, s.stop),
      ],
      1 => [
        (Icons.pause_circle_filled, playPauseLabel),
        (Icons.fast_rewind, s.fastRewind),
        (Icons.skip_next, s.skipToNext),
        (Icons.close, s.stop),
      ],
      _ => [
        (Icons.fast_rewind, s.fastRewind),
        (Icons.pause_circle_filled, playPauseLabel),
        (Icons.fast_forward, s.fastForward),
        (Icons.close, s.stop),
      ],
    };

    return Material(
      color: isSelected
          ? context.accentColor.withValues(alpha: 0.14)
          : context.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _setNotificationLayout(index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          decoration: BoxDecoration(
            border: Border.all(
              color: isSelected ? context.accentColor : context.outlineVariant,
              width: isSelected ? 1.5 : 1,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final item in items)
                _notificationIcon(item.$1, item.$2, isSelected: isSelected),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: FutureBuilder<int>(
        future: _layoutFuture,
        initialData: 0,
        builder: (context, snapshot) {
          final selected = snapshot.data ?? 0;
          return Column(
            children: [
              _notificationOptions(0, selected: selected),
              const SizedBox(height: 12),
              _notificationOptions(1, selected: selected),
              const SizedBox(height: 12),
              _notificationOptions(2, selected: selected),
            ],
          );
        },
      ),
    );
  }
}

class _SpeedList extends StatefulWidget {
  const _SpeedList();

  @override
  __SpeedListState createState() => __SpeedListState();
}

class __SpeedListState extends State<_SpeedList> {
  late Future<List<double>> _speedListFuture;

  @override
  void initState() {
    super.initState();
    _speedListFuture = _getSpeedList();
  }

  Future<List<double>> _getSpeedList() async {
    final storage = KeyValueStorage(speedListKey);
    return storage.getSpeedList();
  }

  Future<void> _saveSpeedList(List<double> list) async {
    final storage = KeyValueStorage(speedListKey);
    await storage.saveSpeedList(list);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      title: Text(s.settingsSpeeds),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          Text(s.settingsSpeedsDes),
          const SizedBox(height: 10),
          FutureBuilder<List<double>>(
            future: _speedListFuture,
            initialData: const [],
            builder: (context, snapshot) {
              final speedSelected = List<double>.of(snapshot.data ?? const []);
              return Wrap(
                spacing: 8,
                runSpacing: 4,
                children: kSpeedToSelect.map((e) {
                  final isSelected = speedSelected.contains(e);
                  return FilterChip(
                    key: ValueKey<double>(e),
                    label: Text('X ${e.toStringAsFixed(1)}'),
                    selectedColor: context.accentColor,
                    backgroundColor: context.surfaceContainerLow,
                    side: BorderSide(
                      color: isSelected
                          ? context.accentColor
                          : context.outlineVariant,
                    ),
                    labelStyle: TextStyle(
                      color: isSelected ? context.onPrimary : context.onSurface,
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                    elevation: 0,
                    showCheckmark: false,
                    selected: isSelected,
                    onSelected: (value) async {
                      if (!value && speedSelected.length <= 1) return;
                      if (!value) {
                        speedSelected.remove(e);
                      } else if (!speedSelected.contains(e)) {
                        speedSelected.add(e);
                      }
                      await _saveSpeedList(speedSelected);
                      if (mounted) {
                        setState(() {
                          _speedListFuture = Future.value(
                            List<double>.from(speedSelected),
                          );
                        });
                      }
                    },
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
