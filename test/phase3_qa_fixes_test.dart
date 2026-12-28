// ignore_for_file: deprecated_member_use
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/planner/weekly_map_page.dart';

Widget _wrapApp(Widget home, AppDatabase db, {bool english = true}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(db),
      onlineBackendProvider.overrideWithValue(null),
    ],
    child: MaterialApp(
      theme: buildAppTheme(dark: false),
      locale: Locale(english ? 'en' : 'fa'),
      supportedLocales: const [Locale('en'), Locale('fa')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(body: home),
    ),
  );
}

void main() {
  group('M-2: onlineError preserves useful server details', () {
    test('preserves 403 remainingDays in English and Persian', () {
      const err = CloudflareApiException(
        403,
        'Name change locked (remainingDays: 12)',
      );
      final en = onlineError(err, english: true);
      final fa = onlineError(err, english: false);
      expect(en, contains('12'));
      expect(en, contains('Name change locked'));
      expect(fa, contains('12'));
      expect(fa, contains('Name change locked'));
    });

    test('parses structured remainingDays from Worker JSON response (not lock period 30)', () async {
      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://example.workers.dev'),
        null,
        (method, uri, headers, body) async =>
            const CloudflareHttpResponse(
              403,
              '{"error":"Profile locked fields can only be updated once every 30 days","remainingDays":25}',
            ),
      );
      addTearDown(backend.close);
      CloudflareApiException? caught;
      try {
        await backend.requestJson('PATCH', '/auth/profile', body: {'name': 'X'});
      } on CloudflareApiException catch (e) {
        caught = e;
      }
      expect(caught, isNotNull);
      expect(caught!.remainingDays, 25);
      final en = onlineError(caught, english: true);
      final fa = onlineError(caught, english: false);
      expect(en, contains('25 days remaining'));
      expect(en, isNot(contains('30 days remaining')));
      expect(fa, contains('25 روز باقی مانده'));
      expect(fa, isNot(contains('30 روز باقی مانده')));
    });

    test('does not mis-parse generic "once every 30 days" as remainingDays', () {
      const err = CloudflareApiException(
        403,
        'Profile locked fields can only be updated once every 30 days',
      );
      final en = onlineError(err, english: true);
      expect(en, isNot(contains('30 days remaining')));
      expect(en, contains('once every 30 days'));
    });

    test('preserves 400 validation messages', () {
      const err = CloudflareApiException(
        400,
        'Email format is invalid',
      );
      final en = onlineError(err, english: true);
      final fa = onlineError(err, english: false);
      expect(en, contains('Email format is invalid'));
      expect(fa, contains('Email format is invalid'));
    });

    test('keeps generic message for bare HTTP 400/403', () {
      expect(
        onlineError(const CloudflareApiException(400, 'HTTP 400'), english: true),
        'The entered value is not valid.',
      );
      expect(
        onlineError(const CloudflareApiException(403, 'HTTP 403'), english: true),
        'Not enough permissions; check your sign-in and account rules.',
      );
    });
  });

  testWidgets('M-1: FocusModePage back button pauses timer and pops route', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          onlineBackendProvider.overrideWithValue(null),
        ],
        child: MaterialApp(
          theme: buildAppTheme(dark: false),
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('fa')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  ref.watch(studyTimerProvider);
                  return FilledButton(
                    key: const Key('open-focus'),
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const FocusModePage(),
                        ),
                      );
                    },
                    child: const Text('Open Focus'),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 350));

    await tester.tap(find.byKey(const Key('open-focus')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(FocusModePage), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(FocusModePage)),
    );
    await tester.runAsync(
      () => container.read(studyTimerProvider.notifier).start(),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(container.read(studyTimerProvider).running, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('آیا مطمئنی؟'), findsOneWidget);

    await tester.tap(find.text('خروج'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(container.read(studyTimerProvider).running, isFalse);
    expect(find.byType(FocusModePage), findsNothing);
    expect(find.byKey(const Key('open-focus')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('H-1: WeeklyMapPage dismissing editor sheet does not throw', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await tester.runAsync(() => db.close());
    });

    await tester.pumpWidget(_wrapApp(const WeeklyMapPage(), db, english: false));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 45)),
    );
    await tester.pumpAndSettle();

    final addBtn = find.byKey(const Key('add-weekly-slot'));
    expect(addBtn, findsOneWidget);
    await tester.tap(addBtn);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 45)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('weekly-slot-title')), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 45)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('weekly-slot-title')), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('M-6: PlaceRemindersPage renders and cancels add cleanly', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(700, 1200);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await tester.runAsync(() => db.close());
    });

    await tester.pumpWidget(
      _wrapApp(const PlaceRemindersPage(), db, english: false),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 45)),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.add_location_alt_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.add_location_alt_outlined));
    await tester.pumpAndSettle();

    // Cancel the add dialog without GPS access.
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
