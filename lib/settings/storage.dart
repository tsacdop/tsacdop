import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../local_storage/key_value_storage.dart';
import '../settings/downloads_manage.dart';
import '../state/setting_state.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_dropdown.dart';
import '../widgets/custom_widget.dart';
import '../widgets/general_dialog.dart';

class StorageSetting extends StatefulWidget {
  const StorageSetting({super.key});

  @override
  State<StorageSetting> createState() => _StorageSettingState();
}

class _StorageSettingState extends State<StorageSetting>
    with SingleTickerProviderStateMixin {
  final KeyValueStorage cacheStorage = KeyValueStorage(cacheMaxKey);
  final KeyValueStorage _autoDownloadNetworkStorage = KeyValueStorage(
    autoDownloadNetworkKey,
  );
  final KeyValueStorage _downloadPositionStorage = KeyValueStorage(
    downloadPositionKey,
  );
  final KeyValueStorage _autoDeleteStorage = KeyValueStorage(autoDeleteKey);
  final KeyValueStorage _deleteAfterPlayedStorage = KeyValueStorage(
    deleteAfterPlayedKey,
  );

  AnimationController? _controller;
  late Animation<double> _animation;
  final ValueNotifier<double> _cacheValue = ValueNotifier<double>(100);
  List<String>? _dirs;
  bool _autoDownloadNetwork = false;
  int _downloadPosition = 0;
  int _autoDeleteDays = 30;
  bool _deleteAfterPlayed = false;

  static const _autoDeleteOptions = <int>[-1, 5, 10, 15, 30];

  @override
  void initState() {
    super.initState();
    _loadInitialSettings();
  }

  Future<void> _loadInitialSettings() async {
    final results = await Future.wait<Object?>([
      _getCacheMaxValue(),
      _getAutoDownloadNetwork(),
      _getDownloadPosition(),
      _getAutoDeleteDays(),
      _getDeleteAfterPlayed(),
    ]);
    if (!mounted) return;
    final cacheMb = (results[0] as int).clamp(100, 1000);
    setState(() {
      _autoDownloadNetwork = results[1] as bool;
      _downloadPosition = results[2] as int? ?? 0;
      final loadedDays = results[3] as int? ?? 30;
      _autoDeleteDays = _autoDeleteOptions.contains(loadedDays)
          ? loadedDays
          : 30;
      _deleteAfterPlayed = results[4] as bool;
    });
    if (cacheMb > 100) {
      _controller = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: (cacheMb * 1.5).round()),
      );
      _animation =
          Tween<double>(begin: 100, end: cacheMb.toDouble()).animate(
            CurvedAnimation(curve: Curves.easeOutQuart, parent: _controller!),
          )..addListener(() {
            _cacheValue.value = _animation.value.clamp(100.0, 1000.0);
          });
      _controller!.forward();
    } else {
      _cacheValue.value = cacheMb.toDouble();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _cacheValue.dispose();
    super.dispose();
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
    final s = context.s;
    final settings = Provider.of<SettingState>(context, listen: false);
    final dirs = _dirs;
    final selectedDir =
        dirs != null &&
            _downloadPosition >= 0 &&
            _downloadPosition < dirs.length
        ? dirs[_downloadPosition]
        : '';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(s.settingStorage),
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
                _sectionHeader(context, s.network),
                Selector<SettingState, bool>(
                  selector: (_, settings) => settings.downloadUsingData ?? true,
                  builder: (_, data, _) => ListTile(
                    onTap: () => settings.downloadUsingData = !data,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    title: Text(s.settingsNetworkCellular),
                    subtitle: Text(s.settingsNetworkCellularDes),
                    trailing: Switch(
                      value: data,
                      onChanged: (value) => settings.downloadUsingData = value,
                    ),
                  ),
                ),
                ListTile(
                  onTap: () => _setAutoDownloadNetwork(!_autoDownloadNetwork),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsNetworkCellularAuto),
                  subtitle: Text(s.settingsNetworkCellularAutoDes),
                  trailing: Switch(
                    value: _autoDownloadNetwork,
                    onChanged: _setAutoDownloadNetwork,
                  ),
                ),
                const Divider(height: 1),
                _sectionHeader(context, s.settingStorage),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => DownloadsManage()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.download),
                  subtitle: Text(s.settingsManageDownloadDes),
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsDownloadPosition),
                  subtitle: Text(
                    selectedDir,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: dirs == null || dirs.isEmpty
                      ? null
                      : () {
                          var sheetSelection = _downloadPosition;
                          generalSheet(
                            context,
                            title: s.settingsDownloadPosition,
                            child: StatefulBuilder(
                              builder: (sheetContext, setSheetState) {
                                Future<void> handleSelect(int? index) async {
                                  if (index == null) return;
                                  setSheetState(() => sheetSelection = index);
                                  await _setDownloadPosition(index);
                                  if (sheetContext.mounted) {
                                    Navigator.of(sheetContext).pop();
                                  }
                                }

                                return RadioGroup<int>(
                                  groupValue: sheetSelection,
                                  onChanged: handleSelect,
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      top: 4,
                                      bottom: 16,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        for (var i = 0; i < dirs.length; i++)
                                          ListTile(
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  horizontal: 20,
                                                ),
                                            title: Text(
                                              dirs[i],
                                              style:
                                                  context.textTheme.bodyMedium,
                                            ),
                                            onTap: () => handleSelect(i),
                                            trailing: Radio<int>(value: i),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsAutoDelete),
                  subtitle: Text(s.settingsAutoDeleteDes),
                  trailing: MyDropdownButton<int>(
                    hint: _autoDeleteDays == -1
                        ? Text(s.daysCount(0))
                        : Text(s.daysCount(_autoDeleteDays)),
                    underline: const SizedBox.shrink(),
                    elevation: 1,
                    value: _autoDeleteDays,
                    onChanged: (int value) => _setAutoDeleteDays(value),
                    items: _autoDeleteOptions.map<DropdownMenuItem<int>>((e) {
                      return DropdownMenuItem<int>(
                        value: e,
                        child: e == -1
                            ? Text(s.daysCount(0))
                            : Text(s.daysCount(e)),
                      );
                    }).toList(),
                  ),
                ),
                ListTile(
                  onTap: () => _setDeleteAfterPlayed(!_deleteAfterPlayed),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: const Text('Delete download after played'),
                  subtitle: const Text('Delete after played'),
                  trailing: Switch(
                    value: _deleteAfterPlayed,
                    onChanged: _setDeleteAfterPlayed,
                  ),
                ),
                ValueListenableBuilder<double>(
                  valueListenable: _cacheValue,
                  builder: (context, rawValue, _) {
                    final value = rawValue.clamp(100.0, 1000.0);
                    final displayMb = value.round();
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 4,
                          ),
                          title: Text(s.settingsAudioCache),
                          subtitle: Text(s.settingsAudioCacheDes),
                          trailing: Text.rich(
                            TextSpan(
                              text: '$displayMb',
                              style: GoogleFonts.teko(
                                textStyle: context.textTheme.titleLarge!
                                    .copyWith(color: context.accentColor),
                              ),
                              children: [
                                TextSpan(
                                  text: ' MB',
                                  style: context.textTheme.titleSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: SliderTheme(
                            data: Theme.of(context).sliderTheme.copyWith(
                              showValueIndicator: ShowValueIndicator.onDrag,
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 7,
                              ),
                            ),
                            child: Slider(
                              label: '$displayMb MB',
                              activeColor: context.accentColor,
                              inactiveColor: context.surfaceContainerHighest,
                              value: value,
                              min: 100,
                              max: 1000,
                              divisions: 9,
                              onChangeStart: (_) {
                                _controller?.stop();
                              },
                              onChanged: (val) {
                                _cacheValue.value = val.clamp(100.0, 1000.0);
                              },
                              onChangeEnd: (val) {
                                final clamped = val.clamp(100.0, 1000.0);
                                cacheStorage.saveInt(
                                  (clamped * 1024 * 1024).round(),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<int> _getCacheMaxValue() async {
    var cache = await cacheStorage.getInt(defaultValue: 200 * 1024 * 1024);
    if (cache == 0) {
      await cacheStorage.saveInt(200 * 1024 * 1024);
      cache = 200 * 1024 * 1024;
    }
    return cache ~/ (1024 * 1024);
  }

  Future<bool> _getAutoDownloadNetwork() =>
      _autoDownloadNetworkStorage.getBool(defaultValue: false);

  Future<int?> _getAutoDeleteDays() async {
    final days = await _autoDeleteStorage.getInt();
    if (days == 0) {
      await _autoDeleteStorage.saveInt(30);
      return 30;
    }
    return days;
  }

  Future<int?> _getDownloadPosition() async {
    final indexFuture = _downloadPositionStorage.getInt();
    final dirsFuture = getExternalStorageDirectories();
    final index = await indexFuture;
    final externalDirs = await dirsFuture;
    if (externalDirs != null) {
      _dirs = [for (final dir in externalDirs) dir.path];
    }
    return index;
  }

  Future<bool> _getDeleteAfterPlayed() =>
      _deleteAfterPlayedStorage.getBool(defaultValue: false);

  Future<void> _setAutoDeleteDays(int days) async {
    await _autoDeleteStorage.saveInt(days);
    if (mounted) {
      setState(() => _autoDeleteDays = days);
    }
  }

  Future<void> _setAutoDownloadNetwork(bool boo) async {
    await _autoDownloadNetworkStorage.saveBool(boo);
    if (mounted) {
      setState(() => _autoDownloadNetwork = boo);
    }
  }

  Future<void> _setDownloadPosition(int? index) async {
    if (index == null) return;
    await _downloadPositionStorage.saveInt(index);
    if (mounted) {
      setState(() => _downloadPosition = index);
    }
  }

  Future<void> _setDeleteAfterPlayed(bool? boo) async {
    if (boo == null) return;
    await _deleteAfterPlayedStorage.saveBool(boo);
    if (mounted) {
      setState(() => _deleteAfterPlayed = boo);
    }
  }
}
