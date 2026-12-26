// ignore_for_file: deprecated_member_use
import 'package:drift/drift.dart' hide Column, isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/state/app_state.dart';
import 'package:rahyar/core/theme/app_scenes.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/appearance/appearance_page.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/online/cloud_hub_page.dart';
import 'package:rahyar/features/online/profile_setup_page.dart';
import 'package:rahyar/main.dart';
import 'support/fake_online_backend.dart';

Future<void> _pumpData(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 50)),
  );
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  testWidgets('all 14 Dark and Light theme assets load as valid WebP files', (
    tester,
  ) async {
    for (final scene in AppScene.values) {
      for (final dark in [true, false]) {
        final path = scene.assetPath(dark);
        final data = await tester.runAsync(() => rootBundle.load(path));
        expect(data, isNotNull, reason: path);
        expect(data!.lengthInBytes, greaterThan(1000), reason: path);
        final bytes = data.buffer.asUint8List();
        // RIFF....WEBP header
        expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF', reason: path);
        expect(
          String.fromCharCodes(bytes.sublist(8, 12)),
          'WEBP',
          reason: path,
        );
      }
    }
  });

  test('buildSystemOverlayStyle sets transparent edge-to-edge system bars', () {
    final darkStyle = buildSystemOverlayStyle(dark: true);
    expect(darkStyle.statusBarColor, Colors.transparent);
    expect(darkStyle.systemNavigationBarColor, Colors.transparent);
    expect(darkStyle.systemNavigationBarDividerColor, Colors.transparent);
    expect(darkStyle.systemNavigationBarContrastEnforced, isFalse);
    expect(darkStyle.statusBarIconBrightness, Brightness.light);
    expect(darkStyle.systemNavigationBarIconBrightness, Brightness.light);

    final lightStyle = buildSystemOverlayStyle(dark: false);
    expect(lightStyle.statusBarColor, Colors.transparent);
    expect(lightStyle.systemNavigationBarColor, Colors.transparent);
    expect(lightStyle.systemNavigationBarContrastEnforced, isFalse);
    expect(lightStyle.statusBarIconBrightness, Brightness.dark);
    expect(lightStyle.systemNavigationBarIconBrightness, Brightness.dark);
  });

  testWidgets('SettingsPage switches dark/light mode and Persian/English', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: Consumer(
          builder: (context, ref, _) {
            final dark = ref.watch(darkModeProvider);
            final scene = ref.watch(appSceneProvider);
            final english = ref.watch(languageProvider);
            return MaterialApp(
              theme: buildAppTheme(dark: dark, scene: scene),
              locale: Locale(english ? 'en' : 'fa'),
              supportedLocales: const [Locale('fa'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (context, child) => Directionality(
                textDirection: english ? TextDirection.ltr : TextDirection.rtl,
                child: child!,
              ),
              home: const SettingsPage(),
            );
          },
        ),
      ),
    );
    await _pumpData(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SettingsPage)),
    );
    expect(container.read(darkModeProvider), isTrue);
    expect(container.read(languageProvider), isFalse);

    await tester.tap(find.byKey(const Key('settings-light')));
    await _pumpData(tester);
    expect(container.read(darkModeProvider), isFalse);

    await tester.tap(find.byKey(const Key('settings-lang-en')));
    await _pumpData(tester);
    expect(container.read(languageProvider), isTrue);
    expect(find.text('Settings'), findsOneWidget);

    final prefs = (await tester.runAsync(
      () => db.select(db.appPreferences).get(),
    ))!;
    expect(prefs.singleWhere((p) => p.key == 'darkMode').value, 'false');
    expect(prefs.singleWhere((p) => p.key == 'languageEn').value, 'true');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('AccountLanding and ProfileSetupPage expose gear settings button', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase(NativeDatabase.memory());
    final backend = FakeOnlineBackend();
    addTearDown(() async {
      await backend.events.close();
      await tester.runAsync(db.close);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          onlineBackendProvider.overrideWithValue(backend),
        ],
        child: const RahyarApp(),
      ),
    );
    await _pumpData(tester);

    expect(find.byType(AccountLanding), findsOneWidget);
    expect(find.byKey(const Key('open-settings')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-settings')));
    await _pumpData(tester);
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await _pumpData(tester);

    backend.user = const CloudUser(
      id: 'setup-user',
      email: 'setup@example.com',
      name: '',
    );
    ProviderScope.containerOf(
      tester.element(find.byType(AccountLanding)),
    ).invalidate(cloudUserProvider);
    await _pumpData(tester);
    await _pumpData(tester);
    expect(find.byType(ProfileSetupPage), findsOneWidget);
    expect(find.byKey(const Key('open-settings')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('UniversityDirectoryPage virtualizes and scrolls to rank 100', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: buildAppTheme(dark: false),
          locale: const Locale('fa'),
          supportedLocales: const [Locale('fa'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: UniversityDirectoryPage(),
            ),
          ),
        ),
      ),
    );
    await _pumpData(tester);

    await tester.scrollUntilVisible(
      find.text('دانشگاه آزاد اسلامی واحد لاهیجان'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('دانشگاه آزاد اسلامی واحد لاهیجان'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
    'TasksPage CTA stays above 48dp bottom nav inset and hides when keyboard is open',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      Widget buildWithMedia({double bottomPadding = 0}) => ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 800),
              padding: EdgeInsets.only(bottom: bottomPadding),
            ),
            child: const Scaffold(
              body: Directionality(
                textDirection: TextDirection.rtl,
                child: TasksPage(),
              ),
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildWithMedia(bottomPadding: 48));
      await _pumpData(tester);
      final ctaFinder = find.byKey(const Key('add-task'));
      expect(ctaFinder.hitTestable(), findsOneWidget);
      final rect = tester.getRect(ctaFinder);
      expect(rect.bottom, lessThanOrEqualTo(800 - 48));

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpWidget(buildWithMedia(bottomPadding: 48));
      await _pumpData(tester);
      expect(ctaFinder, findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'SelectableText in CommunityPage and CloudHubPage does not hijack vertical scroll',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(() async {
        for (var i = 0; i < 8; i++) {
          await db
              .into(db.socialPosts)
              .insert(
                SocialPostsCompanion.insert(
                  id: 'post-$i',
                  author: 'کاربر $i',
                  body: 'متن طولانی شماره $i برای آزمایش اسکرول بدون تداخل.',
                  createdAt: DateTime(2026, 12, 26, 10, i),
                ),
              );
        }
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(null),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: true),
            home: const Scaffold(
              body: Directionality(
                textDirection: TextDirection.rtl,
                child: CommunityPage(),
              ),
            ),
          ),
        ),
      );
      await _pumpData(tester);

      final firstText = find.byType(SelectableText).first;
      await tester.ensureVisible(firstText);
      final scrollable = find.byType(Scrollable).first;
      final before = tester.state<ScrollableState>(scrollable).position.pixels;
      await tester.drag(firstText, const Offset(0, -300));
      await tester.pumpAndSettle();
      final after = tester.state<ScrollableState>(scrollable).position.pixels;
      expect(after, greaterThan(before));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();

      final backend = FakeOnlineBackend()
        ..user = const CloudUser(
          id: 'u1',
          email: 'u1@example.com',
          name: 'همراه',
        )
        ..entries['posts'] = [
          for (var i = 0; i < 6; i++)
            CloudEntry(
              id: 'c-$i',
              ownerId: 'u1',
              name: 'همراه',
              body: 'پست ابری $i برای بررسی اسکرول عمودی',
              parentId: '',
              createdAt: DateTime(2026, 12, 26, 10, i),
            ),
        ];
      addTearDown(backend.events.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(backend),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: false),
            home: const Scaffold(
              body: Directionality(
                textDirection: TextDirection.rtl,
                child: CloudHubPage(),
              ),
            ),
          ),
        ),
      );
      await _pumpData(tester);

      final cloudText = find.byType(SelectableText).first;
      await tester.ensureVisible(cloudText);
      final cloudScroll = find.byType(Scrollable).first;
      final cloudBefore = tester
          .state<ScrollableState>(cloudScroll)
          .position
          .pixels;
      await tester.drag(cloudText, const Offset(0, -280));
      await tester.pumpAndSettle();
      final cloudAfter = tester
          .state<ScrollableState>(cloudScroll)
          .position
          .pixels;
      expect(cloudAfter, greaterThan(cloudBefore));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Persian 1.4x text scale on 360x800 phone renders all tabs and tools without overflow',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(() async {
        await db.savePreference('profile.grade', '12');
        await db.savePreference('darkMode', 'false');
        await db.savePreference('appearance.scene', 'anime');
        await db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                id: 'trash-task-1',
                title:
                    'یک کار بسیار طولانی برای بررسی عدم همپوشانی دکمه‌ها در سطل زباله',
                deletedAt: Value(DateTime.now()),
                createdAt: DateTime.now(),
              ),
            );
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
      await _pumpData(tester);

      // Verify Tasks CTA is still hit-testable above nav bar at 1.4x scale.
      final nav = tester.getRect(find.byType(AppNavigation));
      final addTask = tester.getRect(find.byKey(const Key('add-task')));
      expect(addTask.bottom, lessThanOrEqualTo(nav.top));
      expect(find.byKey(const Key('add-task')).hitTestable(), findsOneWidget);

      expect(tester.takeException(), isNull, reason: 'initial tasks tab');
      for (final label in ['تمرکز', 'یادداشت', 'همراهان', 'بیشتر']) {
        await tester.tap(
          find.descendant(
            of: find.byType(AppNavigation),
            matching: find.byTooltip(label),
          ),
        );
        await _pumpData(tester);
        expect(tester.takeException(), isNull, reason: label);
      }

      // Open TrashPage and verify _TrashTile renders long title cleanly.
      final trashCard = find.text('سطل زباله');
      await tester.ensureVisible(trashCard);
      await tester.tap(trashCard);
      await _pumpData(tester);
      expect(find.byType(TrashPage), findsOneWidget);
      expect(find.text('بازیابی'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'trash');

      // Open SettingsPage at 1.4x Persian scale.
      await tester.tap(find.byKey(const Key('open-settings')));
      await _pumpData(tester);
      expect(find.byType(SettingsPage), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'settings');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'AppShell pins TasksPage CTA above AppNavigation with 48dp bottom inset and hides nav when keyboard opens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      addTearDown(tester.view.resetPadding);
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(() => db.savePreference('profile.grade', '12'));

      tester.view.padding = const FakeViewPadding(bottom: 48);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(null),
          ],
          child: const RahyarApp(),
        ),
      );
      await _pumpData(tester);

      // Even with 0 tasks, PageFrame fills height and CTA is pinned near bottom above AppNavigation.
      final navRect = tester.getRect(find.byType(AppNavigation));
      final addRect = tester.getRect(find.byKey(const Key('add-task')));
      expect(navRect.bottom, lessThanOrEqualTo(800 - 48));
      expect(addRect.bottom, lessThanOrEqualTo(navRect.top));
      expect(addRect.top, greaterThan(560));
      expect(find.byKey(const Key('add-task')).hitTestable(), findsOneWidget);

      // Navigate to LocalChatPage inside AppShell and open keyboard.
      await tester.tap(
        find.descendant(
          of: find.byType(AppNavigation),
          matching: find.byTooltip('بیشتر'),
        ),
      );
      await _pumpData(tester);
      final chatCard = find.text('تالار گفت‌وگو');
      await tester.ensureVisible(chatCard);
      await tester.tap(chatCard);
      await _pumpData(tester);
      expect(find.byType(LocalChatPage), findsOneWidget);
      expect(find.byType(AppNavigation), findsOneWidget);

      // Opening IME keyboard hides AppNavigation and keeps LocalChatPage compose bar overflow-free.
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(AppNavigation), findsNothing);
      expect(find.text('ذخیره پیام').hitTestable(), findsOneWidget);

      // Close keyboard and restore nav.
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(AppNavigation), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'StudyTimerPage 3-segment capsule and CommunityPage fit 320px width at 1.5x text scale',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));
      await tester.runAsync(() async {
        await db.savePreference('profile.grade', '12');
        await db.savePreference('languageEn', 'true');
        await db
            .into(db.socialPosts)
            .insert(
              SocialPostsCompanion.insert(
                id: 'p-narrow',
                author: 'Student',
                body: 'Testing narrow layout with likes and replies.',
                createdAt: DateTime(2026, 12, 26),
              ),
            );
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
      await _pumpData(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(AppNavigation),
          matching: find.byTooltip('Focus'),
        ),
      );
      await _pumpData(tester);
      expect(find.byType(StudyTimerPage), findsOneWidget);
      expect(find.text('Pomodoro'), findsOneWidget);
      expect(find.text('Stopwatch'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'timer 320px 1.5x');

      await tester.tap(
        find.descendant(
          of: find.byType(AppNavigation),
          matching: find.byTooltip('Community'),
        ),
      );
      await _pumpData(tester);
      expect(find.byType(CommunityPage), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'community 320px 1.5x');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
