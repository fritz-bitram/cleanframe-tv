package app.cleanframe.tv

import android.accessibilityservice.AccessibilityService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.KeyEvent
import android.view.accessibility.AccessibilityEvent

/**
 * Optional Home takeover without disabling anything in the system: whenever Google TV's own
 * Home is in front (Home button, after a restart, after waking up), CleanFrame is opened.
 * It only looks at which app is in front; it reads no screen content and no input.
 */
class HomeGuard : AccessibilityService() {
    private val handler = Handler(Looper.getMainLooper())
    private var lastFront: String? = null
    private var screenOn: BroadcastReceiver? = null
    private var learning: Pair<String, (String?) -> Unit>? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        prefs(this).edit().putBoolean(KEY_WANTED, true).apply()
        val uptime = SystemClock.elapsedRealtime()
        GuardLog.write(this, "Dienst verbunden, TV läuft seit ${uptime / 1000}s")
        // After a restart Google TV's Home is usually already in front before this service starts,
        // and TCL/Google TV can bring it back a few seconds later. Check several times.
        if (uptime < BOOT_WINDOW_MS) schedule("start", longArrayOf(0, 2_000, 5_000, 10_000, 20_000, 40_000, 70_000))
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                GuardLog.write(context, "Bildschirm an")
                schedule("aufwachen", longArrayOf(1_500, 4_000, 8_000))
            }
        }
        val filter = IntentFilter(Intent.ACTION_SCREEN_ON)
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        else registerReceiver(receiver, filter)
        screenOn = receiver
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString() ?: return
        if (pkg != lastFront) {
            lastFront = pkg
            if (pkg == GOOGLE_TV_HOME || pkg == packageName) GuardLog.write(this, "vorne: $pkg")
        }
        if (pkg == GOOGLE_TV_HOME) open("Google TV Home erschienen")
    }

    /** Runs [checkFront] after each delay; stops early once CleanFrame is in front. */
    private fun schedule(reason: String, delaysMs: LongArray) {
        handler.removeCallbacksAndMessages(reason)
        var first = true
        for (delay in delaysMs) {
            val isFirst = first
            first = false
            handler.postAtTime({ checkFront(reason, isFirst) }, reason, SystemClock.uptimeMillis() + delay)
        }
    }

    private fun checkFront(reason: String, firstCheck: Boolean) {
        val front = try { rootInActiveWindow?.packageName?.toString() } catch (e: Exception) { null } ?: lastFront
        when {
            front == packageName -> handler.removeCallbacksAndMessages(reason)
            front == GOOGLE_TV_HOME -> open("$reason: Google TV Home vorne")
            // Straight after boot nothing may be known yet; open CleanFrame once.
            front == null && firstCheck && reason == "start" -> open("$reason: noch nichts vorne bekannt")
            else -> GuardLog.write(this, "$reason: vorne ist ${front ?: "unbekannt"}, nichts zu tun")
        }
    }

    private fun open(reason: String) {
        if (bypass) { GuardLog.write(this, "Google TV Home gewünscht, bleibt ($reason)"); return }
        val now = SystemClock.uptimeMillis()
        if (now - lastLaunch < MIN_GAP_MS) return
        lastLaunch = now
        try {
            startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            GuardLog.write(this, "CleanFrame geöffnet ($reason)")
        } catch (e: Exception) {
            GuardLog.write(this, "CleanFrame öffnen abgelehnt ($reason): ${e.javaClass.simpleName}")
        }
    }

    override fun onUnbind(intent: Intent?): Boolean {
        // Unbinding while running means the user (or Rueckgaengig.bat) turned the service off.
        prefs(this).edit().putBoolean(KEY_WANTED, false).apply()
        GuardLog.write(this, "Dienst ausgeschaltet")
        return super.onUnbind(intent)
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        handler.removeCallbacksAndMessages(null)
        screenOn?.let { try { unregisterReceiver(it) } catch (e: Exception) {} }
        screenOn = null
        super.onDestroy()
    }

    /**
     * Remote buttons. Only learned buttons (and the Settings key on CleanFrame) are taken; every
     * other key passes through untouched. Learning takes the next non-navigation button.
     */
    override fun onKeyEvent(event: KeyEvent): Boolean {
        val code = event.keyCode
        if (RemoteKeys.isReserved(code)) return false
        learning?.let { pending ->
            if (event.action == KeyEvent.ACTION_UP) {
                learning = null
                handler.removeCallbacksAndMessages(LEARN_TOKEN)
                RemoteKeys.save(this, code, pending.first)
                GuardLog.write(this, "Taste gelernt: ${pending.first} = ${KeyEvent.keyCodeToString(code)}")
                pending.second(null)
            }
            return true
        }
        val target = RemoteKeys.targetFor(this, code) ?: RemoteKeys.defaultTarget(code) ?: return false
        if (event.action == KeyEvent.ACTION_UP && !event.isCanceled) perform(target)
        return true
    }

    private fun perform(target: String) {
        try {
            // Settings: CleanFrame's own settings on Home; over any other app or an HDMI input the
            // picture/sound panel on the right; pressed again, the panel closes.
            if (target == "settings") {
                when {
                    QuickPanelActivity.showing -> QuickPanelActivity.close()
                    MainActivity.resumed -> startActivity(Intent(this, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                        .putExtra(MainActivity.EXTRA_OPEN, "settings"))
                    else -> QuickPanelActivity.open(this)
                }
                return
            }
            val pkg = RemoteKeys.TARGETS[target] ?: return
            val intent = packageManager.getLeanbackLaunchIntentForPackage(pkg) ?: packageManager.getLaunchIntentForPackage(pkg)
            if (intent == null) { GuardLog.write(this, "Taste $target: App nicht installiert"); return }
            startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (e: Exception) {
            GuardLog.write(this, "Taste $target fehlgeschlagen: ${e.javaClass.simpleName}")
        }
    }

    /** Waits up to 15 s for the next button; [done] gets null on success or an error message. */
    fun learn(target: String, done: (String?) -> Unit) {
        handler.post {
            learning?.second?.invoke("Replaced by a new request.")
            learning = target to done
            handler.postAtTime({
                if (learning?.first == target) { learning = null; done("No button was pressed.") }
            }, LEARN_TOKEN, SystemClock.uptimeMillis() + 15_000)
        }
    }

    override fun onInterrupt() {}

    companion object {
        const val TAG = "HomeGuard"
        const val GOOGLE_TV_HOME = "com.google.android.apps.tv.launcherx"
        private const val KEY_WANTED = "guard_wanted"
        private const val MIN_GAP_MS = 800L
        private const val BOOT_WINDOW_MS = 5 * 60 * 1000L
        private var lastLaunch = 0L
        private const val LEARN_TOKEN = "learn"

        /** The running service, if the TV has it switched on (needed for remote buttons). */
        @Volatile
        var instance: HomeGuard? = null

        /** True after "Google TV Home" is chosen inside CleanFrame, until CleanFrame is shown again. */
        @Volatile
        var bypass = false

        private fun prefs(context: Context) = context.getSharedPreferences("home-guard", Context.MODE_PRIVATE)

        /**
         * Some TCL firmware removes third-party accessibility services at restart. If the user had
         * turned HomeGuard on and the setup script granted WRITE_SECURE_SETTINGS, put it back.
         */
        /** Remote buttons and the Settings panel need the helper, so it is always switched back on. */
        fun ensureEnabled(context: Context) {
            if (context.checkSelfPermission("android.permission.WRITE_SECURE_SETTINGS") != PackageManager.PERMISSION_GRANTED) {
                GuardLog.write(context, "kann Dienst nicht selbst einschalten (Recht fehlt)")
                return
            }
            val me = ComponentName(context, HomeGuard::class.java).flattenToString()
            val resolver = context.contentResolver
            val current = Settings.Secure.getString(resolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES).orEmpty()
            val listed = current.split(':').any { ComponentName.unflattenFromString(it)?.flattenToString() == me }
            val on = Settings.Secure.getInt(resolver, Settings.Secure.ACCESSIBILITY_ENABLED, 0) == 1
            if (listed && on) return
            try {
                if (!listed) Settings.Secure.putString(resolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES,
                    if (current.isBlank()) me else "$current:$me")
                Settings.Secure.putInt(resolver, Settings.Secure.ACCESSIBILITY_ENABLED, 1)
                GuardLog.write(context, "Dienst war aus (eingetragen=$listed, an=$on), wieder eingeschaltet")
            } catch (e: Exception) {
                GuardLog.write(context, "Dienst wieder einschalten fehlgeschlagen: ${e.javaClass.simpleName}")
            }
        }
    }
}
