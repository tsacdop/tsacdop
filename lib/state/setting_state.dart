import 'dart:developer' as developer;
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_downloader/flutter_downloader.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:intl/intl_standalone.dart';
import 'package:workmanager/workmanager.dart';

import '../generated/l10n.dart';
import '../local_storage/key_value_storage.dart';
import '../local_storage/retired_gpodder.dart';
import '../local_storage/sqflite_localpodcast.dart';
import '../type/settings_backup.dart';
import 'download_state.dart';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == 'gpodder_sync') return true;
    final dbHelper = DBHelper();
    //lastWork is a indicator for if the app was opened since last backgroundwork
    //if the app wes opend,then the old marked new episode would be marked not new.
    final lastWorkStorage = KeyValueStorage(lastWorkKey);
    final initialResults = await Future.wait<dynamic>([
      dbHelper.getPodcastLocalAll(updateOnly: true),
      lastWorkStorage.getInt(),
    ]);
    final podcastList = initialResults[0] as List;
    final lastWork = initialResults[1] as int;
    for (var podcastLocal in podcastList) {
      await dbHelper.updatePodcastRss(podcastLocal, removeMark: lastWork);
      developer.log('Refresh ${podcastLocal.title}');
    }
    final autoDownloadStorage = KeyValueStorage(autoDownloadNetworkKey);
    final downloadChecks = await Future.wait<dynamic>([
      FlutterDownloader.initialize(),
      autoDownloadStorage.getInt(),
      Connectivity().checkConnectivity(),
    ]);
    final downloader = AutoDownloader();
    final autoDownloadNetwork = downloadChecks[1] as int;
    final result = downloadChecks[2] as List<ConnectivityResult>;
    if (autoDownloadNetwork == 1 || result.contains(ConnectivityResult.wifi)) {
      var episodes = await dbHelper.getNewEpisodes('all');
      // For safety
      if (episodes.length < 100 && episodes.isNotEmpty) {
        downloader.bindBackgroundIsolate();
        await downloader.startTask(episodes);
      }
    }
    final refreshstorage = KeyValueStorage(refreshdateKey);
    await Future.wait([
      lastWorkStorage.saveInt(1),
      refreshstorage.saveInt(DateTime.now().millisecondsSinceEpoch),
    ]);
    return Future.value(true);
  });
}

final showNotesFontStyles = <TextStyle>[
  TextStyle(height: 1.8),
  GoogleFonts.martel(textStyle: TextStyle(height: 1.8)),
  GoogleFonts.bitter(textStyle: TextStyle(height: 1.8)),
];

class SettingState extends ChangeNotifier {
  final _themeStorage = KeyValueStorage(themesKey);
  final _accentStorage = KeyValueStorage(accentsKey);
  final _autoupdateStorage = KeyValueStorage(autoUpdateKey);
  final _intervalStorage = KeyValueStorage(updateIntervalKey);
  final _downloadUsingDataStorage = KeyValueStorage(downloadUsingDataKey);
  final _introStorage = KeyValueStorage(introKey);
  final _realDarkStorage = KeyValueStorage(realDarkKey);
  final _autoPlayStorage = KeyValueStorage(autoPlayKey);
  final _defaultSleepTimerStorage = KeyValueStorage(defaultSleepTimerKey);
  final _autoSleepTimerStorage = KeyValueStorage(autoSleepTimerKey);
  final _autoSleepTimerModeStorage = KeyValueStorage(autoSleepTimerModeKey);
  final _autoSleepTimerStartStorage = KeyValueStorage(autoSleepTimerStartKey);
  final _autoSleepTimerEndStorage = KeyValueStorage(autoSleepTimerEndKey);
  final _cacheStorage = KeyValueStorage(cacheMaxKey);
  final _podcastLayoutStorage = KeyValueStorage(podcastLayoutKey);
  final _favLayoutStorage = KeyValueStorage(favLayoutKey);
  final _downloadLayoutStorage = KeyValueStorage(downloadLayoutKey);
  final _recentLayoutStorage = KeyValueStorage(recentLayoutKey);
  final _autoDeleteStorage = KeyValueStorage(autoDeleteKey);
  final _autoDownloadStorage = KeyValueStorage(autoDownloadNetworkKey);
  final _fastForwardSecondsStorage = KeyValueStorage(fastForwardSecondsKey);
  final _rewindSecondsStorage = KeyValueStorage(rewindSecondsKey);
  final _localeStorage = KeyValueStorage(localeKey);
  final _showNotesFontStorage = KeyValueStorage(showNotesFontKey);
  final _openPlaylistDefaultStorage = KeyValueStorage(openPlaylistDefaultKey);
  final _openAllPodcastDefaultStorage = KeyValueStorage(
    openAllPodcastDefaultKey,
  );
  final _useWallpaperThemeStorage = KeyValueStorage(useWallpapterThemeKey);
  final _fontScaleStorage = KeyValueStorage(fontScaleKey);
  final _iconScaleStorage = KeyValueStorage(iconScaleKey);

