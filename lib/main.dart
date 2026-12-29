import 'package:dynamic_color/dynamic_color.dart';
import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:material_ui/material_ui.dart' as material_ui;
import 'package:provider/provider.dart';
import 'package:tuple/tuple.dart';

import 'generated/l10n.dart';
import 'home/home.dart';
import 'intro_slider/app_intro.dart';
import 'playlists/playlist_home.dart';
import 'state/audio_state.dart';
import 'state/download_state.dart';
import 'state/podcast_group.dart';
import 'state/refresh_podcast.dart';
import 'state/search_state.dart';
import 'state/setting_state.dart';

///Initial theme settings
final SettingState themeSetting = SettingState();

ColorScheme _toFlutterColorScheme(material_ui.ColorScheme scheme) {
  return ColorScheme.fromSeed(
    seedColor: scheme.primary,
    brightness: scheme.brightness,
  ).copyWith(
    primary: scheme.primary,
    onPrimary: scheme.onPrimary,
    primaryContainer: scheme.primaryContainer,
    onPrimaryContainer: scheme.onPrimaryContainer,
    primaryFixed: scheme.primaryFixed,
    primaryFixedDim: scheme.primaryFixedDim,
    onPrimaryFixed: scheme.onPrimaryFixed,
    onPrimaryFixedVariant: scheme.onPrimaryFixedVariant,
    secondary: scheme.secondary,
    onSecondary: scheme.onSecondary,
    secondaryContainer: scheme.secondaryContainer,
    onSecondaryContainer: scheme.onSecondaryContainer,
    secondaryFixed: scheme.secondaryFixed,
    secondaryFixedDim: scheme.secondaryFixedDim,
    onSecondaryFixed: scheme.onSecondaryFixed,
    onSecondaryFixedVariant: scheme.onSecondaryFixedVariant,
    tertiary: scheme.tertiary,
    onTertiary: scheme.onTertiary,
    tertiaryContainer: scheme.tertiaryContainer,
    onTertiaryContainer: scheme.onTertiaryContainer,
    tertiaryFixed: scheme.tertiaryFixed,
    tertiaryFixedDim: scheme.tertiaryFixedDim,
    onTertiaryFixed: scheme.onTertiaryFixed,
    onTertiaryFixedVariant: scheme.onTertiaryFixedVariant,
    error: scheme.error,
    onError: scheme.onError,
    errorContainer: scheme.errorContainer,
    onErrorContainer: scheme.onErrorContainer,
    surface: scheme.surface,
    onSurface: scheme.onSurface,
    surfaceDim: scheme.surfaceDim,
    surfaceBright: scheme.surfaceBright,
    surfaceContainerLowest: scheme.surfaceContainerLowest,
    surfaceContainerLow: scheme.surfaceContainerLow,
    surfaceContainer: scheme.surfaceContainer,
    surfaceContainerHigh: scheme.surfaceContainerHigh,
    surfaceContainerHighest: scheme.surfaceContainerHighest,
    onSurfaceVariant: scheme.onSurfaceVariant,
    outline: scheme.outline,
    outlineVariant: scheme.outlineVariant,
    shadow: scheme.shadow,
    scrim: scheme.scrim,
    inverseSurface: scheme.inverseSurface,
    onInverseSurface: scheme.onInverseSurface,
    inversePrimary: scheme.inversePrimary,
    surfaceTint: scheme.surfaceTint,
  );
}

material_ui.ColorScheme? _cachedLightDynamicSource;
ThemeData? _cachedLightBaseTheme;
ThemeData? _cachedLightResolvedTheme;
material_ui.ColorScheme? _cachedDarkDynamicSource;
ThemeData? _cachedDarkBaseTheme;
ThemeData? _cachedDarkResolvedTheme;

ThemeData _resolveDynamicTheme(
  ThemeData baseTheme,
  material_ui.ColorScheme? dynamicScheme, {
  required bool useWallpaperTheme,
  required bool isDark,
}) {
  if (!useWallpaperTheme || dynamicScheme == null) return baseTheme;
  if (isDark) {
    if (_cachedDarkResolvedTheme != null &&
        identical(_cachedDarkBaseTheme, baseTheme) &&
        _cachedDarkDynamicSource == dynamicScheme) {
      return _cachedDarkResolvedTheme!;
    }
    final resolved = baseTheme.copyWith(
      colorScheme: _toFlutterColorScheme(dynamicScheme),
    );
    _cachedDarkBaseTheme = baseTheme;
    _cachedDarkDynamicSource = dynamicScheme;
    _cachedDarkResolvedTheme = resolved;
    return resolved;
  } else {
    if (_cachedLightResolvedTheme != null &&
        identical(_cachedLightBaseTheme, baseTheme) &&
        _cachedLightDynamicSource == dynamicScheme) {
      return _cachedLightResolvedTheme!;
    }
    final resolved = baseTheme.copyWith(
      colorScheme: _toFlutterColorScheme(dynamicScheme),
    );
    _cachedLightBaseTheme = baseTheme;
    _cachedLightDynamicSource = dynamicScheme;
    _cachedLightResolvedTheme = resolved;
    return resolved;
  }
}

Future main() async {
  timeDilation = 1.0;
  WidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    themeSetting.initData(),
    FlutterDownloader.initialize(),
  ]);
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => themeSetting),
        ChangeNotifierProvider(create: (_) => AudioPlayerNotifier()),
        ChangeNotifierProvider(create: (_) => GroupList()),
        ChangeNotifierProvider(create: (_) => RefreshWorker()),
        ChangeNotifierProvider(create: (_) => SearchState()),
        ChangeNotifierProvider(lazy: false, create: (_) => DownloadState()),
      ],
      child: const MyApp(),
    ),
  );
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      systemNavigationBarColor: Colors.transparent,
      statusBarColor: Colors.transparent,
    ),
  );
  await Future.wait([
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]),
  ]);
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<
      SettingState,
      Tuple4<ThemeMode?, ThemeData, ThemeData, bool?>
    >(
      selector: (_, setting) => Tuple4(
        setting.theme,
        setting.lightTheme,
        setting.darkTheme,
        setting.useWallpaperTheme,
      ),
      builder: (_, data, child) {
        final useWallpaperTheme = data.item4!;
        return FeatureDiscovery(
          child: DynamicColorBuilder(
            builder: (lightDynamic, darkDynamic) {
              final lightTheme = _resolveDynamicTheme(
                data.item2,
                lightDynamic,
                useWallpaperTheme: useWallpaperTheme,
                isDark: false,
              );
              final darkTheme = _resolveDynamicTheme(
                data.item3,
                darkDynamic,
                useWallpaperTheme: useWallpaperTheme,
                isDark: true,
              );
              final setting = context.read<SettingState>();
              return MaterialApp(
                themeMode: data.item1,
                debugShowCheckedModeBanner: false,
                title: 'Tsacdop',
                theme: lightTheme,
                darkTheme: darkTheme,
                localizationsDelegates: const [
                  S.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: S.delegate.supportedLocales,
                home: setting.showIntro!
                    ? SlideIntro(goto: Goto.home)
                    : setting.openPlaylistDefault!
                    ? PlaylistHome()
                    : Home(),
              );
            },
          ),
        );
      },
    );
  }
}
