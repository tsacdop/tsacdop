import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsacdop/generated/l10n.dart';
import 'package:tsacdop/home/about.dart';
import 'package:tsacdop/intro_slider/app_intro.dart';
import 'package:tsacdop/state/setting_state.dart';
import 'package:tsacdop/util/extension_helper.dart';
import 'package:tsacdop/widgets/audiopanel.dart';
import 'package:tsacdop/widgets/custom_widget.dart';
import 'package:tsacdop/widgets/duraiton_picker.dart';
import 'package:tsacdop/widgets/general_dialog.dart';

Widget _themedApp({
  required ThemeData theme,
  required Widget home,
  Size size = const Size(360, 640),
  double textScale = 1.0,
  EdgeInsets padding = EdgeInsets.zero,
}) {
  return MaterialApp(
    theme: theme,
    supportedLocales: S.delegate.supportedLocales,
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: MediaQuery(
      data: MediaQueryData(
        size: size,
        padding: padding,
        viewPadding: padding,
        textScaler: TextScaler.linear(textScale),
      ),
      child: home,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Tsacdop',
      packageName: 'com.stonegate.tsacdop',
      version: '1.0.4',
      buildNumber: '53',
      buildSignature: '',
      installerStore: null,
      installTime: null,
      updateTime: null,
    );
  });

  test('theme defines distinct switch thumb/track, M3 AppBar title, dark bodySmall, and true black Real Dark', () async {
    final settings = SettingState();
    addTearDown(settings.dispose);
    await settings.initData();

    final light = settings.lightTheme;
    final dark = settings.darkTheme;

    const selected = <WidgetState>{WidgetState.selected};
    expect(
      light.switchTheme.thumbColor?.resolve(selected),
      isNot(equals(light.switchTheme.trackColor?.resolve(selected))),
    );
    expect(
      dark.switchTheme.thumbColor?.resolve(selected),
      isNot(equals(dark.switchTheme.trackColor?.resolve(selected))),
    );

    expect(light.appBarTheme.titleTextStyle?.fontSize, greaterThanOrEqualTo(18));
    expect(dark.appBarTheme.titleTextStyle?.fontSize, greaterThanOrEqualTo(18));
    expect(dark.textTheme.bodySmall, isNotNull);

    settings.setRealDark = true;
    final realDark = settings.darkTheme;
    expect(realDark.colorScheme.surface, Colors.black);
    expect(realDark.scaffoldBackgroundColor, Colors.black);
  });

  testWidgets('context.primaryColor resolves to neutral surface in dark mode', (
    tester,
  ) async {
    final settings = SettingState();
    addTearDown(settings.dispose);
    await settings.initData();
    late Color resolvedPrimary;
    late ColorScheme darkScheme;

    await tester.pumpWidget(
      _themedApp(
        theme: settings.darkTheme,
        home: Builder(
          builder: (context) {
            resolvedPrimary = context.primaryColor;
            darkScheme = context.colorScheme;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(resolvedPrimary, darkScheme.surfaceContainerLow);
    expect(resolvedPrimary, isNot(equals(darkScheme.onPrimary)));
  });

  testWidgets('AboutApp renders without overflow on narrow viewport and large text in light & real dark', (
    tester,
  ) async {
    final settings = SettingState();
    addTearDown(settings.dispose);
    await settings.initData();

    for (final realDark in [false, true]) {
      settings.setRealDark = realDark;
      final theme = realDark ? settings.darkTheme : settings.lightTheme;
      await tester.pumpWidget(
        _themedApp(
          theme: theme,
          size: const Size(320, 640),
          textScale: 1.4,
          padding: const EdgeInsets.only(top: 32, bottom: 48),
          home: const AboutApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('SlideIntro renders all 4 pages without overflow on compact screen with insets', (
    tester,
  ) async {
    final settings = SettingState();
    addTearDown(settings.dispose);
    await settings.initData();

    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ChangeNotifierProvider<SettingState>.value(
        value: settings,
        child: _themedApp(
          theme: settings.lightTheme,
          size: const Size(360, 640),
          textScale: 1.3,
          padding: const EdgeInsets.only(top: 48, bottom: 48),
          home: const SlideIntro(goto: Goto.settings),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('AudioPanel expands and collapses repeatedly without ParentDataWidget crash', (
    tester,
  ) async {
    final settings = SettingState();
    addTearDown(settings.dispose);
    await settings.initData();
    final key = GlobalKey<AudioPanelState>();

    await tester.pumpWidget(
      _themedApp(
        theme: settings.darkTheme,
        home: Scaffold(
          body: Stack(
            children: [
              const Center(child: Text('Body')),
              AudioPanel(
                key: key,
                minHeight: 70,
                maxHeight: 300,
                expandHeight: 580,
                miniPanel: const SizedBox(height: 70, child: Text('Mini')),
                expandedPanel: const SizedBox(child: Text('Expanded')),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Expand and collapse twice to verify animation controller reuse.
    for (var i = 0; i < 2; i++) {
      key.currentState!.scrollToTop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      key.currentState!.backToMini();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('DurationPicker handles taps cleanly in dark mode without exceptions', (
    tester,
  ) async {
    final settings = SettingState();
    addTearDown(settings.dispose);
    await settings.initData();
    Duration changed = Duration.zero;

    await tester.pumpWidget(
      _themedApp(
        theme: settings.darkTheme,
        home: Scaffold(
          body: Center(
            child: DurationPicker(
              duration: const Duration(seconds: 30),
              onChange: (val) => changed = val,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final center = tester.getCenter(find.byType(DurationPicker));
    await tester.tapAt(center + const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(changed.inSeconds, greaterThanOrEqualTo(0));
  });

  testWidgets('generalDialog and generalSheet render cleanly with optional/long titles', (
    tester,
  ) async {
    final settings = SettingState();
    addTearDown(settings.dispose);
    await settings.initData();

    await tester.pumpWidget(
      _themedApp(
        theme: settings.darkTheme,
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                TextButton(
                  onPressed: () => generalDialog(
                    context,
                    content: const Text('Dialog body'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('OK'),
                      ),
                    ],
                  ),
                  child: const Text('Open Dialog'),
                ),
                TextButton(
                  onPressed: () => generalSheet(
                    context,
                    title: 'A very long bottom sheet title that should ellipsize cleanly without clipping mid-character',
                    child: const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Sheet body'),
                    ),
                  ),
                  child: const Text('Open Sheet'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Dialog'));
    await tester.pumpAndSettle();
    expect(find.text('Dialog body'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();
    expect(find.text('Sheet body'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SleepTimerPicker renders cleanly at large font scale without overflow', (
    tester,
  ) async {
    final settings = SettingState();
    addTearDown(settings.dispose);
    await settings.initData();

    await tester.pumpWidget(
      _themedApp(
        theme: settings.lightTheme,
        size: const Size(320, 640),
        textScale: 1.5,
        home: Scaffold(
          body: Center(
            child: SleepTimerPicker(onChange: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
