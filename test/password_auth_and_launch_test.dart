// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/online/account_page.dart';
import 'package:rahyar/features/online/profile_setup_page.dart';
import 'package:rahyar/main.dart';

void main() {
  test('cloudUserProvider returns null instead of throwing when uncached network fails', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final failingBackend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.example.workers.dev'),
      db,
      (method, uri, headers, body) async {
        throw const CloudflareApiException(502, 'Gateway timeout');
      },
    );
    await db.savePreference('account.cf_token', 'stale-token');

    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        onlineBackendProvider.overrideWithValue(failingBackend),
      ],
    );
    addTearDown(container.dispose);

    final user = await container.read(cloudUserProvider.future);
    expect(user, isNull);
  });

  test('CloudflareBackend supports register, login, forgot-password, and reset-password', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final calls = <String>[];
    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.example.workers.dev'),
      db,
      (method, uri, headers, body) async {
        calls.add('$method ${uri.path}');
        if (uri.path == '/auth/register') {
          return CloudflareHttpResponse(
            201,
            jsonEncode({
              'ok': true,
              'token': 'tok-reg',
              'user': {
                'id': 'u-1',
                'email': 'ali@example.com',
                'name': 'علی',
                'profile': {},
              },
            }),
          );
        }
        if (uri.path == '/auth/login') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'token': 'tok-login',
              'user': {
                'id': 'u-1',
                'email': 'ali@example.com',
                'name': 'علی',
                'profile': {},
              },
            }),
          );
        }
        if (uri.path == '/auth/forgot-password') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({'ok': true, 'devCode': '654321'}),
          );
        }
        if (uri.path == '/auth/reset-password') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'token': 'tok-reset',
              'user': {
                'id': 'u-1',
                'email': 'ali@example.com',
                'name': 'علی',
                'profile': {},
              },
            }),
          );
        }
        return const CloudflareHttpResponse(404, '{}');
      },
    );

    final registered = await backend.registerWithPassword(
      email: 'ali@example.com',
      password: 'Password123!',
      name: 'علی',
    );
    expect(registered.id, 'u-1');
    expect(registered.email, 'ali@example.com');

    final loggedIn = await backend.loginWithPassword(
      email: 'ali@example.com',
      password: 'Password123!',
    );
    expect(loggedIn.name, 'علی');

    final forgot = await backend.requestPasswordReset('ali@example.com');
    expect(forgot.phrase, '654321');

    final reset = await backend.resetPassword(
      email: 'ali@example.com',
      code: '654321',
      newPassword: 'NewPassword456!',
    );
    expect(reset.id, 'u-1');
    expect(calls, [
      'POST /auth/register',
      'POST /auth/login',
      'POST /auth/forgot-password',
      'POST /auth/reset-password',
    ]);
  });

  testWidgets(
    'AccountPage shows separate Login/Register tabs, Forgot Password, and routes new user to ProfileSetupPage',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(() => tester.runAsync(db.close));

      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.example.workers.dev'),
        db,
        (method, uri, headers, body) async {
          if (uri.path == '/auth/register') {
            return CloudflareHttpResponse(
              201,
              jsonEncode({
                'ok': true,
                'token': 'tok-new',
                'user': {
                  'id': 'u-new',
                  'email': 'new@example.com',
                  'name': 'نگار',
                  'profile': {},
                },
              }),
            );
          }
          if (uri.path == '/auth/me') {
            return CloudflareHttpResponse(
              200,
              jsonEncode({
                'ok': true,
                'user': {
                  'id': 'u-new',
                  'email': 'new@example.com',
                  'name': 'نگار',
                  'profile': {},
                },
              }),
            );
          }
          return const CloudflareHttpResponse(404, '{}');
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(backend),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: true),
            locale: const Locale('fa'),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: SessionGate(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Starts on distinct Login tab
      expect(find.byType(AccountPage), findsOneWidget);
      expect(find.byKey(const Key('auth-tab-login')), findsOneWidget);
      expect(find.byKey(const Key('auth-tab-register')), findsOneWidget);
      expect(find.byKey(const Key('auth-forgot-link')), findsOneWidget);

      // Switch to Register tab and fill fields
      await tester.tap(find.byKey(const Key('auth-tab-register')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('auth-confirm-password')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('auth-name')), 'نگار');
      await tester.enterText(
        find.byKey(const Key('account-email')),
        'new@example.com',
      );
      await tester.enterText(
        find.byKey(const Key('auth-password')),
        'StrongPass123!',
      );
      await tester.enterText(
        find.byKey(const Key('auth-confirm-password')),
        'StrongPass123!',
      );
      await tester.pumpAndSettle();
      expect(find.text('قوی'), findsOneWidget);

      final submitBtn = find.byKey(const Key('auth-submit'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 60)),
      );
      await tester.pumpAndSettle();

      // Routed directly to ProfileSetupPage before entering AppShell
      expect(find.byType(ProfileSetupPage), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
}
