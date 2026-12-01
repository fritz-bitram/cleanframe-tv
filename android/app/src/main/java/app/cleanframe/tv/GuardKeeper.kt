package app.cleanframe.tv

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.SystemClock

/**
 * TCL switches accessibility services off at restarts and now and then while running. The remote
 * buttons and the Settings panel need the helper, so it is switched back on every few minutes and
 * after each update (allowed once the setup script has granted WRITE_SECURE_SETTINGS).
 */
class GuardKeeper : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        HomeGuard.ensureEnabled(context)
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) schedule(context)
    }

    companion object {
        private const val EVERY_MS = 3 * 60 * 1000L

        fun schedule(context: Context) {
            val alarms = context.getSystemService(AlarmManager::class.java) ?: return
            val tick = PendingIntent.getBroadcast(context, 7, Intent(context, GuardKeeper::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            alarms.setInexactRepeating(AlarmManager.ELAPSED_REALTIME, SystemClock.elapsedRealtime() + 60_000, EVERY_MS, tick)
        }
    }
}
