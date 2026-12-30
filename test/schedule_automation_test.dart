// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/data/konkoor_db/konkoor_db.dart';
import 'package:rahyar/features/planner/schedule_automation_sheets.dart';
import 'package:rahyar/features/planner/schedule_rule_engine.dart';
import 'package:shamsi_date/shamsi_date.dart';

class _RootZoneRepo extends KonkoorPlannerRepository {
  _RootZoneRepo(super.database);

  Future<T> _io<T>(Future<T> Function() action) => Zone.root.run(action);

  @override
  Future<void> upsertSchedules(Iterable<DailySchedule> schedules) =>
      _io(() => super.upsertSchedules(schedules));

  @override
  Future<void> replaceAllSchedules(Iterable<DailySchedule> schedules) =>
      _io(() => super.replaceAllSchedules(schedules));
}

void main() {
  group('schedule_rule_engine date & weekday parsing', () {
    test('parses Jalali and Gregorian dates including Persian digits', () {
      final jalali = parseFlexibleDate('۱۴۰۵/۰۸/۰۵');
      expect(jalali, isNotNull);
      final jRound = Jalali.fromDateTime(jalali!);
      expect(jRound.year, 1405);
      expect(jRound.month, 8);
      expect(jRound.day, 5);

      final dash = parseFlexibleDate('1405-8-5');
      expect(dash, jalali);

      final greg = parseFlexibleDate('2026-10-27');
      expect(greg, DateTime(2026, 10, 27));
      expect(parseFlexibleDate('2026-10-27T08:00:00Z'), DateTime(2026, 10, 27));
    });

    test('rejects impossible calendar dates', () {
      expect(parseFlexibleDate('1405/07/31'), isNull); // Mehr has 30 days
      expect(parseFlexibleDate('1405/12/30'), isNull); // 1405 is non-leap
      expect(parseFlexibleDate('2026-02-30'), isNull);
      expect(parseFlexibleDate('not-a-date'), isNull);
      expect(parseFlexibleDate(''), isNull);
    });

    test('parses Persian/English weekdays and presets', () {
      expect(parseFlexibleWeekdays([0, 2, 4]), [0, 2, 4]);
      expect(parseFlexibleWeekdays(['شنبه', 'چهارشنبه', 'جمعه']), [0, 4, 6]);
      expect(parseFlexibleWeekdays(['سه شنبه', 'پنج شنبه']), [3, 5]);
      expect(parseFlexibleWeekdays('زوج'), [0, 2, 4]);
      expect(parseFlexibleWeekdays('فرد'), [1, 3, 5]);
      expect(parseFlexibleWeekdays(['sat', 'wed']), [0, 4]);
      expect(parseFlexibleWeekdays('همه'), [0, 1, 2, 3, 4, 5, 6]);
    });
  });

  group('recurring rules & Hive persistence', () {
    late Directory tempDir;
    late KonkoorDatabase db;
    late KonkoorPlannerRepository repo;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('rahyar_rules_test_');
      db = await KonkoorDatabase.openAtPath(tempDir.path);
      repo = KonkoorPlannerRepository(db);
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('expands daily Farsi class until 5 Aban skipping 1-week exception', () {
      final start = parseFlexibleDate('1405/07/15')!;
      final end = parseFlexibleDate('1405/08/05')!; // 21 days inclusive (16..30 Mehr = 15 days + 5 Aban = 21)
      final exFrom = parseFlexibleDate('1405/07/18')!;
      final exTo = parseFlexibleDate('1405/07/24')!; // 7 days skipped

      final rule = RecurringScheduleRule(
        id: 'farsi-class',
        title: 'کلاس فارسی',
        startMinutes: 16 * 60,
        endMinutes: 17 * 60 + 30,
        startDate: start,
        endDate: end,
        weekdays: const [0, 1, 2, 3, 4, 5, 6],
        iconKey: 'literature',
        colorHex: '#EC4899',
        exceptions: [
          ScheduleExceptionEntry(
            from: exFrom,
            to: exTo,
            reason: 'این هفته تعطیل است',
          ),
        ],
      );

      final preview = expandRecurringRules([rule]);
      expect(preview.errors, isEmpty);
      expect(preview.skippedDates, hasLength(7));
      expect(preview.generatedCount, rule.spanDays - 7);

      // Verify none of the exception dates got a block.
      for (var i = 0; i < 7; i++) {
        final iso = DailySchedule.formatDateIso(exFrom.add(Duration(days: i)));
        expect(preview.blocksByDate.containsKey(iso), isFalse);
      }
    });

    test('rejects spans over 366 days and invalid time ranges', () {
      final badSpan = RecurringScheduleRule(
        id: 'bad',
        title: 'تست',
        startMinutes: 8 * 60,
        endMinutes: 10 * 60,
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2028, 1, 1),
      );
      expect(expandRecurringRules([badSpan]).errors, isNotEmpty);

      final badTime = RecurringScheduleRule(
        id: 'bad-t',
        title: 'تست',
        startMinutes: 12 * 60,
        endMinutes: 10 * 60,
        startDate: DateTime(2026, 1, 1),
        endDate: DateTime(2026, 1, 2),
      );
      expect(expandRecurringRules([badTime]).errors, isNotEmpty);
    });

    test('applying twice is idempotent and keeps repeatWeekly false', () async {
      final start = parseFlexibleDate('1405/10/01')!;
      final end = parseFlexibleDate('1405/10/07')!;
      final rule = RecurringScheduleRule(
        id: 'phys',
        title: 'فیزیک',
        startMinutes: 18 * 60,
        endMinutes: 20 * 60,
        startDate: start,
        endDate: end,
        weekdays: const [0, 2, 4],
      );
      final expanded = expandRecurringRules([rule]);
      final first = await applyExpandedRulesToRepo(repo: repo, preview: expanded);
      final second = await applyExpandedRulesToRepo(repo: repo, preview: expanded);
      expect(first.writtenBlocks, greaterThan(0));
      expect(second.writtenBlocks, 0); // zero duplicates!
      for (final s in repo.getAllSchedules()) {
        expect(s.repeatWeekly, isFalse);
      }
    });

    test('parses AI JSON with markdown fences, rules, exceptions, and holidays', () async {
      const raw = '''
حتماً! این برنامه آماده ورود به راهیار است:
```json
{
  "rules": [
    {
      "id": "farsi",
      "title": "کلاس فارسی",
      "startTime": "16:00",
      "endTime": "17:30",
      "startDate": "1405/10/01",
      "endDate": "1405/10/14",
      "weekdays": ["همه"],
      "iconKey": "literature",
      "colorHex": "#EC4899",
      "exceptions": [
        { "from": "1405/10/03", "to": "1405/10/05", "reason": "تعطیل" }
      ]
    }
  ],
  "holidays": [
    { "date": "1405/10/10", "reason": "استراحت" }
  ]
}
```
موفق باشی!
''';
      final plan = parseAiScheduleJson(raw);
      expect(plan.hasErrors, isFalse);
      expect(plan.isNativeBackup, isFalse);
      expect(plan.rules, hasLength(1));
      expect(plan.holidays, hasLength(1));
      // 14 days - 3 exception days - 1 global holiday = 10 generated blocks
      expect(plan.expansion.generatedCount, 10);

      final applied = await applyExpandedRulesToRepo(
        repo: repo,
        preview: plan.expansion,
        fullDayHolidays: plan.holidays,
      );
      expect(applied.writtenBlocks, 10);
      expect(applied.holidaysApplied, 1);

      final holidayIso = DailySchedule.formatDateIso(parseFlexibleDate('1405/10/10')!);
      expect(repo.getSchedule(holidayIso)?.isHoliday, isTrue);
      expect(repo.getSchedule(holidayIso)?.exceptionReason, 'استراحت');
    });

    test('parses native exportJson backup format', () async {
      final date = parseFlexibleDate('1405/10/02')!;
      await repo.upsertSchedule(
        DailySchedule(
          id: DailySchedule.formatDateIso(date),
          date: date,
          blocks: [
            StudyBlock(
              id: 'b1',
              subjectTitle: 'زیست',
              startMinutes: 8 * 60,
              endMinutes: 10 * 60,
            ),
          ],
        ),
      );
      final jsonStr = jsonEncode(repo.exportJson());
      final plan = parseAiScheduleJson(jsonStr);
      expect(plan.hasErrors, isFalse);
      expect(plan.isNativeBackup, isTrue);
      expect(plan.nativeSchedulesCount, 1);
    });

    test('buildScheduleAiPrompt includes exact Jalali & Gregorian dates and columns', () {
      final prompt = buildScheduleAiPrompt(
        today: DateTime(2026, 12, 30),
        columns: const [
          ScheduleColumn(id: 'my_col', title: 'آزمون هفتگی', type: ScheduleColumnType.custom),
        ],
      );
      expect(prompt, contains('1405/10/09'));
      expect(prompt, contains('2026-12-30'));
      expect(prompt, contains('my_col'));
      expect(prompt, contains('"rules"'));
      expect(prompt, contains('"exceptions"'));
    });
  });

  group('Sheets widget tests (narrow screens)', () {
    testWidgets('showRecurringRuleSheet and showAiScheduleImportSheet fit 320px 1.5x', (
      tester,
    ) async {
      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('rahyar_sheet_test_'),
      );
      final db = await tester.runAsync(
        () => KonkoorDatabase.openAtPath(tempDir!.path),
      );
      final repo = _RootZoneRepo(db!);
      addTearDown(() async {
        await tester.runAsync(() async {
          await db.close();
          if (await tempDir!.exists()) {
            await tempDir.delete(recursive: true);
          }
        });
      });

      tester.view.physicalSize = const Size(320, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              copiedText = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
              child: Scaffold(
                body: Builder(
                  builder: (ctx) => Column(
                    children: [
                      TextButton(
                        key: const Key('open-r'),
                        onPressed: () => showRecurringRuleSheet(
                          ctx,
                          repo: repo,
                          english: false,
                          columns: DailySchedule.defaultKonkoorColumns,
                          initialDate: DateTime(2026, 12, 30),
                        ),
                        child: const Text('r'),
                      ),
                      TextButton(
                        key: const Key('open-ai'),
                        onPressed: () => showAiScheduleImportSheet(
                          ctx,
                          repo: repo,
                          english: false,
                          columns: DailySchedule.defaultKonkoorColumns,
                          today: DateTime(2026, 12, 30),
                        ),
                        child: const Text('ai'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open-r')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('recurring-rule-sheet')), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.byKey(const Key('recurring-rule-sheet')))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open-ai')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-import-sheet')), findsOneWidget);
      await tester.tap(find.byKey(const Key('ai-copy-prompt')));
      await tester.pumpAndSettle();
      expect(copiedText, contains('راهیار'));
      expect(copiedText, contains('1405/10/09'));

      // Paste valid AI rule JSON, preview, and apply into Hive!
      const sampleJson = '''
```json
{
  "rules": [
    {
      "id": "demo-farsi",
      "title": "کلاس فارسی",
      "startTime": "16:00",
      "endTime": "17:30",
      "startDate": "1405/10/09",
      "endDate": "1405/10/15",
      "weekdays": [0, 1, 2, 3, 4, 5, 6],
      "exceptions": [
        { "date": "1405/10/11", "reason": "تعطیل" }
      ]
    }
  ]
}
```
''';
      await tester.enterText(find.byKey(const Key('ai-json-input')), sampleJson);
      await tester.ensureVisible(find.byKey(const Key('ai-validate-btn')));
      await tester.tap(find.byKey(const Key('ai-validate-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai-preview-card')), findsOneWidget);
      expect(find.textContaining('۶ بازه'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('ai-apply-btn')));
      await tester.tap(find.byKey(const Key('ai-apply-btn')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 120)),
      );
      await tester.pumpAndSettle();

      expect(repo.getAllSchedules(), hasLength(6));
      expect(tester.takeException(), isNull);
    });
  });
}
