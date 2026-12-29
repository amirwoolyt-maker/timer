package ir.studypath.rahyar

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.MediaStore
import android.provider.Settings
import android.provider.Telephony
import android.telecom.TelecomManager
import android.view.inputmethod.InputMethodManager

/**
 * Standard no-root Focus Mode app-restriction coordinator.
 *
 * Uses [FocusAccessibilityService] as the fast, event-driven blocker and exposes
 * [UsageStatsManager] status/fallback checks. Only strictly essential apps
 * (Rahyar itself, phone/dialer/in-call/emergency, SMS/MMS, camera, active IME
 * keyboards, default home launcher, and core SystemUI/permission handlers) are allowed.
 */
object FocusBlocker {
    private const val KEY_ACTIVE = "focusBlockActive"
    private const val KEY_DEADLINE = "focusBlockDeadlineMs"
    private const val KEY_LAST_BLOCKED = "focusLastBlockedPkg"
    private const val DEFAULT_MAX_DURATION_MS = 12L * 60L * 60L * 1000L
    private const val ALLOWLIST_CACHE_MS = 60_000L

    @Volatile
    private var cachedAllowlist: Set<String> = emptySet()
    @Volatile
    private var allowlistBuiltAt = 0L

    private val staticEssentialPackages = setOf(
        "android",
        "com.android.systemui",
        "com.android.permissioncontroller",
        "com.google.android.permissioncontroller",
        "com.android.packageinstaller",
        "com.google.android.packageinstaller",
        "com.android.server.telecom",
        "com.android.phone",
        "com.android.incallui",
        "com.google.android.incallui",
        "com.samsung.android.incallui",
        "com.android.dialer",
        "com.google.android.dialer",
        "com.samsung.android.dialer",
        "com.android.emergency",
        "com.google.android.gms.emergency",
        "com.android.mms",
        "com.google.android.apps.messaging",
        "com.samsung.android.messaging",
        "com.android.camera",
        "com.android.camera2",
        "com.google.android.GoogleCamera",
        "com.sec.android.app.camera",
    )

    fun setActive(context: Context, enabled: Boolean, deadlineMs: Long = 0L) {
        val prefs = AlarmScheduler.preferences(context)
        val editor = prefs.edit()
        if (enabled) {
            val safeDeadline = if (deadlineMs > System.currentTimeMillis()) {
                deadlineMs
            } else {
                System.currentTimeMillis() + DEFAULT_MAX_DURATION_MS
            }
            editor.putBoolean(KEY_ACTIVE, true)
                .putLong(KEY_DEADLINE, safeDeadline)
                .remove(KEY_LAST_BLOCKED)
            invalidateAllowlist()
        } else {
            editor.putBoolean(KEY_ACTIVE, false)
                .remove(KEY_DEADLINE)
                .remove(KEY_LAST_BLOCKED)
        }
        editor.apply()
    }

    fun isActive(context: Context): Boolean {
        val prefs = AlarmScheduler.preferences(context)
        if (!prefs.getBoolean(KEY_ACTIVE, false)) return false
        val deadline = prefs.getLong(KEY_DEADLINE, 0L)
        if (deadline > 0L && System.currentTimeMillis() > deadline) {
            setActive(context, false)
            return false
        }
        return true
    }

    fun invalidateAllowlist() {
        allowlistBuiltAt = 0L
    }

    private val blockedSettingsPackages = setOf(
        "com.android.settings",
        "com.android.settings.intelligence",
        "com.samsung.android.settings",
        "com.miui.securitycenter",
    )

    private fun isSettingsPackage(pkg: String): Boolean =
        blockedSettingsPackages.contains(pkg) || pkg.endsWith(".settings")

