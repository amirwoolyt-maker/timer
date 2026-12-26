// ignore_for_file: deprecated_member_use
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/local/note_meta.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/feature_pages.dart';

Widget _testApp(AppDatabase db, Widget page) => ProviderScope(
  overrides: [databaseProvider.overrideWithValue(db)],
  child: MaterialApp(
    theme: buildAppTheme(dark: true),
    locale: const Locale('fa'),
    supportedLocales: const [Locale('fa'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(
      body: Directionality(textDirection: TextDirection.rtl, child: page),
    ),
  ),
);

void main() {
  testWidgets(
    'TasksPage renders task tags/repeat pills, filters by tag capsule, and saves via bottom sheet',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      await tester.runAsync(() async {
        await db.into(db.tasks).insert(
          TasksCompanion.insert(
            id: 't1',
            title: 'حل تمرین فیزیک',
            category: const Value('درسی'),
            createdAt: DateTime.now(),
          ),
        );
        await db.savePreference(
          'taskConfig:t1',
          jsonEncode({'repeat': 'daily', 'tags': 'امتحان, فصل۲'}),
        );
        await db.into(db.tasks).insert(
          TasksCompanion.insert(
            id: 't2',
            title: 'خرید دفترچه',
            category: const Value('شخصی'),
            createdAt: DateTime.now(),
          ),
        );
      });

      await tester.pumpWidget(_testApp(db, const TasksPage()));
      await tester.pumpAndSettle();

      expect(find.text('حل تمرین فیزیک'), findsOneWidget);
      expect(find.text('خرید دفترچه'), findsOneWidget);
      expect(find.text('#امتحان'), findsWidgets);
      expect(find.text('#فصل۲'), findsWidgets);
      expect(find.text('هر روز'), findsOneWidget);

      // Tap tag filter capsule '#امتحان'
      await tester.tap(find.text('#امتحان').first);
      await tester.pumpAndSettle();
      expect(find.text('حل تمرین فیزیک'), findsOneWidget);
      expect(find.text('خرید دفترچه'), findsNothing);

      // Tap '#امتحان' again to clear tag filter
      await tester.tap(find.text('#امتحان').first);
      await tester.pumpAndSettle();
      expect(find.text('خرید دفترچه'), findsOneWidget);

      // Create a new task with a tag via bottom sheet
      await tester.tap(find.byKey(const Key('add-task')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('task-title')),
        'مرور شیمی',
      );
      await tester.tap(find.byKey(const Key('save-task')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(find.text('مرور شیمی'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'QuestsAndHabitsPage computes daily/weekly quests and renders 7-day habit cards',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      final now = DateTime.now();
      final todayIso =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      await tester.runAsync(() async {
        for (var i = 0; i < 3; i++) {
          await db.into(db.tasks).insert(
            TasksCompanion.insert(
              id: 'qt-$i',
              title: 'کار $i',
              completed: const Value(true),
              completedAt: Value(now),
              createdAt: now,
            ),
          );
        }
        await db.into(db.studySessions).insert(
          StudySessionsCompanion.insert(
            id: 'qs-1',
            durationMinutes: 50,
            startedAt: now,
          ),
        );
        await db.savePreference(
          'tools.habits',
          jsonEncode([
            {
              'id': 'h1',
              'title': 'مرور خلاصه‌ها',
              'days': [todayIso],
            },
          ]),
        );
      });

      await tester.pumpWidget(_testApp(db, const QuestsAndHabitsPage()));
      await tester.pumpAndSettle();

      expect(find.text('پیشروی روزانه'), findsOneWidget);
      expect(find.text('تمرکز مطالعه'), findsOneWidget);
      expect(find.text('پایداری عادت'), findsOneWidget);
      expect(find.text('تکمیل شد'), findsNWidgets(3));
      expect(find.text('مرور خلاصه‌ها'), findsOneWidget);
      expect(find.text('۷ روز اخیر'), findsOneWidget);
      expect(find.byKey(const Key('add-habit')), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ProjectsPage renders color/deadline/linked task progress and saves via bottom sheet',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      final deadline = DateTime.now().add(const Duration(days: 5));
      await tester.runAsync(() async {
        await db.into(db.projects).insert(
          ProjectsCompanion.insert(
            id: 'p1',
            name: 'آمادگی المپیاد',
            description: const Value('فصل‌های پایه'),
            color: const Value('#8B5CF6'),
            deadline: Value(deadline),
          ),
        );
        await db.into(db.tasks).insert(
          TasksCompanion.insert(
            id: 'pt1',
            title: 'حل تمرین ۱',
            completed: const Value(true),
            completedAt: Value(DateTime.now()),
            createdAt: DateTime.now(),
          ),
        );
        await db.savePreference(
          'taskConfig:pt1',
          jsonEncode({'repeat': 'none', 'tags': '', 'projectId': 'p1'}),
        );
        await db.into(db.tasks).insert(
          TasksCompanion.insert(
            id: 'pt2',
            title: 'حل تمرین ۲',
            createdAt: DateTime.now(),
          ),
        );
        await db.savePreference(
          'taskConfig:pt2',
          jsonEncode({'repeat': 'none', 'tags': '', 'projectId': 'p1'}),
        );
      });

      await tester.pumpWidget(_testApp(db, const ProjectsPage()));
      await tester.pumpAndSettle();

      expect(find.text('آمادگی المپیاد'), findsOneWidget);
      expect(find.text('۱/۲ کار'), findsOneWidget);
      expect(find.textContaining('روز مانده'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add-project')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('project-name')),
        'پروژه جدید تست',
      );
      await tester.tap(find.byKey(const Key('save-project')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(find.text('پروژه جدید تست'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'NotesPage renders 2-column masonry grid, checklist progress, and bottom-sheet editor',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      await tester.runAsync(() async {
        await db.into(db.notes).insert(
          NotesCompanion.insert(
            id: 'n1',
            title: const Value('نکته اول'),
            body: 'متن یادداشت اول',
            updatedAt: DateTime.now(),
          ),
        );
        await db.savePreference(
          'note.meta:n1',
          const NoteMeta(
            colorId: 'emerald',
            tag: 'study',
            checklist: [
              NoteChecklistItem(id: 'c1', text: 'مرور', done: true),
              NoteChecklistItem(id: 'c2', text: 'تست', done: false),
            ],
          ).toJson(),
        );
        await db.into(db.notes).insert(
          NotesCompanion.insert(
            id: 'n2',
            title: const Value('نکته دوم'),
            body: 'متن یادداشت دوم',
            updatedAt: DateTime.now(),
          ),
        );
      });

      await tester.pumpWidget(_testApp(db, const NotesPage()));
      await tester.pumpAndSettle();

      expect(find.text('نکته اول'), findsOneWidget);
      expect(find.text('نکته دوم'), findsOneWidget);
      expect(find.text('۱/۲'), findsOneWidget);

      await tester.tap(find.byKey(const Key('add-note')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('note-title')),
        'عنوان یادداشت تازه',
      );
      await tester.enterText(
        find.byKey(const Key('note-body')),
        'متن یادداشت تازه',
      );
      await tester.tap(find.byKey(const Key('save-note')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      expect(find.text('عنوان یادداشت تازه'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Repeating task rollover preserves projectId and editing preserves nextTaskId',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      await tester.runAsync(() async {
        await db.into(db.projects).insert(
          ProjectsCompanion.insert(id: 'proj-1', name: 'کنکور'),
        );
        await db.into(db.tasks).insert(
          TasksCompanion.insert(
            id: 'rep-1',
            title: 'تست زنی روزانه',
            dueAt: Value(DateTime(2026, 5, 10, 9)),
            createdAt: DateTime.now(),
          ),
        );
        await db.savePreference(
          'taskConfig:rep-1',
          jsonEncode({
            'repeat': 'daily',
            'tags': 'زیست',
            'projectId': 'proj-1',
          }),
        );
      });

      await tester.pumpWidget(_testApp(db, const TasksPage()));
      await tester.pumpAndSettle();

      expect(find.text('کنکور'), findsOneWidget);
      expect(find.text('#زیست'), findsWidgets);

      // Complete repeating task -> spawns next occurrence with projectId & tags
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final allTasks = await tester.runAsync(() => db.select(db.tasks).get());
      expect(allTasks!.length, 2);
      final child = allTasks.firstWhere((t) => t.id != 'rep-1');
      final childCfg = await tester.runAsync(
        () => (db.select(
          db.appPreferences,
        )..where((p) => p.key.equals('taskConfig:${child.id}'))).getSingle(),
      );
      final childMap = jsonDecode(childCfg!.value) as Map<String, dynamic>;
      expect(childMap['projectId'], 'proj-1');
      expect(childMap['tags'], 'زیست');

      // Edit parent task -> nextTaskId must be preserved
      await tester.tap(find.text('تست زنی روزانه').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('save-task')));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final parentCfg = await tester.runAsync(
        () => (db.select(
          db.appPreferences,
        )..where((p) => p.key.equals('taskConfig:rep-1'))).getSingle(),
      );
      final parentMap = jsonDecode(parentCfg!.value) as Map<String, dynamic>;
      expect(parentMap['nextTaskId'], child.id);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'All Part A redesigned pages fit 320px width at 1.4x text scale without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      await tester.runAsync(() async {
        await db.into(db.projects).insert(
          ProjectsCompanion.insert(
            id: 'p-narrow',
            name: 'پروژه جمع‌بندی نهایی',
            deadline: Value(DateTime.now().add(const Duration(days: 3))),
          ),
        );
        await db.into(db.tasks).insert(
          TasksCompanion.insert(
            id: 't-narrow',
            title: 'مرور فرمول‌های فیزیک دهم',
            createdAt: DateTime.now(),
          ),
        );
        await db.savePreference(
          'taskConfig:t-narrow',
          jsonEncode({'repeat': 'weekly', 'tags': 'فیزیک', 'projectId': 'p-narrow'}),
        );
        await db.into(db.notes).insert(
          NotesCompanion.insert(
            id: 'n-narrow',
            title: const Value('خلاصه فصل اول'),
            body: 'نکات مهم و فرمول‌های کلیدی فصل اول برای مرور سریع',
            updatedAt: DateTime.now(),
          ),
        );
        await db.savePreference(
          'tools.habits',
          jsonEncode([
            {'id': 'h-narrow', 'title': 'مطالعه روزانه', 'days': <String>[]},
          ]),
        );
      });

      Widget scaledApp(Widget page) => MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
        child: _testApp(db, page),
      );

      for (final page in const [
        TasksPage(),
        QuestsAndHabitsPage(),
        ProjectsPage(),
        NotesPage(),
      ]) {
        await tester.pumpWidget(scaledApp(page));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${page.runtimeType}');
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
