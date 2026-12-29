// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/core/widgets/bubble_clock.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/cloud_sync_service.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/alarms/alarm_editor_sheet.dart';
import 'package:rahyar/features/alarms/alarm_meta.dart';
import 'package:rahyar/features/alarms/alarm_sound_picker_sheet.dart';
import 'package:rahyar/features/feature_pages.dart';

Widget _wrap({
  required Widget child,
  AppDatabase? db,
  bool disableAnimations = true,
  bool english = false,
}) {
  final content = MaterialApp(
    theme: buildAppTheme(dark: true),
    locale: Locale(english ? 'en' : 'fa'),
    supportedLocales: const [Locale('fa'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    builder: (context, child) => MediaQuery(
      data: MediaQueryData(
        size: const Size(412, 915),
        disableAnimations: disableAnimations,
      ),
      child: child ?? const SizedBox.shrink(),
    ),
    home: Scaffold(body: child),
  );
  if (db == null) return ProviderScope(child: content);
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
    ],
    child: content,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('rahyar/platform');
  final calls = <MethodCall>[];
  String? pendingAlarm;

  setUp(() {
    calls.clear();
    pendingAlarm = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return switch (call.method) {
            'pendingAlarmId' => pendingAlarm,
            'startAlarmChallenge' ||
            'requestAlarmPermissions' ||
            'scheduleAlarm' ||
            'setAlarmSoundRange' ||
            'startAlarmPreview' ||
            'finishAlarmSoundEdit' => true,
            'listSystemAlarmSounds' => [
              {
                'uri': 'content://media/internal/audio/media/42',
                'title': 'Coffee',
                'category': 'alarm',
              },
            ],
            'setSystemAlarmSound' => 15000,
            'focusProtectionStatus' => {
              'dndGranted': false,
              'accessibilityEnabled': true,
              'usageStatsGranted': false,
              'active': false,
              'essentialCount': 8,
            },
            _ => null,
          };
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('bubble clock digit clamping', () {
    test('converts Persian and Arabic digits and clamps hours/minutes/seconds', () {
      expect(asciiClockDigits('۰۴:۵۹'), '04:59');
      expect(asciiClockDigits('٢٣'), '23');
      expect(clampClockHour(-5), 0);
      expect(clampClockHour(23), 23);
      expect(clampClockHour(29), 23);
      expect(clampClockSexagesimal(-1), 0);
      expect(clampClockSexagesimal(59), 59);
      expect(clampClockSexagesimal(84), 59);
      expect(parseAndClampClockSegment('۲۸', max: 23), 23);
      expect(parseAndClampClockSegment('۷۵', max: 59), 59);
      expect(parseAndClampClockSegment('abc', max: 23), isNull);
    });

    testWidgets('BubbleDigitCapsule supports direct tap-to-edit clamping', (tester) async {
      var hour = 7;
      var minute = 15;
      await tester.pumpWidget(
        _wrap(
          child: StatefulBuilder(
            builder: (context, setState) => Row(
              children: [
                BubbleDigitCapsule(
                  key: const Key('test-hour'),
                  value: hour,
                  max: 23,
                  english: true,
                  onChanged: (v) => setState(() => hour = v),
                ),
                BubbleDigitCapsule(
                  key: const Key('test-min'),
                  value: minute,
                  max: 59,
                  english: true,
                  onChanged: (v) => setState(() => minute = v),
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('test-hour')));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '29');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(hour, 23);

      await tester.tap(find.byKey(const Key('test-min')));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '۹۵');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(minute, 59);
    });

    testWidgets('BubbleMetaballField clips cleanly inside its frame', (tester) async {
      await tester.pumpWidget(
        _wrap(
          disableAnimations: true,
          child: const SizedBox(
            width: 220,
            height: 160,
            child: BubbleMetaballField(
              borderRadius: BorderRadius.all(Radius.circular(24)),
            ),
          ),
        ),
      );
      expect(find.byType(ClipRRect), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('InteractiveBubbleSurface reacts to touch/mouse drag without blocking child taps', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _wrap(
          disableAnimations: false,
          child: SizedBox(
            width: 300,
            height: 220,
            child: InteractiveBubbleSurface(
              borderRadius: const BorderRadius.all(Radius.circular(24)),
              child: Center(
                child: ElevatedButton(
                  onPressed: () => tapped = true,
                  child: const Text('tap-me'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.dragFrom(const Offset(40, 40), const Offset(120, 60));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('tap-me'));
      await tester.pump();
      expect(tapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('alarm meta, vibration, trimmer, and delete-after-solving', () {
    test('AlarmMeta serializes sound range, vibrate, and deleteAfterFiring', () {
      const meta = AlarmMeta(
        vibrate: false,
        deleteAfterFiring: true,
        soundType: 'custom',
        soundTitle: 'song.mp3',
        soundStartMs: 12000,
        soundEndMs: 54000,
        soundDurationMs: 120000,
      );
      final restored = AlarmMeta.fromJsonString(jsonEncode(meta.toJson()));
      expect(restored.vibrate, isFalse);
      expect(restored.deleteAfterFiring, isTrue);
      expect(restored.soundType, 'custom');
      expect(restored.soundTitle, 'song.mp3');
      expect(restored.soundStartMs, 12000);
      expect(restored.soundEndMs, 54000);
      expect(restored.hasCustomTrim, isTrue);
    });

    testWidgets('real ringing alarm with deleteAfterFiring deletes ONLY after math is solved', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() async {
        await db.savePreference('profile.grade', '9');
        await db.into(db.alarms).insert(
          AlarmsCompanion.insert(
            id: 'oneshot-1',
            label: 'زنگ یکبار مصرف',
            hour: 6,
            minute: 30,
          ),
        );
        await AlarmMeta.save(
          db,
          'oneshot-1',
          const AlarmMeta(vibrate: true, deleteAfterFiring: true),
        );
      });
      pendingAlarm = 'oneshot-1';

      await tester.pumpWidget(_wrap(db: db, child: const AlarmsPage()));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Before solving, alarm MUST still exist.
      expect(find.byKey(const Key('alarm-question')), findsOneWidget);
      final before = await tester.runAsync(() => db.select(db.alarms).get());
      expect(before, hasLength(1));

      final question = tester
          .widget<Text>(find.byKey(const Key('alarm-question')))
          .data!;
      final numbers = RegExp(r'\d+')
          .allMatches(question)
          .map((m) => int.parse(m.group(0)!))
          .toList();
      final answer = question.contains('×')
          ? numbers[0] * numbers[1]
          : numbers[0] ~/ numbers[1];

      await tester.enterText(find.byKey(const Key('alarm-answer')), '$answer');
      await tester.tap(find.byKey(const Key('alarm-answer-submit')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // After solving, alarm + meta are deleted and tombstone recorded.
      final after = await tester.runAsync(() => db.select(db.alarms).get());
      expect(after, isEmpty);
      final metaAfter = await tester.runAsync(
        () => (db.select(db.appPreferences)
              ..where((p) => p.key.equals(AlarmMeta.prefKey('oneshot-1'))))
            .getSingleOrNull(),
      );
      expect(metaAfter, isNull);
      final tombstones = await tester.runAsync(
        () => (db.select(db.appPreferences)
              ..where(
                (p) => p.key.equals(CloudSyncService.tombstonePrefKey('alarms')),
              ))
            .getSingleOrNull(),
      );
      expect(tombstones?.value, contains('oneshot-1'));
      expect(calls.any((c) => c.method == 'cancelAlarm'), isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    });

    testWidgets('test challenge sets isTest=true and preserves one-shot deleteAfterFiring alarm', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() async {
        await db.savePreference('profile.grade', '9');
        await db.into(db.alarms).insert(
          AlarmsCompanion.insert(
            id: 'oneshot-test',
            label: 'تست یکبار مصرف',
            hour: 23,
            minute: 59,
          ),
        );
        await AlarmMeta.save(
          db,
          'oneshot-test',
          const AlarmMeta(vibrate: true, deleteAfterFiring: true),
        );
      });

      await tester.pumpWidget(_wrap(db: db, child: const AlarmsPage()));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.tap(find.text('آزمایش چالش'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('آزمایش چالش بیداری'), findsOneWidget);
      final challengeCall = calls.lastWhere((c) => c.method == 'startAlarmChallenge');
      expect(challengeCall.arguments['isTest'], isTrue);

      final question = tester
          .widget<Text>(find.byKey(const Key('alarm-question')))
          .data!;
      final numbers = RegExp(r'\d+')
          .allMatches(question)
          .map((m) => int.parse(m.group(0)!))
          .toList();
      final answer = question.contains('×')
          ? numbers[0] * numbers[1]
          : numbers[0] ~/ numbers[1];

      await tester.enterText(find.byKey(const Key('alarm-answer')), '$answer');
      await tester.tap(find.byKey(const Key('alarm-answer-submit')));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      // Test challenge must NOT delete the one-shot alarm!
      final after = await tester.runAsync(() => db.select(db.alarms).get());
      expect(after, hasLength(1));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    });

    testWidgets('alarm editor toggles vibrate and delete-after-firing and shows system sound picker', (tester) async {
      AlarmEditorResult? result;
      await tester.pumpWidget(
        _wrap(
          child: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                result = await showAlarmEditorSheet(
                  context: ctx,
                  alarmId: 'edit-1',
                  isNew: true,
                  initialHour: 7,
                  initialMinute: 0,
                  initialLabel: 'صبح',
                  initialLevel: 'آسان',
                  enabled: true,
                  easyOnly: true,
                  initialMeta: const AlarmMeta(),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('alarm-vibrate-switch')));
      await tester.tap(find.byKey(const Key('alarm-vibrate-switch')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('alarm-delete-after-switch')),
      );
      await tester.tap(find.byKey(const Key('alarm-delete-after-switch')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const Key('alarm-editor-save')));
      await tester.tap(find.byKey(const Key('alarm-editor-save')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.meta.vibrate, isFalse);
      expect(result!.meta.deleteAfterFiring, isTrue);
    });

    testWidgets('audio trimmer dialog exposes free RangeSlider beyond 30s', (tester) async {
      ({int startMs, int endMs})? picked;
      await tester.pumpWidget(
        _wrap(
          child: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () async {
                picked = await showAlarmAudioTrimmerDialog(
                  context: ctx,
                  alarmId: 'trim-1',
                  title: 'track.mp3',
                  durationMs: 120000,
                  initialStartMs: 10000,
                  initialEndMs: 75000,
                );
              },
              child: const Text('trim'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('trim'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('alarm-clip-range')), findsOneWidget);
      await tester.tap(find.byKey(const Key('alarm-clip-save')));
      await tester.pumpAndSettle();
      expect(picked, isNotNull);
      expect(picked!.startMs, 10000);
      expect(picked!.endMs, 75000);
    });
  });

  group('focus mode essential-only blocker UI', () {
    testWidgets('FocusModePage shows essential-only blocker card and bubble timer', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      await tester.pumpWidget(_wrap(db: db, child: const FocusModePage()));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byKey(const Key('timer-display')), findsOneWidget);
      expect(find.byType(BubbleMetaballField), findsWidgets);
      expect(find.textContaining('مسدودسازی برنامه‌های غیرضروری'), findsOneWidget);
      expect(find.text('تماس'), findsOneWidget);
      expect(find.text('پیامک'), findsOneWidget);
      expect(find.text('دوربین'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(db.close);
    });
  });
}
