package app.cleanframe.tv

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** After a restart: make sure HomeGuard is still on, then try to open CleanFrame once. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        GuardLog.write(context, "Neustart fertig")
        HomeGuard.ensureEnabled(context)
        try {
            context.startActivity(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            GuardLog.write(context, "CleanFrame geöffnet (Neustart fertig)")
        } catch (e: Exception) {
            GuardLog.write(context, "Start nach Neustart abgelehnt: ${e.javaClass.simpleName}")
        }
    }
}
