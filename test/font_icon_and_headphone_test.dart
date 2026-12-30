// ignore_for_file: experimental_member_use

import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsacdop/generated/l10n.dart';
import 'package:tsacdop/local_storage/key_value_storage.dart';
import 'package:tsacdop/settings/theme.dart';
import 'package:tsacdop/state/audio_state.dart';
import 'package:tsacdop/state/setting_state.dart';

import 'support/playback_fakes.dart';

AudioDevice _device(AudioDeviceType type, {bool isOutput = true}) => AudioDevice(
  id: '${type.name}-$isOutput',
  name: type.name,
  isInput: !isOutput,
  isOutput: isOutput,
  type: type,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('#62 Font and icon size configuration', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists and clamps fontScale and iconScale and scales IconTheme', () async {
      final settings = SettingState();
      await settings.initData();
      expect(settings.fontScale, 1.0);
      expect(settings.iconScale, 1.0);
      expect(settings.lightTheme.iconTheme.size, 24.0);

      settings.setFontScale = 1.25;
      settings.setIconScale = 1.2;
      expect(settings.fontScale, 1.25);
      expect(settings.iconScale, 1.2);
      expect(settings.lightTheme.iconTheme.size, closeTo(28.8, 0.01));
      expect(settings.darkTheme.iconTheme.size, closeTo(28.8, 0.01));
      expect(settings.lightTheme.appBarTheme.iconTheme?.size, closeTo(28.8, 0.01));

      // Clamps out-of-range values safely.
      settings.setFontScale = 5.0;
      settings.setIconScale = 0.1;
      expect(settings.fontScale, SettingState.maxFontScale);
      expect(settings.iconScale, SettingState.minIconScale);

      // Restores persisted values on a fresh instance.
      final reloaded = SettingState();
      await reloaded.initData();
      expect(reloaded.fontScale, SettingState.maxFontScale);
      expect(reloaded.iconScale, SettingState.minIconScale);
    });

    testWidgets('ThemeSetting renders font and icon size sliders and reset buttons', (
      tester,
    ) async {
      final settings = SettingState();
      await settings.initData();
      settings.setShowNoteFontStyle = 0;
      settings.setFontScale = 1.2;
      settings.setIconScale = 1.15;

      await tester.pumpWidget(
        ChangeNotifierProvider<SettingState>.value(
          value: settings,
          child: MaterialApp(
            localizationsDelegates: const [
              S.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: S.delegate.supportedLocales,
            home: const ThemeSetting(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Icon size'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(find.text('Font size'), findsOneWidget);
      expect(find.text('120%'), findsOneWidget);
      expect(find.text('Icon size'), findsOneWidget);
      expect(find.text('115%'), findsOneWidget);
      expect(find.text('Reset'), findsNWidgets(2));

      await tester.tap(find.text('Reset').first);
      await tester.pumpAndSettle();
      expect(settings.fontScale, 1.0);
    });
  });

  group('#28 Resume playback on headphone reconnect', () {
    test('resumes when wired, USB, or Bluetooth headphones reconnect after disconnect pause', () {
      for (final type in [
        AudioDeviceType.wiredHeadphones,
        AudioDeviceType.wiredHeadset,
        AudioDeviceType.usbAudio,
        AudioDeviceType.bluetoothA2dp,
      ]) {
        final tracker = HeadphoneReconnectTracker(enabled: true);
        expect(tracker.onBecomingNoisy(isPlaying: true), isTrue);
        expect(tracker.pausedByDisconnect, isTrue);

        final resumed = tracker.shouldResumeOnDevicesChanged(
          AudioDevicesChangedEvent(
            devicesAdded: {_device(type)},
            devicesRemoved: const {},
          ),
          isPlaying: false,
          canResumePlayback: true,
        );
        expect(resumed, isTrue, reason: 'Should resume for $type');
        expect(tracker.pausedByDisconnect, isFalse);

        // Subsequent reconnect without another disconnect does not resume.
        final secondResume = tracker.shouldResumeOnDevicesChanged(
          AudioDevicesChangedEvent(
            devicesAdded: {_device(type)},
            devicesRemoved: const {},
          ),
          isPlaying: false,
          canResumePlayback: true,
        );
        expect(secondResume, isFalse);
      }
    });

    test('does not resume when disabled, not playing on unplug, cleared, or non-headphone device', () {
      // Disabled
      final disabled = HeadphoneReconnectTracker(enabled: false);
      disabled.onBecomingNoisy(isPlaying: true);
      expect(
        disabled.shouldResumeOnDevicesChanged(
          AudioDevicesChangedEvent(
            devicesAdded: {_device(AudioDeviceType.wiredHeadphones)},
            devicesRemoved: const {},
          ),
          isPlaying: false,
          canResumePlayback: true,
        ),
        isFalse,
      );

      // Was already paused before unplug
      final wasPaused = HeadphoneReconnectTracker(enabled: true);
      expect(wasPaused.onBecomingNoisy(isPlaying: false), isFalse);
      expect(
        wasPaused.shouldResumeOnDevicesChanged(
          AudioDevicesChangedEvent(
            devicesAdded: {_device(AudioDeviceType.wiredHeadphones)},
            devicesRemoved: const {},
          ),
          isPlaying: false,
          canResumePlayback: true,
        ),
        isFalse,
      );

      // Cleared by manual stop/pause/play
      final cleared = HeadphoneReconnectTracker(enabled: true);
      cleared.onBecomingNoisy(isPlaying: true);
      cleared.clear();
      expect(
        cleared.shouldResumeOnDevicesChanged(
          AudioDevicesChangedEvent(
            devicesAdded: {_device(AudioDeviceType.wiredHeadphones)},
            devicesRemoved: const {},
          ),
          isPlaying: false,
          canResumePlayback: true,
        ),
        isFalse,
      );

      // Non-headphone output or input-only device
      final speaker = HeadphoneReconnectTracker(enabled: true);
      speaker.onBecomingNoisy(isPlaying: true);
      expect(
        speaker.shouldResumeOnDevicesChanged(
          AudioDevicesChangedEvent(
            devicesAdded: {
              _device(AudioDeviceType.builtInSpeaker),
              _device(AudioDeviceType.wiredHeadset, isOutput: false),
            },
            devicesRemoved: const {},
          ),
          isPlaying: false,
          canResumePlayback: true,
        ),
        isFalse,
      );
      expect(speaker.pausedByDisconnect, isTrue);
    });

    test('AudioPlayerNotifier persists resumeOnHeadphone and notifies handler', () async {
      SharedPreferences.setMockInitialValues(preferences());
      final actions = <(String, Map<String, dynamic>?)>[];
      final handler = _RecordingAudioHandler(actions);
      final audio = AudioPlayerNotifier(
        dbHelper: TestEpisodeDatabase(),
        createHandler: (_, _) async => handler,
      );
      addTearDown(() async {
        audio.dispose();
        await handler.mediaItem.close();
        await handler.playbackState.close();
        await handler.customEvent.close();
        await handler.queue.close();
      });

      await audio.initialize();
      expect(audio.resumeOnHeadphone, isFalse);

      await audio.setResumeOnHeadphone(enabled: true);
      expect(audio.resumeOnHeadphone, isTrue);
      expect(
        await KeyValueStorage(resumeOnHeadphoneKey).getBool(defaultValue: false),
        isTrue,
      );
      expect(
        actions.any((a) => a.$1 == 'setResumeOnHeadphone' && a.$2?['enabled'] == true),
        isTrue,
      );
    });
  });
}

class _RecordingAudioHandler extends TestAudioHandler {
  final List<(String, Map<String, dynamic>?)> actions;
  _RecordingAudioHandler(this.actions);

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) {
    actions.add((name, extras));
    return super.customAction(name, extras);
  }
}
