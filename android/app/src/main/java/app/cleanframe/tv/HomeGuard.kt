package app.cleanframe.tv

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent

/**
 * Optional Home takeover without disabling anything: when Google TV's own Home comes to the
 * front (Home button, boot, leaving an app), CleanFrame is opened instead. Turned on and off
 * with the setup script or under Settings > Accessibility; nothing else on the TV changes.
 */
class HomeGuard : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        if (event.packageName?.toString() != GOOGLE_TV_HOME || bypass) return
        val now = SystemClock.uptimeMillis()
        if (now - lastLaunch < MIN_GAP_MS) return
        lastLaunch = now
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    override fun onInterrupt() {}

    companion object {
        const val GOOGLE_TV_HOME = "com.google.android.apps.tv.launcherx"
        private const val MIN_GAP_MS = 1500L
        private var lastLaunch = 0L

        /** True after "Google TV Home" is chosen inside CleanFrame, until CleanFrame is shown again. */
        @Volatile
        var bypass = false
    }
}