  static const double minFontScale = 0.85;
  static const double maxFontScale = 1.40;
  static const double minIconScale = 0.85;
  static const double maxIconScale = 1.35;

  static final RegExp _rgbHexPattern = RegExp(r'^[0-9a-fA-F]{6}$');
  static final RegExp _argbHexPattern = RegExp(r'^[0-9a-fA-F]{8}$');

  static TextTheme _buildTextTheme(ColorScheme scheme) {
    final primary = scheme.onSurface;
    final secondary = scheme.onSurfaceVariant;
    return TextTheme(
      headlineSmall: TextStyle(
        fontSize: 20.0,
        color: primary,
        fontWeight: FontWeight.w600,
        height: 1.3,
        letterSpacing: -0.2,
      ),
      titleLarge: TextStyle(
        fontSize: 18.0,
        color: primary,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      titleMedium: TextStyle(
        fontSize: 15.5,
        color: primary,
        fontWeight: FontWeight.w600,
        height: 1.35,
      ),
      titleSmall: TextStyle(
        fontSize: 13.5,
        color: primary,
        fontWeight: FontWeight.w600,
        height: 1.3,
      ),
      bodyLarge: TextStyle(
        fontSize: 15.5,
        color: primary,
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      bodyMedium: TextStyle(
        fontSize: 14.0,
        color: primary,
        fontWeight: FontWeight.w400,
        height: 1.4,
      ),
      bodySmall: TextStyle(
        fontSize: 12.5,
        color: secondary,
        fontWeight: FontWeight.w400,
        height: 1.35,
      ),
      labelLarge: TextStyle(
        fontSize: 14.5,
        color: primary,
        fontWeight: FontWeight.w500,
        height: 1.3,
      ),
      labelMedium: TextStyle(
        fontSize: 12.5,
        color: secondary,
        fontWeight: FontWeight.w500,
        height: 1.3,
      ),
      labelSmall: TextStyle(
        fontSize: 11.0,
        color: secondary,
        fontWeight: FontWeight.w500,
        height: 1.25,
      ),
    );
  }

  static ColorScheme _applySurfaceRoles(
    ColorScheme scheme, {
    required bool isRealDark,
  }) {
    if (scheme.brightness == Brightness.light) {
      return scheme.copyWith(
        surface: const Color(0xFFF6F7F9),
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: const Color(0xFFF0F2F5),
        surfaceContainer: const Color(0xFFEAEDF2),
        surfaceContainerHigh: const Color(0xFFE3E7EE),
        surfaceContainerHighest: const Color(0xFFDADFE8),
        onSurface: const Color(0xFF1A1C1E),
        onSurfaceVariant: const Color(0xFF5F6368),
        outlineVariant: const Color(0xFFDCE0E6),
      );
    }
    if (isRealDark) {
      return scheme.copyWith(
        surface: Colors.black,
        surfaceContainerLowest: Colors.black,
        surfaceContainerLow: const Color(0xFF101114),
        surfaceContainer: const Color(0xFF16181C),
        surfaceContainerHigh: const Color(0xFF1E2126),
        surfaceContainerHighest: const Color(0xFF282C33),
        onSurface: const Color(0xFFE8EAED),
        onSurfaceVariant: const Color(0xFF9AA0A6),
        outlineVariant: const Color(0xFF2A2E35),
      );
    }
    return scheme.copyWith(
      surface: const Color(0xFF121316),
      surfaceContainerLowest: const Color(0xFF0D0E10),
      surfaceContainerLow: const Color(0xFF191B1F),
      surfaceContainer: const Color(0xFF202328),
      surfaceContainerHigh: const Color(0xFF282C33),
      surfaceContainerHighest: const Color(0xFF323740),
      onSurface: const Color(0xFFE8EAED),
      onSurfaceVariant: const Color(0xFF9AA0A6),
      outlineVariant: const Color(0xFF2F333B),
    );
  }

  static ThemeData buildThemeFromScheme(
    ColorScheme rawScheme, {
    required bool isRealDark,
    bool preserveDynamicSurfaces = false,
    double iconScale = 1.0,
  }) {
    final scheme = preserveDynamicSurfaces
        ? (isRealDark && rawScheme.brightness == Brightness.dark
              ? rawScheme.copyWith(
                  surface: Colors.black,
                  surfaceContainerLowest: Colors.black,
                  surfaceContainerLow: const Color(0xFF101114),
                  surfaceContainer: const Color(0xFF16181C),
                  surfaceContainerHigh: const Color(0xFF1E2126),
                  surfaceContainerHighest: const Color(0xFF282C33),
                )
              : rawScheme)
        : _applySurfaceRoles(rawScheme, isRealDark: isRealDark);
    final isDark = scheme.brightness == Brightness.dark;
    final textTheme = _buildTextTheme(scheme);
    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: scheme.brightness,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: isDark
          ? Brightness.light
          : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );

    final base = isDark ? ThemeData.dark() : ThemeData.light();
    return base.copyWith(
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      primaryColor: isDark
          ? (isRealDark ? Colors.black : scheme.surfaceContainerLow)
          : scheme.surface,
      primaryColorLight: scheme.surfaceContainerLowest,
      primaryColorDark: scheme.surfaceContainerHighest,
      textTheme: textTheme,
      iconTheme: IconThemeData(
        color: scheme.onSurface,
        size: 24.0 * iconScale,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: textTheme.titleLarge?.copyWith(color: scheme.onSurface),
        iconTheme: IconThemeData(
          color: scheme.onSurface,
          size: 24.0 * iconScale,
        ),
        actionsIconTheme: IconThemeData(
          color: scheme.onSurface,
          size: 24.0 * iconScale,
        ),
        systemOverlayStyle: overlayStyle,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: scheme.onSurface,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: scheme.primary,
        dividerColor: Colors.transparent,
        labelStyle: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
        unselectedLabelStyle: textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionHandleColor: scheme.primary,
        selectionColor: scheme.primary.withValues(alpha: 0.25),
      ),
      buttonTheme: ButtonThemeData(
        height: 36,
        hoverColor: scheme.primary.withValues(alpha: 0.12),
        splashColor: scheme.primary.withValues(alpha: 0.16),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) return null;
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return null;
        }),
        checkColor: WidgetStatePropertyAll(scheme.onPrimary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) return null;
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return scheme.onSurfaceVariant;
        }),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.onSurface.withValues(alpha: 0.38);
          }
          if (states.contains(WidgetState.selected)) return scheme.onPrimary;
          return scheme.outline;
        }),
        trackColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.disabled)) {
            return scheme.surfaceContainerHighest.withValues(alpha: 0.5);
          }
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return scheme.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith<Color?>((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return scheme.outlineVariant;
        }),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        clipBehavior: Clip.antiAlias,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.65),
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: textTheme.bodyMedium?.copyWith(
          color: scheme.onInverseSurface,
        ),
        actionTextColor: scheme.inversePrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      timePickerTheme: TimePickerThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        dialBackgroundColor: scheme.surfaceContainerHighest,
        dialHandColor: scheme.primary,
        dialTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.onPrimary;
          return scheme.onSurface;
        }),
        hourMinuteColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primaryContainer;
          }
          return scheme.surfaceContainerHighest;
        }),
        hourMinuteTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimaryContainer;
          }
          return scheme.onSurface;
        }),
        dayPeriodColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.primaryContainer;
          }
          return Colors.transparent;
        }),
        dayPeriodTextColor: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return scheme.onPrimaryContainer;
          }
          return scheme.onSurfaceVariant;
        }),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }

  Future<void>? _secondaryInit;
  ThemeData? _cachedLightTheme;
  Color? _cachedLightAccent;
  double? _cachedLightIconScale;
  ThemeData? _cachedDarkTheme;
  Color? _cachedDarkAccent;
  bool? _cachedRealDark;
  double? _cachedDarkIconScale;

  Future initData() async {
    await Future.wait([
      retireGpodderIntegration(
        cancelSyncWork: (uniqueName) async {
          if (Platform.isAndroid) {
            await Workmanager().cancelByUniqueName(uniqueName);
            await Workmanager().initialize(callbackDispatcher);
          }
        },
      ),
      _getTheme(),
      _getAccentSetColor(),
      _getShowIntro(),
      _getRealDark(),
      _getUseWallpaperTheme(),
      _getOpenPlaylistDefault(),
      _getDisplayScales(),
    ]);
  }

  Future<void> _initSecondaryData() async {
    await Future.wait([
      _getLocale(),
      _getAutoUpdate(),
      _getDownloadUsingData(),
      _getSleepTimerData(),
      _getPlayerSeconds(),
      _getShowNotesFonts(),
      _getOpenAllPodcastDefault(),
      _getUpdateInterval(),
    ]);
    if (_initUpdateTag == 0) {
      setWorkManager(24);
    } else if (_autoUpdate == true && (_initialShowIntor ?? 3) < 3) {
      await cancelWork();
      setWorkManager(_initUpdateTag);
      await saveShowIntro(3);
    }
  }

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _secondaryInit ??= _initSecondaryData();
  }

  Locale? _locale;

  /// Load locale.
  Locale? get locale => _locale;

  Future<void> setLocale(Locale? locale) async {
    _locale = locale;
    if (locale == null) {
      await _localeStorage.saveStringList([]);
      await findSystemLocale();
      final parts = Intl.systemLocale.split('_');
      final systemLocale = parts.length >= 2 && parts[1] == 'Hans'
          ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans')
          : Locale(parts.isNotEmpty ? parts.first : 'en');
      await S.load(systemLocale);
    } else {
      await _localeStorage.saveStringList([
        locale.languageCode,
        locale.scriptCode ?? locale.countryCode ?? '',
      ]);
      await S.load(locale);
    }
    notifyListeners();
  }

  /// Set thememode. default auto.
  ThemeMode? _theme;
  ThemeMode? get theme => _theme;

  ThemeData get lightTheme {
    final accent = _accentSetColor ?? Colors.teal[500]!;
    if (_cachedLightTheme != null &&
        _cachedLightAccent == accent &&
        _cachedLightIconScale == _iconScale) {
      return _cachedLightTheme!;
    }
    final built = buildThemeFromScheme(
      _colors(Brightness.light, accent),
      isRealDark: false,
      iconScale: _iconScale,
    );
    _cachedLightAccent = accent;
    _cachedLightIconScale = _iconScale;
    _cachedLightTheme = built;
    return built;
  }

  ThemeData get darkTheme {
    final accent = _accentSetColor ?? Colors.teal[500]!;
    final isRealDark = _realDark ?? false;
    if (_cachedDarkTheme != null &&
        _cachedDarkAccent == accent &&
        _cachedRealDark == isRealDark &&
        _cachedDarkIconScale == _iconScale) {
      return _cachedDarkTheme!;
    }
    final built = buildThemeFromScheme(
      _colors(Brightness.dark, accent),
      isRealDark: isRealDark,
      iconScale: _iconScale,
    );
    _cachedDarkAccent = accent;
    _cachedRealDark = isRealDark;
    _cachedDarkIconScale = _iconScale;
    _cachedDarkTheme = built;
    return built;
  }

  set setTheme(ThemeMode? mode) {
    _theme = mode;
    _saveTheme();
    notifyListeners();
  }

  ColorScheme _colors(Brightness brightness, Color targetColor) {
    return ColorScheme.fromSeed(seedColor: targetColor, brightness: brightness);
  }

  void setWorkManager(int? hour) {
    _updateInterval = hour;
    notifyListeners();
    _saveUpdateInterval();
    Workmanager().initialize(callbackDispatcher);
    if (Platform.isAndroid) {
      Workmanager().registerPeriodicTask(
        "1",
        "update_podcasts",
        frequency: Duration(hours: hour!),
        initialDelay: Duration(seconds: 10),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    }
    developer.log('work manager init done + ');
  }

  Future cancelWork() async {
    await Workmanager().cancelByUniqueName('1');
    developer.log('work job cancelled');
  }

  Color? _accentSetColor;
  Color? get accentSetColor => _accentSetColor;

  set setAccentColor(Color color) {
    _accentSetColor = color;
    _saveAccentSetColor();
    notifyListeners();
  }

  int? _updateInterval;
  int? get updateInterval => _updateInterval;

  int? _initUpdateTag;

  /// Auto syncing podcasts in background, default true.
  bool? _autoUpdate;
  bool? get autoUpdate => _autoUpdate;
  set autoUpdate(bool? boo) {
    _autoUpdate = boo;
    _saveAutoUpdate();
    notifyListeners();
  }

  /// Confirem before using data to download episode, default true(reverse).
  bool? _downloadUsingData;
  bool? get downloadUsingData => _downloadUsingData;
  set downloadUsingData(bool? boo) {
    _downloadUsingData = boo;
    _saveDownloadUsingData();
    notifyListeners();
  }

  int? _initialShowIntor;
  bool? _showIntro;
  bool? get showIntro => _showIntro;

  /// Real dark theme, default false.
  bool? _realDark;
  bool? get realDark => _realDark;
  set setRealDark(bool boo) {
    _realDark = boo;
    _setRealDark();
    notifyListeners();
  }

  /// Use wallpaper theme, default false.
  bool? _useWallpaperTheme;
  bool? get useWallpaperTheme => _useWallpaperTheme;
  set setWallpaperTheme(bool boo) {
    _useWallpaperTheme = boo;
    _saveUseWallpaperTheme();
    notifyListeners();
  }

  /// Open playlist page default
  bool? _openPlaylistDefault;
  bool? get openPlaylistDefault => _openPlaylistDefault;
  set openPlaylistDefault(bool? boo) {
    _openPlaylistDefault = boo;
    _setOpenPlaylistDefault();
    notifyListeners();
  }

  /// Open all podcasts page default
  bool? _openAllPodcastDefault;
  bool? get openAllPodcastDefalt => _openAllPodcastDefault;
  set openAllPodcastDefault(boo) {
    _openAllPodcastDefault = boo;
    _setOpenAllPodcastDefault();
    notifyListeners();
  }

  int? _defaultSleepTimer;
  int? get defaultSleepTimer => _defaultSleepTimer;
  set setDefaultSleepTimer(int i) {
    _defaultSleepTimer = i;
    _setDefaultSleepTimer();
    notifyListeners();
  }

  bool? _autoPlay;
  bool? get autoPlay => _autoPlay;
  set setAutoPlay(bool boo) {
    _autoPlay = boo;
    notifyListeners();
    _saveAutoPlay();
  }

  /// Auto start sleep timer at night. Defualt false.
  bool? _autoSleepTimer;
  bool? get autoSleepTimer => _autoSleepTimer;
  set setAutoSleepTimer(bool boo) {
    _autoSleepTimer = boo;
    notifyListeners();
    _saveAutoSleepTimer();
  }

  int? _autoSleepTimerMode;
  int? get autoSleepTimerMode => _autoSleepTimerMode;
  set setAutoSleepTimerMode(int mode) {
    _autoSleepTimerMode = mode;
    notifyListeners();
    _saveAutoSleepTimerMode();
  }

  int? _autoSleepTimerStart;
  int? get autoSleepTimerStart => _autoSleepTimerStart;
  set setAutoSleepTimerStart(int start) {
    _autoSleepTimerStart = start;
    notifyListeners();
    _saveAutoSleepTimerStart();
  }

  int? _autoSleepTimerEnd;
  int? get autoSleepTimerEnd => _autoSleepTimerEnd;
  set setAutoSleepTimerEnd(int end) {
    _autoSleepTimerEnd = end;
    notifyListeners();
    _saveAutoSleepTimerEnd();
  }

  int? _fastForwardSeconds;
  int? get fastForwardSeconds => _fastForwardSeconds;
  set setFastForwardSeconds(int sec) {
    _fastForwardSeconds = sec;
    notifyListeners();
    _saveFastForwardSeconds();
  }

  int? _rewindSeconds;
  int? get rewindSeconds => _rewindSeconds;
  set setRewindSeconds(int sec) {
    _rewindSeconds = sec;
    notifyListeners();
    _saveRewindSeconds();
  }

  late int _showNotesFontIndex;
  int get showNotesFontIndex => _showNotesFontIndex;
  TextStyle get showNoteFontStyle => showNotesFontStyles[_showNotesFontIndex];
  set setShowNoteFontStyle(int index) {
    _showNotesFontIndex = index;
    notifyListeners();
    _saveShowNotesFonts();
  }

  double _fontScale = 1.0;
  double get fontScale => _fontScale;
  set setFontScale(double value) {
    final clamped = value.clamp(minFontScale, maxFontScale);
    if ((_fontScale - clamped).abs() < 0.001) return;
    _fontScale = clamped;
    notifyListeners();
    _saveFontScale();
  }

  double _iconScale = 1.0;
  double get iconScale => _iconScale;
  set setIconScale(double value) {
    final clamped = value.clamp(minIconScale, maxIconScale);
    if ((_iconScale - clamped).abs() < 0.001) return;
    _iconScale = clamped;
    notifyListeners();
    _saveIconScale();
  }

  Future<void> _getDisplayScales() async {
    final results = await Future.wait<double?>([
      _fontScaleStorage.getDouble(defaultValue: 1.0),
      _iconScaleStorage.getDouble(defaultValue: 1.0),
    ]);
    final loadedFont = results[0] ?? 1.0;
    final loadedIcon = results[1] ?? 1.0;
    _fontScale = loadedFont <= 0
        ? 1.0
        : loadedFont.clamp(minFontScale, maxFontScale);
    _iconScale = loadedIcon <= 0
        ? 1.0
        : loadedIcon.clamp(minIconScale, maxIconScale);
  }

  Future<void> _saveFontScale() async {
    await _fontScaleStorage.saveDouble(_fontScale);
  }

  Future<void> _saveIconScale() async {
    await _iconScaleStorage.saveDouble(_iconScale);
  }

  Future _getTheme() async {
    var mode = await _themeStorage.getInt();
    _theme = ThemeMode.values[mode];
  }

  Future<void> _getAccentSetColor() async {
    final storedValue = (await _accentStorage.getString()).trim();
    final hex = storedValue.startsWith('#')
        ? storedValue.substring(1)
        : storedValue;
    final isRgb = _rgbHexPattern.hasMatch(hex);
    final isArgb = !isRgb && _argbHexPattern.hasMatch(hex);

    if (isRgb || isArgb) {
      final value = int.parse(hex, radix: 16);
      _accentSetColor = Color(isRgb ? 0xFF000000 | value : value)
          .withValues(alpha: 1.0);
      return;
    }

    _accentSetColor = Colors.teal[500];
    await _saveAccentSetColor();
  }

  Future _getAutoUpdate() async {
    _autoUpdate = await _autoupdateStorage.getBool(
      defaultValue: true,
      reverse: true,
    );
  }

  Future _getUpdateInterval() async {
    _initUpdateTag = await _intervalStorage.getInt();
    _updateInterval = _initUpdateTag;
  }

  Future _getDownloadUsingData() async {
    _downloadUsingData = await _downloadUsingDataStorage.getBool(
      defaultValue: true,
      reverse: true,
    );
  }

  Future _saveDownloadUsingData() async {
    await _downloadUsingDataStorage.saveBool(_downloadUsingData, reverse: true);
  }

  Future _getShowIntro() async {
    _initialShowIntor = await _introStorage.getInt();
    _showIntro = _initialShowIntor == 0;
  }

  Future _getRealDark() async {
    _realDark = await _realDarkStorage.getBool(defaultValue: false);
  }

  Future _getUseWallpaperTheme() async {
    _useWallpaperTheme = await _useWallpaperThemeStorage.getBool(
      defaultValue: true,
    );
  }

  Future _getOpenPlaylistDefault() async {
    _openPlaylistDefault = await _openPlaylistDefaultStorage.getBool(
      defaultValue: false,
    );
  }

  Future _getOpenAllPodcastDefault() async {
    _openAllPodcastDefault = await _openAllPodcastDefaultStorage.getBool(
      defaultValue: false,
    );
  }

  Future _getSleepTimerData() async {
    final results = await Future.wait<dynamic>([
      _defaultSleepTimerStorage.getInt(defaultValue: 30),
      _autoSleepTimerStorage.getBool(defaultValue: false),
      _autoSleepTimerStartStorage.getInt(defaultValue: 1380),
      _autoSleepTimerEndStorage.getInt(defaultValue: 360),
      _autoPlayStorage.getBool(defaultValue: true, reverse: true),
      _autoSleepTimerModeStorage.getInt(),
    ]);
    _defaultSleepTimer = results[0] as int;
    _autoSleepTimer = results[1] as bool;
    _autoSleepTimerStart = results[2] as int;
    _autoSleepTimerEnd = results[3] as int;
    _autoPlay = results[4] as bool;
    _autoSleepTimerMode = results[5] as int;
  }

  Future _getPlayerSeconds() async {
    final results = await Future.wait<int>([
      _rewindSecondsStorage.getInt(defaultValue: 10),
      _fastForwardSecondsStorage.getInt(defaultValue: 30),
    ]);
    _rewindSeconds = results[0];
    _fastForwardSeconds = results[1];
  }

  Future _getLocale() async {
    var localeString = await _localeStorage.getStringList();
    if (localeString.isEmpty) {
      await findSystemLocale();
      String systemLanCode;
      final list = Intl.systemLocale.split('_');
      if (list.length == 2) {
        systemLanCode = list.first;
      } else if (list.length == 3) {
        systemLanCode = '${list[0]}_${list[1]}';
      } else {
        systemLanCode = 'en';
      }
      _locale = Locale(systemLanCode);
    } else {
      _locale = Locale(localeString.first, localeString[1]);
    }
    await S.load(_locale!);
  }

  Future<void> _getShowNotesFonts() async {
    _showNotesFontIndex = await _showNotesFontStorage.getInt(defaultValue: 1);
  }

  Future<void> _saveAccentSetColor() async {
    final rgb = _accentSetColor!.toARGB32() & 0x00FFFFFF;
    await _accentStorage.saveString(
      rgb.toRadixString(16).padLeft(6, '0').toUpperCase(),
    );
  }

  Future<void> _setRealDark() async {
    await _realDarkStorage.saveBool(_realDark);
  }

  Future<void> _setOpenPlaylistDefault() async {
    await _openPlaylistDefaultStorage.saveBool(_openPlaylistDefault);
  }

  Future<void> _setOpenAllPodcastDefault() async {
    await _openAllPodcastDefaultStorage.saveBool(_openAllPodcastDefault);
  }

  Future<void> saveShowIntro(int i) async {
    await _introStorage.saveInt(i);
  }

  Future<void> _saveUpdateInterval() async {
    await _intervalStorage.saveInt(_updateInterval!);
  }

  Future<void> _saveTheme() async {
    await _themeStorage.saveInt(_theme!.index);
  }

  Future<void> _saveAutoUpdate() async {
    await _autoupdateStorage.saveBool(_autoUpdate, reverse: true);
  }

  Future<void> _saveAutoPlay() async {
    await _autoPlayStorage.saveBool(_autoPlay, reverse: true);
  }

  Future<void> _setDefaultSleepTimer() async {
    await _defaultSleepTimerStorage.saveInt(_defaultSleepTimer!);
  }

  Future<void> _saveAutoSleepTimer() async {
    await _autoSleepTimerStorage.saveBool(_autoSleepTimer);
  }

  Future<void> _saveUseWallpaperTheme() async {
    await _useWallpaperThemeStorage.saveBool(_useWallpaperTheme);
  }

  Future<void> _saveAutoSleepTimerMode() async {
    await _autoSleepTimerModeStorage.saveInt(_autoSleepTimerMode!);
  }

  Future<void> _saveAutoSleepTimerStart() async {
    await _autoSleepTimerStartStorage.saveInt(_autoSleepTimerStart!);
  }

  Future<void> _saveAutoSleepTimerEnd() async {
    await _autoSleepTimerEndStorage.saveInt(_autoSleepTimerEnd!);
  }

  Future<void> _saveFastForwardSeconds() async {
    await _fastForwardSecondsStorage.saveInt(_fastForwardSeconds!);
  }

  Future<void> _saveRewindSeconds() async {
    await _rewindSecondsStorage.saveInt(_rewindSeconds!);
  }

  Future<void> _saveShowNotesFonts() async {
    await _showNotesFontStorage.saveInt(_showNotesFontIndex);
  }

  Future<SettingsBackup> backup() async {
    final results = await Future.wait<dynamic>([
      _themeStorage.getInt(),
      _accentStorage.getString(),
      _realDarkStorage.getBool(defaultValue: false),
      _useWallpaperThemeStorage.getBool(defaultValue: true),
      _autoPlayStorage.getBool(defaultValue: true, reverse: true),
      _autoupdateStorage.getBool(defaultValue: true, reverse: true),
      _intervalStorage.getInt(),
      _downloadUsingDataStorage.getBool(defaultValue: true, reverse: true),
      _cacheStorage.getInt(defaultValue: 500 * 1024 * 1024),
      _podcastLayoutStorage.getInt(),
      _recentLayoutStorage.getInt(),
      _favLayoutStorage.getInt(),
      _downloadLayoutStorage.getInt(),
      _autoDownloadStorage.getBool(defaultValue: false),
      KeyValueStorage(episodePopupMenuKey).getMenu(),
      _autoDeleteStorage.getInt(),
      _autoSleepTimerStorage.getBool(defaultValue: false),
      _autoSleepTimerStartStorage.getInt(),
      _autoSleepTimerEndStorage.getInt(),
      _autoSleepTimerModeStorage.getInt(),
      _defaultSleepTimerStorage.getInt(),
      KeyValueStorage(tapToOpenPopupMenuKey).getBool(defaultValue: false),
      _fastForwardSecondsStorage.getInt(defaultValue: 30),
      _rewindSecondsStorage.getInt(defaultValue: 10),
      KeyValueStorage(playerHeightKey).getInt(defaultValue: 0),
      _localeStorage.getStringList(),
      KeyValueStorage(hideListenedKey).getBool(defaultValue: false),
      KeyValueStorage(notificationLayoutKey).getInt(defaultValue: 0),
      _showNotesFontStorage.getInt(defaultValue: 1),
      KeyValueStorage(speedListKey).getStringList(),
      KeyValueStorage(hidePodcastDiscoveryKey).getBool(defaultValue: false),
      KeyValueStorage(markListenedAfterSkipKey).getBool(defaultValue: false),
      KeyValueStorage(deleteAfterPlayedKey).getBool(defaultValue: false),
      _openPlaylistDefaultStorage.getBool(defaultValue: false),
      _openAllPodcastDefaultStorage.getBool(defaultValue: false),
    ]);
    final episodePopupMenu = results[14] as List<int>;
    final localeList = results[25] as List<String>;
    final backupLocale = localeList.isEmpty
        ? ''
        : '${localeList.first}-${localeList[1]}';

    return SettingsBackup(
      theme: results[0] as int,
      accentColor: results[1] as String,
      realDark: results[2] as bool,
      useWallpaperTheme: results[3] as bool,
      autoPlay: results[4] as bool,
      autoUpdate: results[5] as bool,
      updateInterval: results[6] as int,
      downloadUsingData: results[7] as bool,
      cacheMax: results[8] as int,
      podcastLayout: results[9] as int,
      recentLayout: results[10] as int,
      favLayout: results[11] as int,
      downloadLayout: results[12] as int,
      autoDownloadNetwork: results[13] as bool,
      episodePopupMenu: episodePopupMenu.map((e) => e.toString()).toList(),
      autoDelete: results[15] as int,
      autoSleepTimer: results[16] as bool,
      autoSleepTimerStart: results[17] as int,
      autoSleepTimerEnd: results[18] as int,
      autoSleepTimerMode: results[19] as int,
      defaultSleepTime: results[20] as int,
      tapToOpenPopupMenu: results[21] as bool,
      fastForwardSeconds: results[22] as int,
      rewindSeconds: results[23] as int,
      playerHeight: results[24] as int,
      locale: backupLocale,
      hideListened: results[26] as bool,
      notificationLayout: results[27] as int,
      showNotesFont: results[28] as int,
      speedList: results[29] as List<String>,
      hidePodcastDiscovery: results[30] as bool,
      markListenedAfterSkip: results[31] as bool,
      deleteAfterPlayed: results[32] as bool,
      openPlaylistDefault: results[33] as bool,
      openAllPodcastDefault: results[34] as bool,
    );
  }

  Future<void> restore(SettingsBackup backup) async {
    await Future.wait([
      _themeStorage.saveInt(backup.theme!),
      _accentStorage.saveString(backup.accentColor!),
      _realDarkStorage.saveBool(backup.realDark),
      _useWallpaperThemeStorage.saveBool(backup.useWallpaperTheme),
      _autoPlayStorage.saveBool(backup.autoPlay, reverse: true),
      _autoupdateStorage.saveBool(backup.autoUpdate, reverse: true),
      _intervalStorage.saveInt(backup.updateInterval!),
      _downloadUsingDataStorage.saveBool(
        backup.downloadUsingData,
        reverse: true,
      ),
      _cacheStorage.saveInt(backup.cacheMax!),
      _podcastLayoutStorage.saveInt(backup.podcastLayout!),
      _recentLayoutStorage.saveInt(backup.recentLayout!),
      _favLayoutStorage.saveInt(backup.favLayout!),
      _downloadLayoutStorage.saveInt(backup.downloadLayout!),
      _autoDownloadStorage.saveBool(backup.autoDownloadNetwork),
      KeyValueStorage(episodePopupMenuKey)
          .saveStringList(backup.episodePopupMenu!),
      _autoDeleteStorage.saveInt(backup.autoDelete!),
      _autoSleepTimerStorage.saveBool(backup.autoSleepTimer),
      _autoSleepTimerStartStorage.saveInt(backup.autoSleepTimerStart!),
      _autoSleepTimerEndStorage.saveInt(backup.autoSleepTimerEnd!),
      _autoSleepTimerModeStorage.saveInt(backup.autoSleepTimerMode!),
      _defaultSleepTimerStorage.saveInt(backup.defaultSleepTime!),
      _fastForwardSecondsStorage.saveInt(backup.fastForwardSeconds!),
      _rewindSecondsStorage.saveInt(backup.rewindSeconds!),
      KeyValueStorage(playerHeightKey).saveInt(backup.playerHeight!),
      KeyValueStorage(tapToOpenPopupMenuKey)
          .saveBool(backup.tapToOpenPopupMenu),
      KeyValueStorage(hideListenedKey).saveBool(backup.hideListened),
      KeyValueStorage(notificationLayoutKey)
          .saveInt(backup.notificationLayout!),
      _showNotesFontStorage.saveInt(backup.showNotesFont!),
      KeyValueStorage(speedListKey).saveStringList(backup.speedList!),
      KeyValueStorage(markListenedAfterSkipKey)
          .saveBool(backup.markListenedAfterSkip),
      KeyValueStorage(deleteAfterPlayedKey)
          .saveBool(backup.deleteAfterPlayed),
      _openPlaylistDefaultStorage.saveBool(backup.openPlaylistDefault),
      _openAllPodcastDefaultStorage.saveBool(backup.openAllPodcastDefault),
    ]);

    if (backup.locale == '') {
      await Future.wait([
        _localeStorage.saveStringList([]),
        S.load(Locale(Intl.systemLocale)),
      ]);
    } else {
      var localeList = backup.locale!.split('-');
      Locale backupLocale;
      if (localeList[1] == 'null') {
        backupLocale = Locale(localeList.first);
      } else {
        backupLocale = Locale(localeList.first, localeList[1]);
      }
      await Future.wait([
        _localeStorage.saveStringList([
          backupLocale.languageCode,
          backupLocale.countryCode,
        ]),
        S.load(backupLocale),
      ]);
    }
    await Future.wait([
      initData(),
      _getAutoUpdate(),
      _getDownloadUsingData(),
      _getSleepTimerData(),
      _getPlayerSeconds(),
      _getShowNotesFonts(),
      _getOpenAllPodcastDefault(),
      _getUpdateInterval(),
    ]);
    if (_autoUpdate!) {
      await cancelWork();
      setWorkManager(_initUpdateTag);
      await saveShowIntro(3);
    }
  }
}
