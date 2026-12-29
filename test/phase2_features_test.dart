// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/core/widgets/icon_color_picker.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/online/profile_avatar.dart';
import 'package:rahyar/features/planner/weekly_map_page.dart';

Widget _app(AppDatabase db, Widget page) => ProviderScope(
  overrides: [
    databaseProvider.overrideWithValue(db),
    onlineBackendProvider.overrideWithValue(null),
  ],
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

Future<void> _pump(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 45)),
  );
  await tester.pumpAndSettle();
}

Future<AppDatabase> _mount(
  WidgetTester tester,
  Widget page, {
  Map<String, String> prefs = const {},
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(700, 1200);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(() async {
    await tester.runAsync(() => db.close());
  });
  await tester.runAsync(() async {
    for (final entry in prefs.entries) {
      await db.savePreference(entry.key, entry.value);
    }
  });
  await tester.pumpWidget(_app(db, page));
  await _pump(tester);
  return db;
}

Future<List<Map<String, dynamic>>> _records(
  WidgetTester tester,
  AppDatabase db,
  String key,
) async {
  final row = await tester.runAsync(
    () => (db.select(
      db.appPreferences,
    )..where((item) => item.key.equals(key))).getSingleOrNull(),
  );
  if (row == null) return [];
  return (jsonDecode(row.value) as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
}

void main() {
  test('icon and color registry has 50+ icons and 10+ color presets', () {
    expect(kAppIconRegistry.length, greaterThanOrEqualTo(50));
    expect(kAppColorPresets.length, greaterThanOrEqualTo(10));
    expect(resolveIconByKey('science'), Icons.science_rounded);
    expect(resolveIconByKey('physics'), Icons.wb_sunny_rounded);
    expect(resolveColorByHex('#EC4899'), const Color(0xFFEC4899));
  });

  testWidgets('custom quests support icon/color picker, increment, and D1 pref persistence', (
    tester,
  ) async {
    final db = await _mount(tester, const QuestsAndHabitsPage());
    final addQuestBtn = find.byKey(const Key('add-custom-quest'));
    await tester.ensureVisible(addQuestBtn);
    await tester.tap(addQuestBtn);
    await _pump(tester);

    await tester.enterText(
      find.byKey(const Key('custom-quest-title')),
      'حل ۲۰ تست فیزیک',
    );
    await tester.enterText(find.byKey(const Key('custom-quest-target')), '2');
    // Manual XP editing must be completely removed in favor of fixed rules.
    expect(find.byKey(const Key('custom-quest-xp')), findsNothing);
    expect(find.byKey(const Key('custom-quest-fixed-xp')), findsOneWidget);

    final sciIcon = find.byKey(const Key('icon-option-science'));
    await tester.ensureVisible(sciIcon);
    await tester.tap(sciIcon);
    final pinkColor = find.byKey(const Key('color-option-#EC4899'));
    await tester.ensureVisible(pinkColor);
    await tester.tap(pinkColor);

    await tester.tap(find.byKey(const Key('custom-quest-save')));
    await _pump(tester);

    var quests = await _records(tester, db, 'tools.customQuests');
    expect(quests, hasLength(1));
    expect(quests.single['title'], 'حل ۲۰ تست فیزیک');
    expect(quests.single['icon'], 'science');
    expect(quests.single['color'], '#EC4899');
    expect(quests.single.containsKey('xp'), isFalse);
    expect(quests.single['current'], 0);
    expect(quests.single['completed'], isFalse);

    final id = quests.single['id'] as String;
    final incBtn = find.byKey(Key('custom-quest-inc-$id'));
    await tester.ensureVisible(incBtn);
    await tester.tap(incBtn);
    await _pump(tester);

    quests = await _records(tester, db, 'tools.customQuests');
    expect(quests.single['current'], 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('daily habits save chosen icon and color while preserving test keys', (
    tester,
  ) async {
    final db = await _mount(tester, const DashboardPage());
    final add = find.byKey(const Key('add-habit'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await _pump(tester);

    await tester.enterText(
      find.byKey(const Key('tool-field-title')),
      'نوشیدن آب کافی',
    );
    final waterIcon = find.byKey(const Key('icon-option-water'));
    await tester.ensureVisible(waterIcon);
    await tester.tap(waterIcon);
    final cyanColor = find.byKey(const Key('color-option-#06B6D4'));
    await tester.ensureVisible(cyanColor);
    await tester.tap(cyanColor);

    await tester.tap(find.byKey(const Key('tool-save')));
    await _pump(tester);

    final habits = await _records(tester, db, 'tools.habits');
    expect(habits, hasLength(1));
    expect(habits.single['title'], 'نوشیدن آب کافی');
    expect(habits.single['icon'], 'water');
    expect(habits.single['color'], '#06B6D4');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('WeeklyMapPage saves recurring slots and JalaliCalendarPage shows them with exceptions', (
    tester,
  ) async {
    final db = await _mount(tester, const WeeklyMapPage());
    expect(find.textContaining('شنبه'), findsWidgets);

    await tester.tap(find.byKey(const Key('add-weekly-slot')));
    await _pump(tester);

    await tester.enterText(
      find.byKey(const Key('weekly-slot-title')),
      'ریاضی گسسته',
    );
    await tester.tap(find.byKey(const Key('weekly-slot-save')));
    await _pump(tester);

    final slots = await _records(tester, db, 'weekly.slots');
    expect(slots, hasLength(1));
    expect(slots.single['title'], 'ریاضی گسسته');
    expect(slots.single['repeatWeekly'], isTrue);

    // Toggle day exception on first day row
    final exIcons = find.byIcon(Icons.event_available_outlined);
    await tester.ensureVisible(exIcons.first);
    await tester.tap(exIcons.first);
    await _pump(tester);
    await tester.tap(find.byKey(const Key('exception-save-btn')));
    await _pump(tester);

    final exceptions = await _records(tester, db, 'weekly.exceptions');
    expect(exceptions, hasLength(1));

    // Verify JalaliCalendarPage shows weekly map link and today's slot
    await tester.pumpWidget(_app(db, const JalaliCalendarPage()));
    await _pump(tester);
    expect(find.byKey(const Key('calendar-open-weekly-map')), findsOneWidget);
    expect(find.textContaining('ریاضی گسسته'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('ProjectsPage supports templates, detail sheet, status, and milestones', (
    tester,
  ) async {
    final db = await _mount(tester, const ProjectsPage());
    await tester.tap(find.byKey(const Key('add-project')));
    await _pump(tester);

    await tester.tap(find.byKey(const Key('project-template-exam')));
    await _pump(tester);
    await tester.tap(find.byKey(const Key('save-project')));
    await _pump(tester);

    final projects = await tester.runAsync(() => db.select(db.projects).get());
    expect(projects, hasLength(1));
    expect(projects!.single.name, 'جمع‌بندی آزمون');

    // Tap project card to open detail sheet
    await tester.tap(find.text('جمع‌بندی آزمون').first);
    await _pump(tester);

    expect(find.byKey(const Key('project-status-in_progress')), findsOneWidget);
    await tester.tap(find.byKey(const Key('project-status-in_progress')));
    await _pump(tester);

    await tester.enterText(
      find.byKey(const Key('project-milestone-input')),
      'رفع اشکال نهایی',
    );
    await tester.tap(find.byKey(const Key('project-milestone-add')));
    await _pump(tester);

    expect(find.text('رفع اشکال نهایی'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('DashboardPage renders user ProfileAvatar, name, and XP progress hero card', (
    tester,
  ) async {
    await _mount(
      tester,
      const DashboardPage(),
      prefs: {
        'profile.name': 'سارا محمدی',
        'profile.grade': 'دوازدهم',
        'profile.subject': 'تجربی',
      },
    );

    expect(find.byKey(const Key('dashboard-profile-hero')), findsOneWidget);
    expect(find.byType(ProfileAvatar), findsOneWidget);
    expect(find.text('سارا محمدی'), findsOneWidget);
    expect(find.textContaining('دوازدهم'), findsOneWidget);
    expect(find.textContaining('سطح'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
