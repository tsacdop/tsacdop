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
  _StorageSettingState createState() => _StorageSettingState();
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

  @override
  void initState() {
    super.initState();
    _loadInitialSettings();
  }

  Future<void> _loadInitialSettings() async {
    final results = await Future.wait<Object?>([
      _getCacheMaxValue(),
      _getAutoDownloadNetwork(),
      _getDownloadPasition(),
      _getAutoDeleteDays(),
      _getDelteAfterPlayed(),
    ]);
    if (!mounted) return;
    final cacheMb = results[0] as int;
    setState(() {
      _autoDownloadNetwork = results[1] as bool;
      _downloadPosition = results[2] as int? ?? 0;
      _autoDeleteDays = results[3] as int? ?? 30;
      _deleteAfterPlayed = results[4] as bool;
    });
    if (cacheMb > 100) {
      _controller = AnimationController(
        vsync: this,
        duration: Duration(milliseconds: cacheMb * 2),
      );
      _animation =
          Tween<double>(begin: 100, end: cacheMb.toDouble()).animate(
            CurvedAnimation(curve: Curves.easeOutQuart, parent: _controller!),
          )..addListener(() {
            _cacheValue.value = _animation.value;
          });
      _controller!.forward();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    _cacheValue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    var settings = Provider.of<SettingState>(context, listen: false);
    final dirs = _dirs;
    final selectedDir = dirs != null &&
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
          backgroundColor: Theme.of(context).primaryColor,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Padding(padding: EdgeInsets.all(10.0)),
                Container(
                  height: 30.0,
                  padding: EdgeInsets.symmetric(horizontal: 70),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    s.network,
                    style: context.textTheme.bodyLarge!.copyWith(
                      color: context.accentColor,
                    ),
                  ),
                ),
                Selector<SettingState, bool?>(
                  selector: (_, settings) => settings.downloadUsingData,
                  builder: (_, data, _) {
                    return ListTile(
                      onTap: () => settings.downloadUsingData = !data,
                      contentPadding: EdgeInsets.only(
                        left: 70.0,
                        right: 25,
                        bottom: 10,
                        top: 10,
                      ),
                      title: Text(s.settingsNetworkCellular),
                      subtitle: Text(s.settingsNetworkCellularDes),
                      trailing: Transform.scale(
                        scale: 0.9,
                        child: Switch(
                          value: data!,
                          onChanged: (value) =>
                              settings.downloadUsingData = value,
                        ),
                      ),
                    );
                  },
                ),
                ListTile(
                  onTap: () async {
                    final next = !_autoDownloadNetwork;
                    await _setAudtDownloadNetwork(next);
                  },
                  contentPadding: EdgeInsets.only(
                    left: 70.0,
                    right: 25,
                    bottom: 10,
                    top: 10,
                  ),
                  title: Text(s.settingsNetworkCellularAuto),
                  subtitle: Text(s.settingsNetworkCellularAutoDes),
                  trailing: Transform.scale(
                    scale: 0.9,
                    child: Switch(
                      value: _autoDownloadNetwork,
                      onChanged: (value) async {
                        await _setAudtDownloadNetwork(value);
                      },
                    ),
                  ),
                ),
                Divider(height: 1),
                Padding(padding: EdgeInsets.all(10.0)),
                Container(
                  height: 30.0,
                  padding: EdgeInsets.symmetric(horizontal: 70),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    s.settingStorage,
                    style: context.textTheme.bodyLarge!.copyWith(
                      color: context.accentColor,
                    ),
                  ),
                ),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => DownloadsManage()),
                  ),
                  contentPadding: EdgeInsets.symmetric(horizontal: 70.0),
                  title: Text(s.download),
                  subtitle: Text(s.settingsManageDownloadDes),
                ),
                ListTile(
                  contentPadding: EdgeInsets.fromLTRB(70, 10, 20, 10),
                  title: Text(s.settingsDownloadPosition),
                  subtitle: Text(
                    selectedDir,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: dirs == null
                      ? null
                      : () => generalSheet(
                          context,
                          title: s.settingsDownloadPosition,
                          child: RadioGroup<int>(
                            groupValue: _downloadPosition,
                            onChanged: _setDownloadPosition,
                            child: Column(
                              children: [
                                SizedBox(height: 10),
                                for (var i = 0; i < dirs.length; i++)
                                  ListTile(
                                    title: Text(dirs[i]),
                                    onTap: () => _setDownloadPosition(i),
                                    trailing: Radio<int>(value: i),
                                  ),
                                SizedBox(height: 30),
                              ],
                            ),
                          ),
                        ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.only(left: 70.0, right: 20),
                  title: Text(s.settingsAutoDelete),
                  subtitle: Text(s.settingsAutoDeleteDes),
                  trailing: MyDropdownButton(
                    hint: _autoDeleteDays == -1
                        ? Text(s.daysCount(0))
                        : Text(s.daysCount(_autoDeleteDays)),
                    underline: Center(),
                    elevation: 1,
                    value: _autoDeleteDays,
                    onChanged: (dynamic value) async {
                      await _setAutoDeleteDays(value);
                    },
                    items: <int>[-1, 5, 10, 15, 30]
                        .map<DropdownMenuItem<int>>((e) {
                          return DropdownMenuItem<int>(
                            value: e,
                            child: e == -1
                                ? Text(s.daysCount(0))
                                : Text(s.daysCount(e)),
                          );
                        })
                        .toList(),
                  ),
                ),
                ListTile(
                  onTap: () async {
                    await _setDeleteAfterPlayed(!_deleteAfterPlayed);
                  },
                  contentPadding: EdgeInsets.only(left: 70.0, right: 25),
                  title: Text('Delete download after played'),
                  subtitle: Text('Delete after played'),
                  trailing: Transform.scale(
                    scale: 0.9,
                    child: Switch(
                      value: _deleteAfterPlayed,
                      onChanged: (value) async {
                        await _setDeleteAfterPlayed(value);
                      },
                    ),
                  ),
                ),
                ValueListenableBuilder<double>(
                  valueListenable: _cacheValue,
                  builder: (context, value, _) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          contentPadding: EdgeInsets.only(
                            left: 70.0,
                            right: 25,
                          ),
                          title: Text(s.settingsAudioCache),
                          subtitle: Text(s.settingsAudioCacheDes),
                          trailing: Text.rich(
                            TextSpan(
                              text: '${(value ~/ 100) * 100}',
                              style: GoogleFonts.teko(
                                textStyle: context.textTheme.titleLarge!
                                    .copyWith(color: context.accentColor),
                              ),
                              children: [
                                TextSpan(
                                  text: ' Mb',
                                  style: context.textTheme.titleSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.only(
                            left: 50.0,
                            right: 20.0,
                            bottom: 10.0,
                          ),
                          child: SliderTheme(
                            data: Theme.of(context).sliderTheme.copyWith(
                              showValueIndicator: ShowValueIndicator.onDrag,
                              trackHeight: 2,
                              thumbShape: RoundSliderThumbShape(
                                enabledThumbRadius: 6,
                              ),
                            ),
                            child: Slider(
                              label: '${value ~/ 100 * 100} Mb',
                              activeColor: context.accentColor,
                              inactiveColor: context.primaryColorDark,
                              value: value,
                              min: 100,
                              max: 1000,
                              divisions: 9,
                              onChanged: (val) {
                                _cacheValue.value = val;
                              },
                              onChangeEnd: (val) {
                                cacheStorage.saveInt(
                                  (val * 1024 * 1024).toInt(),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                Divider(height: 1),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<int> _getCacheMaxValue() async {
    var cache = await cacheStorage.getInt(
      defaultValue: (200 * 1024 * 1024).toInt(),
    );
    if (cache == 0) {
      await cacheStorage.saveInt((200 * 1024 * 1024).toInt());
      cache = 200 * 1024 * 1024;
    }
    return cache ~/ (1024 * 1024);
  }

  Future<bool> _getAutoDownloadNetwork() async {
    return _autoDownloadNetworkStorage.getBool(defaultValue: false);
  }

  Future<int?> _getAutoDeleteDays() async {
    var days = await _autoDeleteStorage.getInt();
    if (days == 0) {
      await _autoDeleteStorage.saveInt(30);
      return 30;
    }
    return days;
  }

  Future<int?> _getDownloadPasition() async {
    final indexFuture = _downloadPositionStorage.getInt();
    final dirsFuture = getExternalStorageDirectories();
    final index = await indexFuture;
    final externalDirs = await dirsFuture;
    if (externalDirs != null) {
      _dirs = [for (final dir in externalDirs) dir.path];
    }
    return index;
  }

  Future<bool> _getDelteAfterPlayed() async {
    return _deleteAfterPlayedStorage.getBool(defaultValue: false);
  }

  Future<void> _setAutoDeleteDays(int days) async {
    await _autoDeleteStorage.saveInt(days);
    if (mounted) {
      setState(() => _autoDeleteDays = days);
    }
  }

  Future<void> _setAudtDownloadNetwork(bool boo) async {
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
