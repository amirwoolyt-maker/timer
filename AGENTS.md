# Release policy

- Keep the app at version `1.0.0+1` until the user explicitly requests a new version.
- Do not increment the version or create a higher release tag without that request.
- Never commit Android signing keys, passwords, or `android/key.properties`.

# Build and publishing policy

- Build release APKs and web release packages on GitHub Actions, not on the user's PC, unless the user explicitly asks for a local build.
- Local source edits, analysis, and tests are allowed; a missing local Android SDK is not a blocker for an Actions release.
- A commit on `main` containing `[release]` requests the existing release workflow to build and publish the version from `pubspec.yaml` after checks pass.
- When the user asks to push themselves, prepare the commit and leave GitHub Desktop at `Push origin`; do not push it for them.


# Android & Dependency Guardrails

- Use standalone pure-Dart `hive_ce` + `path_provider`; do NOT add `hive_ce_flutter` (it pulls native C build hooks).
- Keep `flutter_local_notifications` on `^22.3.3` while `compileSdk = 36` and `android.builtInKotlin=false` (`v23+` requires `compileSdk 37` + built-in Kotlin); always use v20+ named parameters.
- Use the monochrome drawable `R.drawable.ic_stat_rahyar` (protected in `android/app/src/main/res/raw/keep.xml`) for ALL Android small notification icons (Flutter plugin and native Kotlin); never use `@mipmap/ic_launcher`.
- Keep Android notification IDs strictly disjoint: `501–503` (native foreground/ringing), `700_000..799_999` (Hive planner reminders), `800_000..865_535` (native task reminders).

# UI, RTL, Bidi & Contrast Guardrails

- Never swap `Icons.chevron_left`/`chevron_right` or `Icons.arrow_back`/`arrow_forward` based on language — Flutter mirrors them automatically via `matchTextDirection: true`.
- Never paint raw `Colors.white` on theme accents or place transparent buttons/cards directly over bright scene artwork; use `AppColors.onColor(...)` (WCAG luminance), `Color.alphaBlend(..., colorScheme.surface)`, and `solidSurface` on bottom sheets.
- Localize all Jalali dates via `formatJalali(..., english: english)` / `formatJalaliMonthYear(..., english: english)` and isolate `+XP` badges in `Directionality(textDirection: TextDirection.ltr)` so RTL bidi does not scramble signs or mix scripts.
- Avoid `childAspectRatio: 1.0` square grids for calendars/tool tiles on wide screens; use explicit `mainAxisExtent`.

# Privacy, Sync & Flutter Test Guardrails

- Every new unscoped `tools.*` or `profile.*` preference key MUST be added to `CloudSyncService._unscopedSyncPrefs` so account switching never leaks private data (e.g. `tools.cycles`), alongside `hiveDb.clearAll()`, `cancelAllManaged()`, and native task/alarm cancellation.
- Strip device-local `photoPath` on BOTH write and read paths in Cloudflare Workers (`validateAndMergeProfile` and `parseProfileJson`), and measure `/sync` payload limits in UTF-8 bytes (`TextEncoder`), not UTF-16 `.length`.
- Wrap `TextEditingController`s inside dialogs/bottom sheets with `_DialogControllers` (never call `.dispose()` immediately after `await showDialog`).
- In `testWidgets`, wrap Hive CE async writes in `Zone.root.run(...)` so `hive_ce` `ReadWriteSync` locks do not deadlock inside `FakeAsync`.
- Release APKs must inject `--dart-define=CLOUDFLARE_API_URL=https://rahyar-api.amirwoolyt.workers.dev` (never legacy `config/appwrite.json`).
