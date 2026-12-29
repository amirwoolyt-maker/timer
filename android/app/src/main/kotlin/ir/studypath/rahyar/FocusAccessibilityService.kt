package ir.studypath.rahyar

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent

/**
 * No-root app restriction service active ONLY while a Rahyar Focus Mode session is running.
 *
 * Privacy guarantee: `canRetrieveWindowContent` is `false`; this service inspects only
 * the foreground package name on `TYPE_WINDOW_STATE_CHANGED` and never reads screen content.
 */
class FocusAccessibilityService : AccessibilityService() {
    private var lastPackage: String? = null
    private var lastRedirectAt = 0L

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null || event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        if (!FocusBlocker.isActive(this)) return
        val pkg = event.packageName?.toString()?.takeIf { it.isNotBlank() } ?: return
        if (FocusBlocker.isPackageAllowed(this, pkg)) return

        val now = SystemClock.elapsedRealtime()
        if (pkg == lastPackage && now - lastRedirectAt < 450L) return
        lastPackage = pkg
        lastRedirectAt = now

        FocusBlocker.recordBlockedPackage(this, pkg)
        val returnIntent = Intent(this, MainActivity::class.java)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP,
            )
            .putExtra("blockedPackage", pkg)
        try {
            startActivity(returnIntent)
        } catch (_: Exception) {
            performGlobalAction(GLOBAL_ACTION_HOME)
        }
    }

    override fun onInterrupt() {
        // No continuous audio/vibration feedback held by this service.
    }
}
