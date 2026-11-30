package app.cleanframe.tv

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

/** Second chance after a restart: opens CleanFrame once boot has finished (works while HomeGuard is on). */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        try {
            context.startActivity(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            Log.i(HomeGuard.TAG, "opened CleanFrame (boot completed)")
        } catch (e: Exception) {
            Log.w(HomeGuard.TAG, "boot launch refused", e)
        }
    }
}
