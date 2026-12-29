import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../environment.dart';
import '../local_storage/key_value_storage.dart';
import '../service/search_api.dart';
import '../state/audio_state.dart';
import '../state/setting_state.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_dropdown.dart';
import '../widgets/custom_widget.dart';
import '../widgets/episodegrid.dart';
import 'popup_menu.dart';

class LayoutSetting extends StatefulWidget {
  const LayoutSetting({super.key});

  @override
  State<LayoutSetting> createState() => _LayoutSettingState();
}

class _LayoutSettingState extends State<LayoutSetting> {
  final _hideDiscoveryStorage = KeyValueStorage(hidePodcastDiscoveryKey);
  final _hideListenedStorage = KeyValueStorage(hideListenedKey);
  final _searchEngineStorage = KeyValueStorage(searchEngineKey);

  late Future<bool> _hideDiscoveryFuture;
  late Future<SearchEngine> _searchEngineFuture;
  late Future<bool> _hideListenedFuture;
  late final Map<String, Future<Layout>> _layoutFutures;

  @override
  void initState() {
    super.initState();
    _hideDiscoveryFuture = _getHideDiscovery();
    _searchEngineFuture = _getSearchEngine();
    _hideListenedFuture = _getHideListened();
    _layoutFutures = {
      podcastLayoutKey: _getLayout(podcastLayoutKey),
      recentLayoutKey: _getLayout(recentLayoutKey),
      favLayoutKey: _getLayout(favLayoutKey),
      downloadLayoutKey: _getLayout(downloadLayoutKey),
    };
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
    final audio = Provider.of<AudioPlayerNotifier>(context, listen: false);
    final hasSearchApi = environment['apiKey'] != '';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(s.settingsLayout),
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
              children: [
                _sectionHeader(context, s.settingsPopupMenu),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => PopupMenuSetting()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsPopupMenu),
                  subtitle: Text(s.settingsPopupMenuDes),
                ),
                const Divider(height: 1),
                _sectionHeader(context, s.player),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsPlayerHeight),
                  subtitle: Text(s.settingsPlayerHeightDes),
                  trailing: Selector<AudioPlayerNotifier, PlayerHeight>(
                    selector: (_, audio) =>
                        audio.playerHeight ?? PlayerHeight.short,
                    builder: (_, data, _) => MyDropdownButton<int>(
                      hint: Text(_getHeightString(data)),
                      underline: const SizedBox.shrink(),
                      elevation: 1,
                      value: data.index,
                      items: const <int>[0, 1, 2].map<DropdownMenuItem<int>>((
                        e,
                      ) {
                        return DropdownMenuItem<int>(
                          value: e,
                          child: Text(_getHeightString(PlayerHeight.values[e])),
                        );
                      }).toList(),
                      onChanged: (int index) =>
                          audio.setPlayerHeight = PlayerHeight.values[index],
                    ),
                  ),
                ),
                if (hasSearchApi) ...[
                  const Divider(height: 1),
                  _sectionHeader(context, s.search),
                  FutureBuilder<bool>(
                    future: _hideDiscoveryFuture,
                    initialData: false,
                    builder: (context, snapshot) {
                      final value = snapshot.data ?? false;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 4,
                        ),
                        onTap: () => _saveHideDiscovery(!value),
                        title: Text(s.hidePodcastDiscovery),
                        subtitle: Text(s.hidePodcastDiscoveryDes),
                        trailing: Switch(
                          value: value,
                          onChanged: _saveHideDiscovery,
                        ),
                      );
                    },
                  ),
                  FutureBuilder<SearchEngine>(
                    future: _searchEngineFuture,
                    initialData: SearchEngine.listenNotes,
                    builder: (context, snapshot) {
                      final value = snapshot.data ?? SearchEngine.listenNotes;
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 4,
                        ),
                        title: Text(s.defaultSearchEngine),
                        subtitle: Text(s.defaultSearchEngineDes),
                        trailing: MyDropdownButton<SearchEngine>(
                          hint: const SizedBox.shrink(),
                          underline: const SizedBox.shrink(),
                          elevation: 1,
                          value: value,
                          items: const [
                            DropdownMenuItem<SearchEngine>(
                              value: SearchEngine.podcastIndex,
                              child: Text('Podcastindex'),
                            ),
                            DropdownMenuItem<SearchEngine>(
                              value: SearchEngine.listenNotes,
                              child: Text('ListenNotes'),
                            ),
                          ],
                          onChanged: (SearchEngine value) =>
                              _saveSearchEngine(value),
                        ),
                      );
                    },
                  ),
                ],
                const Divider(height: 1),
                _sectionHeader(context, 'Default page'),
                Selector<SettingState, bool>(
                  selector: (_, setting) =>
                      setting.openPlaylistDefault ?? false,
                  builder: (_, data, _) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    onTap: () =>
                        context.read<SettingState>().openPlaylistDefault =
                            !data,
                    title: const Text('Open playlist page by default'),
                    subtitle: const Text(
                      'Open playlist page instead of homepage by default',
                    ),
                    trailing: Switch(
                      value: data,
                      onChanged: (boo) =>
                          context.read<SettingState>().openPlaylistDefault =
                              boo,
                    ),
                  ),
                ),
                Selector<SettingState, bool>(
                  selector: (_, setting) =>
                      setting.openAllPodcastDefalt ?? false,
                  builder: (_, data, _) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    onTap: () =>
                        context.read<SettingState>().openAllPodcastDefault =
                            !data,
                    title: const Text('Open all podcasts page by default'),
                    subtitle: const Text(
                      'Open all podcasts page instead of group page by default',
                    ),
                    trailing: Switch(
                      value: data,
                      onChanged: (boo) =>
                          context.read<SettingState>().openAllPodcastDefault =
                              boo,
                    ),
                  ),
                ),
                const Divider(height: 1),
                _sectionHeader(context, s.settingsDefaultGrid),
                FutureBuilder<bool>(
                  future: _hideListenedFuture,
                  initialData: false,
                  builder: (context, snapshot) {
                    final value = snapshot.data ?? false;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      onTap: () => _saveHideListened(!value),
                      title: Text(s.hideListenedSetting),
                      subtitle: const Text(
                        'Hide listened episodes by default',
                      ),
                      trailing: Switch(
                        value: value,
                        onChanged: _saveHideListened,
                      ),
                    );
                  },
                ),
                _setDefaultGridView(
                  context,
                  text: s.settingsDefaultGridPodcast,
                  storageKey: podcastLayoutKey,
                ),
                _setDefaultGridView(
                  context,
                  text: s.settingsDefaultGridRecent,
                  storageKey: recentLayoutKey,
                ),
                _setDefaultGridView(
                  context,
                  text: s.settingsDefaultGridFavorite,
                  storageKey: favLayoutKey,
                ),
                _setDefaultGridView(
                  context,
                  text: s.settingsDefaultGridDownload,
                  storageKey: downloadLayoutKey,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<Layout> _getLayout(String key) async {
    final keyValueStorage = KeyValueStorage(key);
    final layout = await keyValueStorage.getInt();
    final safeIndex = layout.clamp(0, Layout.values.length - 1);
    return Layout.values[safeIndex];
  }

  Future<void> _saveLayout(String key, Layout option) async {
    final storage = KeyValueStorage(key);
    await storage.saveInt(option.index);
    if (mounted) {
      setState(() {
        _layoutFutures[key] = Future.value(option);
      });
    }
  }

  Future<bool> _getHideDiscovery() =>
      _hideDiscoveryStorage.getBool(defaultValue: false);

  Future<void> _saveHideDiscovery(bool boo) async {
    await _hideDiscoveryStorage.saveBool(boo);
    if (mounted) {
      setState(() {
        _hideDiscoveryFuture = Future.value(boo);
      });
    }
  }

  Future<bool> _getHideListened() =>
      _hideListenedStorage.getBool(defaultValue: false);

  Future<void> _saveHideListened(bool boo) async {
    await _hideListenedStorage.saveBool(boo);
    if (mounted) {
      setState(() {
        _hideListenedFuture = Future.value(boo);
      });
    }
  }

  Future<SearchEngine> _getSearchEngine() async {
    final index = await _searchEngineStorage.getInt();
    final safeIndex = index.clamp(0, SearchEngine.values.length - 1);
    return SearchEngine.values[safeIndex];
  }

  Future<void> _saveSearchEngine(SearchEngine engine) async {
    await _searchEngineStorage.saveInt(engine.index);
    if (mounted) {
      setState(() {
        _searchEngineFuture = Future.value(engine);
      });
    }
  }

  String _getHeightString(PlayerHeight mode) {
    final s = context.s;
    switch (mode) {
      case PlayerHeight.short:
        return s.playerHeightShort;
      case PlayerHeight.mid:
        return s.playerHeightMed;
      case PlayerHeight.tall:
        return s.playerHeightTall;
    }
  }

  Widget _gridOptions(
    BuildContext context, {
    required String storageKey,
    required Layout layout,
    required Layout option,
    required double scale,
  }) {
    final selected = layout == option;
    return Material(
      color: selected ? context.accentColor : context.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _saveLayout(storageKey, option),
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 34,
          width: 48,
          child: Center(
            child: SizedBox(
              height: 10,
              width: 28,
              child: CustomPaint(
                painter: LayoutPainter(
                  scale,
                  selected ? context.onPrimary : context.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _setDefaultGrid(BuildContext context, {required String storageKey}) {
    return FutureBuilder<Layout>(
      future: _layoutFutures[storageKey],
      builder: (context, snapshot) {
        final layout = snapshot.data;
        if (layout == null) {
          return const SizedBox(height: 34, width: 156);
        }
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _gridOptions(
              context,
              storageKey: storageKey,
              layout: layout,
              option: Layout.one,
              scale: 4,
            ),
            const SizedBox(width: 6),
            _gridOptions(
              context,
              storageKey: storageKey,
              layout: layout,
              option: Layout.two,
              scale: 1,
            ),
            const SizedBox(width: 6),
            _gridOptions(
              context,
              storageKey: storageKey,
              layout: layout,
              option: Layout.three,
              scale: 0,
            ),
          ],
        );
      },
    );
  }

  Widget _setDefaultGridView(
    BuildContext context, {
    required String text,
    required String storageKey,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: context.width > 360
          ? Row(
              children: [
                Expanded(
                  child: Text(
                    text,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodyLarge,
                  ),
                ),
                const SizedBox(width: 12),
                _setDefaultGrid(context, storageKey: storageKey),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                _setDefaultGrid(context, storageKey: storageKey),
              ],
            ),
    );
  }
}
