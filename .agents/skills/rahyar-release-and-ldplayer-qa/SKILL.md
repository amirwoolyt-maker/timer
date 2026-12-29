---
name: rahyar-release-and-ldplayer-qa
description: >-
  End-to-end release, Cloudflare Worker deploy, GitHub Actions APK verification,
  and live LDPlayer Android 14 QA runbook for the Rahyar Flutter app. Use when
  pushing a [release] commit, verifying Android Gradle/R8/Kotlin builds, or
  testing installed APKs on the connected emulator.
---

# Rahyar Release & LDPlayer QA Runbook

## 1. Pre-flight Checks
1. Run `flutter analyze --no-pub` and `flutter test --no-pub --timeout 45s` in `G:\antigravity\timer`.
2. If `workers/` changed, run `npm run typecheck` and `npm test` in `workers/`, then deploy with `npx wrangler deploy` and verify `GET https://rahyar-api.amirwoolyt.workers.dev/health` returns `200`.
3. Verify `git status --short` contains no secrets, `.jks`, `android/key.properties`, or `build/*.apk`, and `pubspec.yaml` stays at `1.0.0+1` unless a bump was explicitly requested.

## 2. Commit, Push & Watch CI
1. Commit with `[release]` in the message on `main`.
2. Push using the GitHub plugin credential helper (never echo `GH_TOKEN`):
   `git -c credential.helper= -c 'credential.helper=!C:/Users/pc/.gemini/config/plugins/github/skills/github/scripts/gh.cmd auth git-credential' push origin main`
3. Find the new run via `gh.cmd run list -R amirwoolyt-maker/timer --limit 3` and watch until green:
   `gh.cmd run watch <RUN_ID> -R amirwoolyt-maker/timer --exit-status --compact --interval 30`
   (Confirm both `checks` and `build-and-release` pass; retry `run watch` on transient GitHub 502s.)

## 3. Download & Install APK on LDPlayer
1. Download `app-release.apk` into the conversation scratch directory (never inside the repo):
   `gh.cmd release download v1.0.0 -R amirwoolyt-maker/timer --pattern "app-release.apk" --dir <SCRATCH_DIR> --clobber`
2. Check connected emulator via `adb_devices`, install with `adb_install`, and clear logs (`logcat -c`).

## 4. Live Android 14 Emulator QA Checklist
- **Channels & Receivers:** Verify `dumpsys package ir.studypath.rahyar` (`ScheduledNotificationBootReceiver`, `AlarmBootReceiver`) and `dumpsys notification --noredact` (`rahyar_planner_group`, 4 variant channels, and monochrome `R.drawable.ic_stat_rahyar` on active timer/reminder notifications).
- **Exact & Inexact Fallback:** Verify real `RTC_WAKEUP` alarms via `dumpsys alarm`. Test exact-alarm revocation with `cmd appops set --uid ir.studypath.rahyar SCHEDULE_EXACT_ALARM deny` (note `--uid` is required on Android 14), confirm fallback to `window=+1h0m0s0ms` (`inexactAllowWhileIdle`), then restore `allow`.
- **Both Orientations & Locales:** Visually inspect screenshots in landscape (`1600×900`) AND phone portrait (`wm size 720x1600; wm density 320`), Dark & Light mode, Persian (RTL) & English (LTR).
- **Logs & Cleanup:** Verify `logcat -d -s flutter AndroidRuntime System.err` has zero Rahyar crashes/exceptions, then always restore `wm size reset; wm density reset` and remove temporary `/sdcard/*.png` files.
