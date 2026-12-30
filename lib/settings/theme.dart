import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../state/setting_state.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';
import '../widgets/general_dialog.dart';

class ThemeSetting extends StatelessWidget {
  const ThemeSetting({super.key});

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
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(s.settingsAppearance),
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
                _sectionHeader(context, s.settingsInterface),
                ListTile(
                  onTap: () => generalDialog(
                    context,
                    title: Text(s.settingsTheme),
                    content: SingleChildScrollView(
                      child: RadioGroup<ThemeMode>(
                        groupValue: settings.theme ?? ThemeMode.system,
                        onChanged: (value) {
                          if (value != null) {
                            settings.setTheme = value;
                            Navigator.of(context).pop();
                          }
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            RadioListTile<ThemeMode>(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              title: Text(s.systemDefault),
                              value: ThemeMode.system,
                            ),
                            RadioListTile<ThemeMode>(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              title: Text(s.darkMode),
                              value: ThemeMode.dark,
                            ),
                            RadioListTile<ThemeMode>(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              title: Text(s.lightMode),
                              value: ThemeMode.light,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  title: Text(s.settingsTheme),
                  subtitle: Selector<SettingState, ThemeMode?>(
                    selector: (_, setting) => setting.theme,
                    builder: (_, theme, _) => Text(switch (theme) {
                      ThemeMode.dark => s.darkMode,
                      ThemeMode.light => s.lightMode,
                      _ => s.systemDefault,
                    }),
                  ),
                ),
                Selector<SettingState, bool>(
                  selector: (_, setting) => setting.realDark ?? false,
                  builder: (_, data, _) => ListTile(
                    onTap: () => settings.setRealDark = !data,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    title: Text(s.settingsRealDark),
                    subtitle: Text(s.settingsRealDarkDes),
                    trailing: Switch(
                      value: data,
                      onChanged: (boo) => settings.setRealDark = boo,
                    ),
                  ),
                ),
                Selector<SettingState, bool>(
                  selector: (_, setting) => setting.useWallpaperTheme ?? false,
                  builder: (_, data, _) => ListTile(
                    onTap: () => settings.setWallpaperTheme = !data,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    title: Text(s.useWallpaperTheme),
                    subtitle: Text(s.useWallpaperThemeDes),
                    trailing: Switch(
                      value: data,
                      onChanged: (boo) => settings.setWallpaperTheme = boo,
                    ),
                  ),
                ),
                Selector<SettingState, ({bool wallpaper, Color accent})>(
                  selector: (_, setting) => (
                    wallpaper: setting.useWallpaperTheme ?? false,
                    accent: setting.accentSetColor ?? Colors.teal[500]!,
                  ),
                  builder: (_, data, _) => ListTile(
                    enabled: !data.wallpaper,
                    onTap: data.wallpaper
                        ? null
                        : () => generalDialog(
                            context,
                            title: Text.rich(
                              TextSpan(
                                text: s.chooseA,
                                children: [
                                  TextSpan(
                                    text: ' ${s.color}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: context.accentColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            content: _ColorPicker(
                              initialColor: data.accent,
                              onColorChanged: (value) =>
                                  settings.setAccentColor = value,
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: Text(s.done),
                              ),
                            ],
                          ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 4,
                    ),
                    title: Text(s.settingsAccentColor),
                    subtitle: Text(
                      data.wallpaper
                          ? '${s.useWallpaperTheme} (${s.settingsAccentColorDes})'
                          : s.settingsAccentColorDes,
                    ),
                    trailing: Opacity(
                      opacity: data.wallpaper ? 0.38 : 1.0,
                      child: Container(
                        height: 28,
                        width: 28,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: data.accent,
                          border: Border.all(
                            color: context.outlineVariant,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Divider(height: 1),
                ),
                _sectionHeader(context, s.fontStyle),
                Selector<SettingState, int>(
                  selector: (_, setting) => setting.showNotesFontIndex,
                  builder: (_, data, _) => Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.showNotesFonts,
                          style: context.textTheme.bodyLarge,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            for (
                              var index = 0;
                              index < showNotesFontStyles.length;
                              index++
                            ) ...[
                              if (index > 0) const SizedBox(width: 10),
                              Expanded(
                                child: Material(
                                  color: data == index
                                      ? context.accentColor.withValues(
                                          alpha: 0.14,
                                        )
                                      : context.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(12),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () =>
                                        settings.setShowNoteFontStyle = index,
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      height: 64,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: data == index
                                              ? context.accentColor
                                              : context.outlineVariant,
                                          width: data == index ? 1.5 : 1,
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        'Show notes',
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: showNotesFontStyles[index]
                                            .copyWith(
                                              height: 1.25,
                                              color: data == index
                                                  ? context.accentColor
                                                  : context.onSurface,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                Selector<SettingState, double>(
                  selector: (_, setting) => setting.fontScale,
                  builder: (_, fontScale, _) {
                    final percent = (fontScale * 100).round();
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 4,
                          ),
                          title: Text(s.fontSize),
                          subtitle: Text(s.fontSizeDes),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if ((fontScale - 1.0).abs() >= 0.01)
                                TextButton(
                                  onPressed: () => settings.setFontScale = 1.0,
                                  child: Text(s.reset),
                                ),
                              Text(
                                '$percent%',
                                style: context.textTheme.titleSmall?.copyWith(
                                  color: context.accentColor,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                          child: Slider(
                            value: fontScale.clamp(
                              SettingState.minFontScale,
                              SettingState.maxFontScale,
                            ),
                            min: SettingState.minFontScale,
                            max: SettingState.maxFontScale,
                            divisions: 11,
                            label: '$percent%',
                            activeColor: context.accentColor,
                            inactiveColor: context.surfaceContainerHighest,
                            onChanged: (val) => settings.setFontScale = val,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                Selector<SettingState, double>(
                  selector: (_, setting) => setting.iconScale,
                  builder: (_, iconScale, _) {
                    final percent = (iconScale * 100).round();
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 4,
                          ),
                          title: Text(s.iconSize),
                          subtitle: Text(s.iconSizeDes),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if ((iconScale - 1.0).abs() >= 0.01)
                                TextButton(
                                  onPressed: () => settings.setIconScale = 1.0,
                                  child: Text(s.reset),
                                ),
                              Text(
                                '$percent%',
                                style: context.textTheme.titleSmall?.copyWith(
                                  color: context.accentColor,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: Slider(
                            value: iconScale.clamp(
                              SettingState.minIconScale,
                              SettingState.maxIconScale,
                            ),
                            min: SettingState.minIconScale,
                            max: SettingState.maxIconScale,
                            divisions: 10,
                            label: '$percent%',
                            activeColor: context.accentColor,
                            inactiveColor: context.surfaceContainerHighest,
                            onChanged: (val) => settings.setIconScale = val,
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
}

class _ColorPicker extends StatefulWidget {
  final Color initialColor;
  final ValueChanged<Color>? onColorChanged;

  const _ColorPicker({required this.initialColor, this.onColorChanged});

  @override
  __ColorPickerState createState() => __ColorPickerState();
}

class __ColorPickerState extends State<_ColorPicker>
    with SingleTickerProviderStateMixin {
  late final TabController _controller;
  late int _index;

  static List<Color> _swatchesFor(MaterialColor color) {
    final accent = _accentFor(color);
    return <Color>[
      color.shade100,
      color.shade200,
      color.shade300,
      color.shade400,
      color.shade500,
      color.shade600,
      color.shade700,
      color.shade800,
      color.shade900,
      if (accent != null) ...[
        accent.shade100,
        accent.shade200,
        accent.shade400,
        accent.shade700,
      ],
    ];
  }

  static MaterialAccentColor? _accentFor(MaterialColor color) {
    if (color == Colors.red) return Colors.redAccent;
    if (color == Colors.pink) return Colors.pinkAccent;
    if (color == Colors.deepOrange) return Colors.deepOrangeAccent;
    if (color == Colors.orange) return Colors.orangeAccent;
    if (color == Colors.amber) return Colors.amberAccent;
    if (color == Colors.yellow) return Colors.yellowAccent;
    if (color == Colors.lime) return Colors.limeAccent;
    if (color == Colors.lightGreen) return Colors.lightGreenAccent;
    if (color == Colors.green) return Colors.greenAccent;
    if (color == Colors.teal) return Colors.tealAccent;
    if (color == Colors.cyan) return Colors.cyanAccent;
    if (color == Colors.lightBlue) return Colors.lightBlueAccent;
    if (color == Colors.blue) return Colors.blueAccent;
    if (color == Colors.indigo) return Colors.indigoAccent;
    if (color == Colors.purple) return Colors.purpleAccent;
    if (color == Colors.deepPurple) return Colors.deepPurpleAccent;
    return null;
  }

  int _findFamilyIndex(Color target) {
    final targetArgb = target.toARGB32();
    for (var i = 0; i < Colors.primaries.length; i++) {
      for (final swatch in _swatchesFor(Colors.primaries[i])) {
        if (swatch.toARGB32() == targetArgb) {
          return i;
        }
      }
    }
    return 0;
  }

  @override
  void initState() {
    super.initState();
    _index = _findFamilyIndex(widget.initialColor);
    _controller = TabController(
      length: Colors.primaries.length,
      initialIndex: _index,
      vsync: this,
    )..addListener(() {
        if (_controller.index != _index) {
          setState(() => _index = _controller.index);
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = math.min(context.height * 0.55, 360.0);
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 360, maxHeight: maxHeight),
      child: SizedBox(
        width: double.maxFinite,
        height: maxHeight,
        child: Selector<SettingState, Color>(
          selector: (_, settings) =>
              settings.accentSetColor ?? widget.initialColor,
          builder: (context, currentAccent, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                height: 44,
                child: TabBar(
                  tabAlignment: TabAlignment.start,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                  controller: _controller,
                  indicatorColor: Colors.transparent,
                  dividerHeight: 0,
                  isScrollable: true,
                  tabs: [
                    for (var i = 0; i < Colors.primaries.length; i++)
                      Tab(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 24,
                          width: 40,
                          decoration: BoxDecoration(
                            border: i == _index
                                ? Border.all(
                                    color: context.onSurface,
                                    width: 2.5,
                                  )
                                : null,
                            borderRadius: BorderRadius.circular(10),
                            color: Colors.primaries[i],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: TabBarView(
                  physics: const ClampingScrollPhysics(),
                  controller: _controller,
                  children: [
                    for (final family in Colors.primaries)
                      ScrollConfiguration(
                        behavior: NoGrowBehavior(),
                        child: GridView.count(
                          primary: false,
                          padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
                          crossAxisSpacing: 8,
                          mainAxisSpacing: 8,
                          crossAxisCount: 3,
                          children: [
                            for (final swatch in _swatchesFor(family))
                              _colorCircle(swatch, currentAccent),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _colorCircle(Color color, Color currentAccent) {
    final isSelected = color.toARGB32() == currentAccent.toARGB32();
    final checkColor =
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black;
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => widget.onColorChanged?.call(color),
        child: isSelected
            ? Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: checkColor.withValues(alpha: 0.75),
                    width: 2.5,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(Icons.check_rounded, color: checkColor, size: 24),
              )
            : const SizedBox.expand(),
      ),
    );
  }
}