    fun allowedPackages(context: Context): Set<String> {
        val now = System.currentTimeMillis()
        if (cachedAllowlist.isNotEmpty() && now - allowlistBuiltAt < ALLOWLIST_CACHE_MS) {
            return cachedAllowlist
        }
        val allowed = LinkedHashSet<String>()
        allowed.add(context.packageName)
        allowed.addAll(staticEssentialPackages)

        val pm = context.packageManager
        fun addHandlers(intent: Intent, flags: Int = PackageManager.MATCH_DEFAULT_ONLY) {
            try {
                val resolved = if (Build.VERSION.SDK_INT >= 33) {
                    pm.queryIntentActivities(intent, PackageManager.ResolveInfoFlags.of(flags.toLong()))
                } else {
                    @Suppress("DEPRECATION")
                    pm.queryIntentActivities(intent, flags)
                }
                for (info in resolved) {
                    val pkg = info.activityInfo?.packageName
                    if (!pkg.isNullOrBlank() && !isSettingsPackage(pkg)) {
                        allowed.add(pkg)
                    }
                }
            } catch (_: Exception) { }
        }

        // Default dialer + call intents
        try {
            val telecom = context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager
            telecom?.defaultDialerPackage?.takeIf { it.isNotBlank() && !isSettingsPackage(it) }?.let { allowed.add(it) }
        } catch (_: Exception) { }
        addHandlers(Intent(Intent.ACTION_DIAL))
        addHandlers(Intent(Intent.ACTION_CALL, Uri.parse("tel:112")))

        // Default SMS app + smsto handlers
        try {
            Telephony.Sms.getDefaultSmsPackage(context)?.takeIf { it.isNotBlank() && !isSettingsPackage(it) }?.let { allowed.add(it) }
        } catch (_: Exception) { }
        addHandlers(Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:")))

        // Camera apps
        addHandlers(Intent(MediaStore.ACTION_IMAGE_CAPTURE))
        addHandlers(Intent(MediaStore.ACTION_VIDEO_CAPTURE))

        // ONLY the active default Home Launcher (prevents com.android.settings/.FallbackHome
        // from sneaking Settings into the allowlist while still allowing Home press).
        try {
            val homeIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
            val defaultHome = if (Build.VERSION.SDK_INT >= 33) {
                pm.resolveActivity(homeIntent, PackageManager.ResolveInfoFlags.of(PackageManager.MATCH_DEFAULT_ONLY.toLong()))
            } else {
                @Suppress("DEPRECATION")
                pm.resolveActivity(homeIntent, PackageManager.MATCH_DEFAULT_ONLY)
            }
            val homePkg = defaultHome?.activityInfo?.packageName
            if (!homePkg.isNullOrBlank() && homePkg != "android" && !isSettingsPackage(homePkg)) {
                allowed.add(homePkg)
            } else {
                // Fallback if user has no default launcher set: add non-settings HOME handlers.
                addHandlers(homeIntent)
            }
        } catch (_: Exception) { }

        // Active IME keyboards so user can type in SMS or math alarms
        try {
            val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            imm?.enabledInputMethodList?.forEach { imi ->
                val pkg = imi.packageName
                if (!pkg.isNullOrBlank() && !isSettingsPackage(pkg)) allowed.add(pkg)
            }
        } catch (_: Exception) { }

        // Guarantee Settings packages are never allowed during Focus Mode.
        allowed.removeAll(blockedSettingsPackages)

        cachedAllowlist = allowed
        allowlistBuiltAt = now
        return allowed
    }

    fun isPackageAllowed(context: Context, packageName: String?): Boolean {
        if (packageName.isNullOrBlank()) return true
        return allowedPackages(context).contains(packageName)
    }

    fun recordBlockedPackage(context: Context, packageName: String) {
        AlarmScheduler.preferences(context).edit()
            .putString(KEY_LAST_BLOCKED, packageName)
            .apply()
    }

    fun consumeLastBlockedPackage(context: Context): String? {
        val prefs = AlarmScheduler.preferences(context)
        val pkg = prefs.getString(KEY_LAST_BLOCKED, null)?.takeIf { it.isNotBlank() } ?: return null
        prefs.edit().remove(KEY_LAST_BLOCKED).apply()
        return appLabel(context, pkg)
    }

    fun appLabel(context: Context, packageName: String): String {
        return try {
            val pm = context.packageManager
            val info = if (Build.VERSION.SDK_INT >= 33) {
                pm.getApplicationInfo(packageName, PackageManager.ApplicationInfoFlags.of(0L))
            } else {
                @Suppress("DEPRECATION")
                pm.getApplicationInfo(packageName, 0)
            }
            pm.getApplicationLabel(info).toString().ifBlank { packageName }
        } catch (_: Exception) {
            packageName
        }
    }

    fun isAccessibilityEnabled(context: Context): Boolean {
        return try {
            val expected = ComponentName(context, FocusAccessibilityService::class.java).flattenToString()
            val expectedShort = ComponentName(context, FocusAccessibilityService::class.java).flattenToShortString()
            val enabled = Settings.Secure.getString(
                context.contentResolver,
                Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
            ) ?: return false
            enabled.split(':').any { it.equals(expected, ignoreCase = true) || it.equals(expectedShort, ignoreCase = true) }
        } catch (_: Exception) {
            false
        }
    }

    fun hasUsageStatsPermission(context: Context): Boolean {
        return try {
            val appOps = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= 29) {
                appOps.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
            } else {
                @Suppress("DEPRECATION")
                appOps.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (_: Exception) {
            false
        }
    }

    /** Optional UsageStatsManager fallback helper to inspect the latest foreground package. */
    fun checkForegroundPackageViaUsageStats(context: Context): String? {
        if (!hasUsageStatsPermission(context)) return null
        return try {
            val manager = context.getSystemService(Context.USAGE_STATS_SERVICE) as? UsageStatsManager ?: return null
            val end = System.currentTimeMillis()
            val start = end - 15_000L
            val events = manager.queryEvents(start, end)
            val event = UsageEvents.Event()
            var latestPkg: String? = null
            var latestTs = 0L
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                @Suppress("DEPRECATION")
                if ((event.eventType == UsageEvents.Event.ACTIVITY_RESUMED ||
                        event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND) &&
                    event.timeStamp >= latestTs
                ) {
                    latestTs = event.timeStamp
                    latestPkg = event.packageName
                }
            }
            latestPkg
        } catch (_: Exception) {
            null
        }
    }

    fun status(context: Context): Map<String, Any?> {
        val prefs = AlarmScheduler.preferences(context)
        val notifications = context.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
        val active = isActive(context)
        val lastPkg = prefs.getString(KEY_LAST_BLOCKED, null)
        return mapOf(
            "dndGranted" to notifications.isNotificationPolicyAccessGranted,
            "accessibilityEnabled" to isAccessibilityEnabled(context),
            "usageStatsGranted" to hasUsageStatsPermission(context),
            "active" to active,
            "essentialCount" to allowedPackages(context).size,
            "lastBlockedApp" to lastPkg?.let { appLabel(context, it) },
        )
    }

    fun launchEssentialApp(context: Context, kind: String): Boolean {
        val intent = when (kind) {
            "dialer" -> Intent(Intent.ACTION_DIAL)
            "sms" -> Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:"))
            "camera" -> Intent(MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA)
            else -> return false
        }.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        return try {
            if (intent.resolveActivity(context.packageManager) != null) {
                context.startActivity(intent)
                true
            } else if (kind == "camera") {
                val fallback = Intent(MediaStore.ACTION_IMAGE_CAPTURE).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (fallback.resolveActivity(context.packageManager) != null) {
                    context.startActivity(fallback)
                    true
                } else false
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }
}
