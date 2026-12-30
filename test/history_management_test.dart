import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tsacdop/generated/l10n.dart';
import 'package:tsacdop/local_storage/key_value_storage.dart';
import 'package:tsacdop/local_storage/sqflite_localpodcast.dart';
import 'package:tsacdop/settings/history.dart';
import 'package:tsacdop/state/audio_state.dart';
import 'package:tsacdop/state/podcast_group.dart';
import 'package:tsacdop/type/play_histroy.dart';
import 'package:tsacdop/type/podcastlocal.dart';

import 'support/playback_fakes.dart';

class _TestDBHelper extends DBHelper {
  final Database db;
  _TestDBHelper(this.db);

  @override
  Future<Database> get database async => db;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const toastChannel = MethodChannel('PonnamKarthik/fluttertoast');

  late Directory tempDir;
  late Database db;
  late _TestDBHelper dbHelper;
  late TestAudioHandler handler;
  late AudioPlayerNotifier audio;
  late GroupList groupList;

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(toastChannel, (_) async => true);

    SharedPreferences.setMockInitialValues({
      ...preferences(),
      searchHistoryKey: ['flutter', 'dart'],
    });
    tempDir = await Directory.systemTemp.createTemp('tsacdop-history-test-');
    final probe = DBHelper();
    db = await databaseFactoryFfiNoIsolate.openDatabase(
      p.join(tempDir.path, 'history.db'),
      options: OpenDatabaseOptions(
        version: 9,
        onConfigure: DBHelper.configureDatabaseForTest,
        onCreate: probe.onCreateForTest,
        onUpgrade: probe.onUpgradeForTest,
      ),
    );
    dbHelper = _TestDBHelper(db);
    await dbHelper.savePodcastLocal(
      const PodcastLocal(
        'Test Podcast',
        '',
        'https://example.com/rss.xml',
        '[0, 150, 136]',
        'Author',
        'pod-1',
        '',
        '',
        '',
        [],
      ),
    );
    await dbHelper.saveHistory(
      PlayHistory('Episode 1', 'https://example.com/ep1.mp3', 600, 0.5),
    );

    handler = TestAudioHandler();
    audio = AudioPlayerNotifier(
      dbHelper: dbHelper,
      createHandler: (_, _) async => handler,
    );
    await audio.initialize();
    groupList = GroupList(dbHelper: dbHelper);
  });

  tearDown(() async {
    audio.dispose();
    groupList.dispose();
    await handler.mediaItem.close();
    await handler.playbackState.close();
    await handler.customEvent.close();
    await handler.queue.close();
    await db.close();
    await tempDir.delete(recursive: true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(toastChannel, null);
  });

  Widget buildApp() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AudioPlayerNotifier>.value(value: audio),
        ChangeNotifierProvider<GroupList>.value(value: groupList),
      ],
      child: MaterialApp(
        localizationsDelegates: const [
          S.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: S.delegate.supportedLocales,
        home: PlayedHistory(dbHelper: dbHelper),
      ),
    );
  }

  testWidgets('toggles pause listening history from history management sheet', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(find.text('Episode 1'), findsOneWidget);
    expect(audio.pauseHistory, isFalse);

    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pumpAndSettle();

    expect(find.text('Pause listening history'), findsOneWidget);
    await tester.tap(find.text('Pause listening history'));
    await tester.pumpAndSettle();

    expect(audio.pauseHistory, isTrue);
    final stored = await KeyValueStorage(
      pauseHistoryKey,
    ).getBool(defaultValue: false);
    expect(stored, isTrue);

    // Dismiss sheet and verify paused indicator icon is visible in app bar.
    Navigator.of(tester.element(find.text('Pause listening history'))).pop();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.history_toggle_off_rounded), findsOneWidget);
  });

  testWidgets('clears all history (listening, subscribe, and search)', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    expect(await dbHelper.getPlayHistory(10), hasLength(1));
    expect(await dbHelper.getSubHistory(), hasLength(1));
    expect(
      await KeyValueStorage(searchHistoryKey).getStringList(),
      ['flutter', 'dart'],
    );

    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Clear all history'));
    await tester.pumpAndSettle();

    expect(find.text('This action cannot be undone.'), findsOneWidget);
    await tester.tap(find.text('CONFIRM'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));

    expect(await dbHelper.getPlayHistory(10), isEmpty);
    expect(await dbHelper.getSubHistory(), isEmpty);
    expect(await KeyValueStorage(searchHistoryKey).getStringList(), isEmpty);
    expect(find.text('Episode 1'), findsNothing);
  });

  test('DBHelper individual clear methods only clear their own table', () async {
    await dbHelper.clearPlayHistory();
    expect(await dbHelper.getPlayHistory(10), isEmpty);
    expect(await dbHelper.getSubHistory(), hasLength(1));

    await dbHelper.saveHistory(
      PlayHistory('Episode 2', 'https://example.com/ep2.mp3', 300, 0.25),
    );
    await dbHelper.clearSubHistory();
    expect(await dbHelper.getSubHistory(), isEmpty);
    expect(await dbHelper.getPlayHistory(10), hasLength(1));
  });
}
