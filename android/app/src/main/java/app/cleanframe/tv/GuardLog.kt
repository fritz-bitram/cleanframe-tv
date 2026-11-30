package app.cleanframe.tv

import android.content.Context
import android.util.Log
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Small diagnostic log in the app's external files folder, readable by the setup script with
 * adb (/sdcard/Android/data/app.cleanframe.tv/files/homeguard.log). It records only what
 * HomeGuard decides and which app is in front, never screen contents or input.
 */
object GuardLog {
    private const val MAX_BYTES = 64 * 1024
    private val time = SimpleDateFormat("MM-dd HH:mm:ss", Locale.ROOT)

    @Synchronized
    fun write(context: Context, message: String) {
        Log.i(HomeGuard.TAG, message)
        try {
            val dir = context.getExternalFilesDir(null) ?: return
            val file = File(dir, "homeguard.log")
            if (file.length() > MAX_BYTES) file.writeText(file.readText().takeLast(MAX_BYTES / 2))
            file.appendText(time.format(Date()) + "  " + message + "\n")
        } catch (e: Exception) {
            Log.w(HomeGuard.TAG, "log write failed", e)
        }
    }
}
