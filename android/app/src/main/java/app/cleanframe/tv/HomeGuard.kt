package app.cleanframe.tv

import android.accessibilityservice.AccessibilityService
import android.content.Intent
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityEvent

/**
 * Optional Home takeover without disabling anything: when Google TV's own Home comes to the
 * front (Home button, leaving an app) or the TV has just started, CleanFrame is opened instead.
 * Turned on and off with the setup script or under Settings > Accessibility.
 */
class HomeGuard : AccessibilityService() {
    override fun onServiceConnected() {
        super.onServiceConnected()
        val uptime = SystemClock.elapsedRealtime()
        Log.i(TAG, "connected, uptime ${uptime / 1000}s")
        // After a restart Google TV's Home is already in front before this service starts,
        // so no window event follows. Open CleanFrame once while the TV is still booting.
        if (uptime < BOOT_WINDOW_MS) open("boot")
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        if (event.packageName?.toString() != GOOGLE_TV_HOME) return
        if (bypass) { Log.i(TAG, "Google TV Home shown on request"); return }
        open("home")
    }

    private fun open(reason: String) {
        val now = SystemClock.uptimeMillis()
        if (now - lastLaunch < MIN_GAP_MS) return
        lastLaunch = now
        try {
            startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            Log.i(TAG, "opened CleanFrame ($reason)")
        } catch (e: Exception) {
            Log.w(TAG, "could not open CleanFrame ($reason)", e)
        }
    }

    override fun onInterrupt() {}

    companion object {
        const val TAG = "HomeGuard"
        const val GOOGLE_TV_HOME = "com.google.android.apps.tv.launcherx"
        private const val MIN_GAP_MS = 1500L
        private const val BOOT_WINDOW_MS = 5 * 60 * 1000L
        private var lastLaunch = 0L

        /** True after "Google TV Home" is chosen inside CleanFrame, until CleanFrame is shown again. */
        @Volatile
        var bypass = false
    }
}
