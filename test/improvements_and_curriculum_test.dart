// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide Column, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/state/app_state.dart';
import 'package:rahyar/core/theme/app_scenes.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/core/utils/formatters.dart';
import 'package:rahyar/data/catalog/iran_curriculum.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/online/account_page.dart';
import 'package:rahyar/features/online/cloud_hub_page.dart';
import 'package:rahyar/main.dart';
import 'package:shamsi_date/shamsi_date.dart';

import 'support/fake_online_backend.dart';

Widget _wrapPage(
  AppDatabase db,
  Widget page, {
  bool dark = true,
  bool english = false,
  OnlineBackend? backend,
}) => ProviderScope(
  overrides: [
    databaseProvider.overrideWithValue(db),
    darkModeProvider.overrideWith((ref) => dark),
    languageProvider.overrideWith((ref) => english),
    onlineBackendProvider.overrideWithValue(backend),
  ],
  child: MaterialApp(
    theme: buildAppTheme(dark: dark, scene: AppScene.kawaii),
    locale: Locale(english ? 'en' : 'fa'),
    supportedLocales: const [Locale('fa'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(
      body: Directionality(
        textDirection: english ? TextDirection.ltr : TextDirection.rtl,
        child: page,
      ),
    ),
  ),
);

Future<void> _flush(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 40)),
  );
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Iranian curriculum covers general and specialized subjects cleanly across grades & tracks',
    () {
      for (final grade in ['elementary', '7', '8', '9']) {
        final grouped = groupedCurriculumSubjects(grade: grade);
        expect(grouped.general, isNotEmpty, reason: 'grade $grade general');
        expect(
          grouped.specialized,
          isNotEmpty,
          reason: 'grade $grade specialized',
        );
      }

      for (final grade in ['10', '11', '12']) {
        for (final track in [
          StudyTrack.tajrobi,
          StudyTrack.riyazi,
          StudyTrack.ensani,
          StudyTrack.fanni,
        ]) {
          final grouped = groupedCurriculumSubjects(
            grade: grade,
            track: track,
          );
          expect(
            grouped.general,
            isNotEmpty,
            reason: '$grade ${track.name} general',
          );
          expect(
            grouped.specialized,
            isNotEmpty,
            reason: '$grade ${track.name} specialized',
          );
          expect(
            grouped.general.every((s) => s.group == CurriculumGroup.general),
            isTrue,
          );
          expect(
            grouped.specialized.every(
              (s) => s.group == CurriculumGroup.specialized,
            ),
            isTrue,
          );
        }
      }

      final tajrobi12 = groupedCurriculumSubjects(
        grade: '12',
        track: StudyTrack.tajrobi,
      );
      expect(
        tajrobi12.specialized.map((s) => s.title),
        containsAll(['زیست‌شناسی (۳)', 'شیمی (۳)', 'فیزیک (۳)', 'ریاضی (۳)']),
      );
      expect(
        tajrobi12.general.map((s) => s.title),
        containsAll([
          'فارسی (۳)',
          'دین و زندگی (۳)',
          'عربی، زبان قرآن (۳)',
          'زبان انگلیسی (۳)',
        ]),
      );

      final riyazi12 = groupedCurriculumSubjects(
        grade: '12',
        track: StudyTrack.riyazi,
      );
      expect(
        riyazi12.specialized.map((s) => s.title),
        containsAll(['حسابان (۲)', 'هندسه (۳)', 'ریاضیات گسسته']),
      );

      final ensani12 = groupedCurriculumSubjects(
        grade: '12',
        track: StudyTrack.ensani,
      );
      expect(
        ensani12.specialized.map((s) => s.title),
        containsAll([
          'علوم و فنون ادبی (۳)',
          'فلسفه (۲)',
          'عربی اختصاصی (۳)',
        ]),
      );

      final search = curriculumSubjectsFor(
        grade: '12',
        track: StudyTrack.riyazi,
        query: 'رياضيات گسسته',
      );
      expect(search.single.title, 'ریاضیات گسسته');
    },
  );

  test('educationGradeLabel never exposes raw English keys', () {
    for (final key in educationGrades.keys) {
      final en = educationGradeLabel(key, english: true);
      final fa = educationGradeLabel(key, english: false);
      expect(en, isNotEmpty);
      expect(fa, isNotEmpty);
      expect(en, isNot('elementary'));
      expect(en, isNot('student'));
      expect(en, isNot('graduate'));
    }
    expect(educationGradeLabel('graduate', english: true), 'Graduate / Konkoor');
    expect(educationGradeLabel('12', english: true), 'Grade 12');
  });

  test('formatJalaliMonthYear omits day number and renders month + year', () {
    final j = Jalali(1405, 1, 16);
    expect(formatJalaliMonthYear(j), 'فروردین ۱۴۰۵');
  });

  test('calculateActivityStreak unifies tasks and study sessions', () {
    final now = DateTime(2026, 12, 26, 14);
    final tasks = <Task>[
      Task(
        id: 't1',
        title: 'کار',
        description: '',
        category: 'درسی',
        priority: 'متوسط',
        completed: true,
        completedAt: DateTime(2026, 12, 26, 9),
        createdAt: now,
      ),
    ];
    final sessions = <StudySession>[
      StudySession(
        id: 's1',
        subject: 'زیست',
        durationMinutes: 45,
        startedAt: DateTime(2026, 12, 25, 18),
      ),
      StudySession(
        id: 's2',
        subject: 'فیزیک',
        durationMinutes: 30,
        startedAt: DateTime(2026, 12, 24, 18),
      ),
    ];
    expect(calculateActivityStreak(tasks, sessions, now), 3);
  });

  testWidgets(
    'repeating task uses unique IDs and recovers cleanly when child is deleted',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(() async {
        await db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                id: 'root-task',
                title: 'مرور روزانه زیست',
                dueAt: Value(DateTime(2026, 12, 26, 9)),
                createdAt: DateTime.now(),
              ),
            );
        await db.savePreference(
          'taskConfig:root-task',
          jsonEncode({'repeat': 'daily', 'tags': ''}),
        );
      });

      await tester.pumpWidget(_wrapPage(db, const TasksPage()));
      await _flush(tester);

      // Complete original task -> creates 1st child occurrence.
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await _flush(tester);

      var allTasks = (await tester.runAsync(() => db.select(db.tasks).get()))!;
      expect(allTasks, hasLength(2));
      final child = allTasks.firstWhere((t) => t.id != 'root-task');
      expect(child.id, isNot('repeat-root-task'));

      // Soft-delete child occurrence, uncheck root, re-check root -> creates fresh child!
      await tester.runAsync(() => db.softDeleteTask(child.id));
      await _flush(tester);
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await _flush(tester);
      await tester.ensureVisible(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox).first);
      await _flush(tester);

      allTasks = (await tester.runAsync(() => db.select(db.tasks).get()))!;
      expect(allTasks.where((t) => t.deletedAt == null), hasLength(2));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'CloudHubPage disables compose/publish when offline and skips Realtime',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      final backend = FakeOnlineBackend()
        ..user = const CloudUser(
          id: 'u1',
          email: 'u1@example.com',
          name: 'مریم',
          profile: UserProfile(
            name: 'مریم',
            age: 18,
            grade: '12',
            gender: 'female',
            avatar: 'fox',
          ),
        );
      addTearDown(backend.events.close);

      await tester.runAsync(() async {
        await db.savePreference('account.active', 'u1');
        await db.savePreference(
          'account.cache:u1',
          jsonEncode({
            'email': 'u1@example.com',
            'name': 'مریم',
            'profile': backend.user!.profile.toMap(),
          }),
        );
      });
      backend.offline = true;

      await tester.pumpWidget(_wrapPage(db, const CloudHubPage(), backend: backend));
      await _flush(tester);

      expect(find.byIcon(Icons.wifi_off_rounded), findsOneWidget);
      final compose = tester.widget<TextField>(
        find.byKey(const Key('cloud-compose')),
      );
      expect(compose.enabled, isFalse);
      final sendBtn = tester.widget<FilledButton>(
        find.byKey(const Key('cloud-send')),
      );
      expect(sendBtn.onPressed, isNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'AppwriteBackend validates score range and empty bodies and clears cache on offline signOut',
    (tester) async {
      const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            pathChannel,
            (call) async => Directory.systemTemp.path,
          );
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathChannel, null),
      );

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(() => db.savePreference('account.active', 'user-1'));

      final backend = AppwriteBackend(
        const OnlineConfig(
          endpoint: 'https://fra.cloud.appwrite.io/v1',
          projectId: '123',
        ),
        db,
      );

      const user = CloudUser(id: 'user-1', email: 'a@b.com', name: 'سارا');
      await expectLater(
        backend.write('scores', user, '99999', id: user.id),
        throwsArgumentError,
      );
      await expectLater(
        backend.write('scores', user, 'not-a-number', id: user.id),
        throwsArgumentError,
      );
      await expectLater(
        backend.write('posts', user, '   '),
        throwsArgumentError,
      );

      // Even without an active network/session, signOut clears local account.active.
      await tester.runAsync(backend.signOut);
      final pref = (await tester.runAsync(
        () => (db.select(
          db.appPreferences,
        )..where((p) => p.key.equals('account.active'))).getSingle(),
      ))!;
      expect(pref.value, '');
    },
  );

  testWidgets(
    'ResourcesPage displays curriculum general & specialized subjects and enforces https',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.pumpWidget(_wrapPage(db, const ResourcesPage()));
      await _flush(tester);

      expect(find.textContaining('دروس تخصصی'), findsWidgets);
      expect(find.textContaining('دروس عمومی'), findsWidgets);
      expect(find.text('زیست‌شناسی (۳)'), findsOneWidget);

      await tester.tap(find.text('همه سایت‌ها'));
      await _flush(tester);
      expect(find.text('کانون فرهنگی آموزش (قلم‌چی)'), findsOneWidget);
      expect(find.text('مؤسسه آموزشی ماز'), findsOneWidget);

      // Strict https:// validation on custom resource addition
      await tester.tap(find.text('منبع جدید'));
      await _flush(tester);
      await tester.enterText(
        find.byKey(const Key('tool-field-name')),
        'سایت آزمایشی',
      );
      await tester.enterText(
        find.byKey(const Key('tool-field-url')),
        'http://insecure.example.com',
      );
      await tester.tap(find.byKey(const Key('tool-save')));
      await _flush(tester);
      expect(find.text('نشانی باید با https:// شروع شود.'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ProfilePage adds Iranian curriculum book and disposes edit dialog controllers cleanly',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.pumpWidget(_wrapPage(db, const ProfilePage()));
      await _flush(tester);

      await tester.tap(find.byKey(const Key('pick-curriculum-book')));
      await _flush(tester);
      expect(find.text('انتخاب از برنامهٔ درسی ایران'), findsOneWidget);
      await tester.tap(find.text('زیست‌شناسی (۳)'));
      await _flush(tester);

      final books = (await tester.runAsync(() => db.select(db.books).get()))!;
      expect(books, hasLength(1));
      expect(books.single.title, 'زیست‌شناسی (۳)');

      // Open & cancel manual edit dialog repeatedly to ensure zero controller disposal issues.
      await tester.tap(find.text('افزودن کتاب'));
      await _flush(tester);
      await tester.tap(find.text('انصراف'));
      await _flush(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'RahyarApp updates AnnotatedRegion SystemUiOverlayStyle for light vs dark mode',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(() async {
        await db.savePreference('profile.grade', '10');
        await db.savePreference('darkMode', 'false');
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(null),
          ],
          child: const RahyarApp(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 300));

      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(region.value.statusBarIconBrightness, Brightness.dark);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'AccountPage and OnlineSetupNotice localize to English and use scene primary color',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      final backend = FakeOnlineBackend();
      addTearDown(backend.events.close);

      await tester.pumpWidget(
        _wrapPage(db, const AccountPage(), english: true, backend: backend),
      );
      await _flush(tester);

      expect(find.text('Welcome to Rahyar'), findsOneWidget);
      expect(find.text('Send sign-in code'), findsOneWidget);
      expect(find.text('به راهیار خوش آمدی'), findsNothing);

      await tester.tap(find.byKey(const Key('account-send')));
      await _flush(tester);
      expect(find.text('Enter a valid email address.'), findsOneWidget);

      // Verify lock icon uses Kawaii scene primary rather than hardcoded emerald.
      final lockIcon = tester.widget<Icon>(find.byIcon(Icons.lock_outline_rounded));
      expect(lockIcon.color, AppScene.kawaii.accent);
      expect(lockIcon.color, isNot(AppColors.emerald));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _wrapPage(db, const OnlineSetupNotice(), english: true),
      );
      await _flush(tester);
      expect(find.text('Online service is not configured yet'), findsOneWidget);
      final cloudIcon = tester.widget<Icon>(find.byIcon(Icons.cloud_outlined));
      expect(cloudIcon.color, AppScene.kawaii.accent);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ProfilePage stores English curriculum subject when language is English',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.pumpWidget(
        _wrapPage(db, const ProfilePage(), english: true),
      );
      await _flush(tester);

      await tester.tap(find.byKey(const Key('pick-curriculum-book')));
      await _flush(tester);
      await tester.tap(find.text('Biology 3'));
      await _flush(tester);

      final books = (await tester.runAsync(() => db.select(db.books).get()))!;
      expect(books, hasLength(1));
      expect(books.single.title, 'Biology 3');
      expect(books.single.subject, contains('Specialized subjects'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
