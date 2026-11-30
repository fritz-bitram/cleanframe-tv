package app.cleanframe.tv

import android.content.Context
import android.view.KeyEvent

/**
 * Remote buttons the owner taught CleanFrame (Settings > TV > Remote buttons). Google TV normally
 * sends the Netflix/Prime Video/YouTube buttons to its own Home, which is switched off here, and
 * TCL's key codes are not documented, so each button is learned once instead of guessed.
 */
object RemoteKeys {
    val TARGETS = linkedMapOf(
        "netflix" to "com.netflix.ninja",
        "primevideo" to "com.amazon.amazonvideo.livingroom",
        "youtube" to "com.google.android.youtube.tv",
        "settings" to "",
    )

    /** Navigation, volume and power keep their normal meaning and can never be learned. */
    private val RESERVED = setOf(
        KeyEvent.KEYCODE_DPAD_UP, KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT,
        KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_HOME,
        KeyEvent.KEYCODE_VOLUME_UP, KeyEvent.KEYCODE_VOLUME_DOWN, KeyEvent.KEYCODE_VOLUME_MUTE, KeyEvent.KEYCODE_POWER,
        KeyEvent.KEYCODE_SLEEP, KeyEvent.KEYCODE_WAKEUP, KeyEvent.KEYCODE_UNKNOWN,
    )

    fun isReserved(code: Int) = code in RESERVED

    private fun prefs(context: Context) = context.getSharedPreferences("remote-keys", Context.MODE_PRIVATE)

    fun targetFor(context: Context, code: Int): String? = prefs(context).getString("k$code", null)

    fun save(context: Context, code: Int, target: String) {
        val p = prefs(context)
        val edit = p.edit()
        // One button per target and one target per button.
        p.getInt("t$target", -1).takeIf { it >= 0 }?.let { edit.remove("k$it") }
        p.getString("k$code", null)?.let { edit.remove("t$it") }
        edit.putString("k$code", target).putInt("t$target", code).apply()
    }

    /** Learned buttons as target -> key name, for the settings screen. */
    fun assigned(context: Context): Map<String, String> {
        val p = prefs(context)
        return TARGETS.keys.mapNotNull { t -> p.getInt("t$t", -1).takeIf { it >= 0 }?.let { t to KeyEvent.keyCodeToString(it) } }.toMap()
    }

    // A default that works before anything is learned: the standard Settings key code.
    fun defaultTarget(code: Int): String? = if (code == KeyEvent.KEYCODE_SETTINGS) "settings" else null
}
