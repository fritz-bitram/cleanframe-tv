package app.cleanframe.tv

import android.app.Activity
import android.app.AlertDialog
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.net.Uri
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.RectF
import android.util.Base64
import android.graphics.Canvas
import android.media.tv.TvContract
import android.media.tv.TvInputInfo
import android.media.tv.TvInputManager
import android.provider.Settings
import android.text.InputType
import android.view.inputmethod.EditorInfo
import android.webkit.JavascriptInterface
import android.widget.EditText
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream

/**
 * window.CleanFrameAndroid. Every method returns JSON text; failures are {"error": "..."}.
 * The matching JavaScript adapter is in app/device.js (androidDevice).
 */
class TvBridge(
    private val activity: Activity,
    private val iconDir: File,
    private val runJs: (String) -> Unit,
) {
    private val pm get() = activity.packageManager
    private val names = activity.getSharedPreferences("input-names", Context.MODE_PRIVATE)
    private val icons = activity.getSharedPreferences("input-icons", Context.MODE_PRIVATE)

    @JavascriptInterface
    fun apps(): String = guard {
        val out = JSONArray()
        val seen = HashSet<String>()
        for (info in launcherActivities(Intent.CATEGORY_LEANBACK_LAUNCHER)) {
            val pkg = info.activityInfo.packageName
            if (pkg == activity.packageName || !seen.add(pkg)) continue
            out.put(JSONObject()
                .put("pkg", pkg)
                .put("name", info.loadLabel(pm).toString())
                .put("icon", iconPath(pkg, info)))
        }
        out.toString()
    }

    @JavascriptInterface
    fun launch(pkg: String): String = guard {
        if (!PACKAGE.matches(pkg)) return@guard error("This app has no launch target.")
        val intent = pm.getLeanbackLaunchIntentForPackage(pkg)
            ?: pm.getLaunchIntentForPackage(pkg)
            ?: return@guard error("This app is not installed on the TV.")
        start(intent)
    }

    @JavascriptInterface
    fun inputs(): String = guard {
        val tim = inputManager() ?: return@guard error("This TV does not report its inputs.")
        val out = JSONArray()
        for (info in hdmiPorts(tim)) {
            out.put(JSONObject()
                .put("id", info.id)
                .put("label", info.loadLabel(activity).toString())
                .put("name", nameFor(info) ?: "")
                .put("icon", icons.getString(info.id, "") ?: "")
                .put("connected", tim.getInputState(info.id) != TvInputManager.INPUT_STATE_DISCONNECTED))
        }
        out.toString()
    }

    @JavascriptInterface
    fun setInput(id: String): String = guard {
        val tim = inputManager() ?: return@guard error("This TV does not report its inputs.")
        if (hdmiPorts(tim).none { it.id == id }) return@guard error("This HDMI input is no longer available.")
        try {
            start(Intent(Intent.ACTION_VIEW, TvContract.buildChannelUriForPassthroughInput(id)))
        } catch (e: ActivityNotFoundException) {
            error("The TV could not open this input.", "Use the remote's input button instead.")
        }
    }

    /** Shows a native text field (the TV keyboard works there) and answers through CleanFrameAndroidReply. */
    @JavascriptInterface
    fun rename(request: String): String = guard {
        val req = JSONObject(request)
        val reply = req.getString("reply")
        val inputId = req.getString("input")
        val fallback = req.optString("fallback", "HDMI")
        if (!REPLY.matches(reply)) return@guard error("Invalid request.")
        val tim = inputManager() ?: return@guard error("This TV does not report its inputs.")
        val info = hdmiPorts(tim).firstOrNull { it.id == inputId }
            ?: return@guard error("This HDMI input is no longer available.")
        activity.runOnUiThread { showRename(reply, info, req.optString("current", fallback), fallback) }
        ok()
    }

    @JavascriptInterface
    fun setIcon(request: String): String = guard {
        val req = JSONObject(request)
        val icon = req.getString("icon")
        if (icon !in INPUT_ICONS && customIconFiles().none { it.first == icon }) return@guard error("Unknown icon.")
        val tim = inputManager() ?: return@guard error("This TV does not report its inputs.")
        val info = hdmiPorts(tim).firstOrNull { it.id == req.getString("input") }
            ?: return@guard error("This HDMI input is no longer available.")
        icons.edit().putString(info.id, icon).apply()
        ok()
    }

    /** Whether Google TV's own Home can still be opened (the setup script may have switched it off). */
    @JavascriptInterface
    fun homeAvailable(): String = guard {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).setPackage(GOOGLE_TV_HOME)
        JSONObject().put("available", launcherActivities(null, home).isNotEmpty()).toString()
    }

    @JavascriptInterface
    fun remoteKeys(): String = guard {
        val out = JSONObject()
        RemoteKeys.assigned(activity).forEach { (target, key) -> out.put(target, key) }
        out.toString()
    }

    /** Learns the next remote button for a target; answers through CleanFrameAndroidReply. */
    @JavascriptInterface
    fun learnKey(request: String): String = guard {
        val req = JSONObject(request)
        val reply = req.getString("reply")
        val target = req.getString("target")
        if (!REPLY.matches(reply) || target !in RemoteKeys.TARGETS) return@guard error("Invalid request.")
        // The TV may have switched the helper off; switching it back on takes a moment, so wait
        // off the page's thread and answer through CleanFrameAndroidReply either way.
        fun answer(problem: String?) {
            val json = if (problem == null) JSONObject().put("ok", true) else JSONObject().put("error", problem)
            runJs("window.CleanFrameAndroidReply&&window.CleanFrameAndroidReply(" +
                JSONObject.quote(reply) + "," + JSONObject.quote(json.toString()) + ")")
        }
        HomeGuard.ensureEnabled(activity)
        Thread {
            var helper = HomeGuard.instance
            var waited = 0
            while (helper == null && waited < 6_000) { Thread.sleep(250); waited += 250; helper = HomeGuard.instance }
            if (helper == null) answer(if (helperAllowed()) "The remote helper did not start. Try again in a moment."
                else "Run TV-einrichten.bat on the PC once more – it allows CleanFrame to switch on its remote helper.")
            else helper.learn(target) { problem -> answer(problem) }
        }.start()
        ok()
    }

    /** Whether the remote helper runs and whether CleanFrame may switch it back on by itself. */
    @JavascriptInterface
    fun remoteHelper(): String = guard {
        HomeGuard.ensureEnabled(activity)
        JSONObject().put("running", HomeGuard.instance != null).put("allowed", helperAllowed()).toString()
    }

    private fun helperAllowed() =
        activity.checkSelfPermission("android.permission.WRITE_SECURE_SETTINGS") == PackageManager.PERMISSION_GRANTED

    /**
     * The owner's own input icons: white PNG or WebP files the setup script copies into
     * Android/data/app.cleanframe.tv/files/icons (never bundled in the app). Each comes with the
     * same ink metrics the bundled marks use, so it sits optically like the others.
     */
    @JavascriptInterface
    fun customIcons(): String = guard {
        val out = JSONArray()
        customIconFiles().forEach { (id, file) ->
            val bitmap = BitmapFactory.decodeFile(file.path) ?: return@forEach
            val metrics = inkMetrics(bitmap) ?: return@forEach
            val type = if (file.extension.equals("webp", true)) "webp" else "png"
            out.put(JSONObject().put("id", id)
                .put("name", file.nameWithoutExtension)
                .put("url", "data:image/$type;base64," + Base64.encodeToString(file.readBytes(), Base64.NO_WRAP))
                .put("metrics", metrics))
        }
        out.toString()
    }

    private fun customIconFiles(): List<Pair<String, File>> {
        val dir = activity.getExternalFilesDir("icons") ?: return emptyList()
        return (dir.listFiles() ?: emptyArray())
            .filter { it.isFile && it.length() in 1..MAX_ICON_BYTES && it.extension.lowercase() in setOf("png", "webp") }
            .sortedBy { it.name.lowercase() }
            .mapNotNull { f -> ("c-" + f.nameWithoutExtension.lowercase()).takeIf { CUSTOM_ICON.matches(it) }?.let { it to f } }
            .distinctBy { it.first }
            .take(MAX_CUSTOM_ICONS)
    }

    /** Visible ink of an icon drawn centred into a 240 px square (as scripts/build-icon-metrics.mjs). */
    private fun inkMetrics(source: Bitmap): JSONObject? {
        val n = 240
        val square = Bitmap.createBitmap(n, n, Bitmap.Config.ARGB_8888)
        val k = minOf(n.toFloat() / source.width, n.toFloat() / source.height)
        val w = source.width * k
        val h = source.height * k
        Canvas(square).drawBitmap(source, null, RectF((n - w) / 2, (n - h) / 2, (n + w) / 2, (n + h) / 2), android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG))
        val pixels = IntArray(n * n)
        square.getPixels(pixels, 0, n, 0, 0, n, n)
        square.recycle()
        var left = n; var top = n; var right = -1; var bottom = -1; var ink = 0.0
        for (y in 0 until n) for (x in 0 until n) {
            val alpha = pixels[y * n + x] ushr 24
            ink += alpha / 255.0
            if (alpha > 40) { if (x < left) left = x; if (x > right) right = x; if (y < top) top = y; if (y > bottom) bottom = y }
        }
        if (right < left || bottom < top) return null
        val width = right - left + 1
        val height = bottom - top + 1
        return JSONObject().put("n", n).put("x", left).put("y", top).put("w", width).put("h", height).put("fill", ink / (width * height))
    }

    /** Whether a package is installed and whether the owner can remove it (pre-installed apps cannot). */
    @JavascriptInterface
    fun appState(pkg: String): String = guard {
        if (!PACKAGE.matches(pkg)) return@guard error("Unknown app.")
        val info = installedInfo(pkg)
        JSONObject().put("installed", info != null)
            .put("removable", info != null && info.flags and ApplicationInfo.FLAG_SYSTEM == 0 && pkg != activity.packageName)
            .toString()
    }

    /** Android's own app page: storage, permissions, force stop and, for pre-installed apps, Turn off. */
    @JavascriptInterface
    fun appInfo(pkg: String): String = guard {
        if (!PACKAGE.matches(pkg) || installedInfo(pkg) == null) return@guard error("This app is not installed on the TV.")
        start(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$pkg")))
    }

    /**
     * Opens Android's uninstall confirmation. The answer arrives through CleanFrameAndroidReply once
     * the dialog closes and says whether the package is really gone.
     */
    @JavascriptInterface
    fun uninstall(request: String): String = guard {
        val req = JSONObject(request)
        val reply = req.getString("reply")
        val pkg = req.getString("pkg")
        if (!REPLY.matches(reply) || !PACKAGE.matches(pkg)) return@guard error("Invalid request.")
        val info = installedInfo(pkg) ?: return@guard error("This app is not installed on the TV.")
        if (info.flags and ApplicationInfo.FLAG_SYSTEM != 0 || pkg == activity.packageName)
            return@guard error("This app came with the TV and can only be turned off in App info.")
        val host = activity as? MainActivity ?: return@guard error("The TV could not open this screen.")
        activity.runOnUiThread {
            host.uninstall(pkg) {
                val removed = installedInfo(pkg) == null
                runJs("window.CleanFrameAndroidReply&&window.CleanFrameAndroidReply(" +
                    JSONObject.quote(reply) + "," + JSONObject.quote(JSONObject().put("removed", removed).toString()) + ")")
            }
        }
        ok()
    }

    private fun installedInfo(pkg: String): ApplicationInfo? = try {
        pm.getApplicationInfo(pkg, 0)
    } catch (e: PackageManager.NameNotFoundException) {
        null
    }

    @JavascriptInterface
    fun openHome(): String = guard {
        val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        // Only Google TV's own Home. Other HOME entries (e.g. the system's FallbackHome) are not
        // usable screens. When the setup script has turned Google TV Home off, there is none.
        val target = launcherActivities(null, home.setPackage(GOOGLE_TV_HOME))
            .map { it.activityInfo }
            .firstOrNull() ?: return@guard error("Google TV Home is switched off on this TV.", "Turn it back on with Rueckgaengig.bat.")
        HomeGuard.bypass = true // the user asked for Google TV's Home explicitly
        start(home.setClassName(target.packageName, target.name))
    }

    @JavascriptInterface
    fun openSettings(): String = guard { start(Intent(Settings.ACTION_SETTINGS)) }

    private fun showRename(reply: String, info: TvInputInfo, current: String, fallback: String) {
        var answered = false
        fun answer(json: JSONObject) {
            if (answered) return
            answered = true
            runJs("window.CleanFrameAndroidReply&&window.CleanFrameAndroidReply(" +
                JSONObject.quote(reply) + "," + JSONObject.quote(json.toString()) + ")")
        }
        val field = EditText(activity).apply {
            setText(current)
            setSelectAllOnFocus(true)
            hint = activity.getString(R.string.rename_hint, fallback)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_WORDS
            imeOptions = EditorInfo.IME_ACTION_DONE
            isSingleLine = true
        }
        val dialog = AlertDialog.Builder(activity)
            .setTitle(activity.getString(R.string.rename_title, fallback))
            .setView(field)
            .setPositiveButton(R.string.rename_save) { _, _ ->
                val name = field.text.toString().trim().take(MAX_NAME)
                if (name.isEmpty()) names.edit().remove(info.id).apply()
                else names.edit().putString(info.id, name).apply()
                answer(JSONObject().put("name", nameFor(info) ?: info.loadLabel(activity).toString()))
            }
            .setNegativeButton(R.string.rename_cancel, null)
            .create()
        dialog.setOnDismissListener { answer(JSONObject().put("error", "Rename cancelled.").put("cancelled", true)) }
        dialog.show()
        field.requestFocus()
    }

    /** Own name first, then a name set in the TV's input settings, else none (the label is used). */
    private fun nameFor(info: TvInputInfo): String? =
        names.getString(info.id, null)?.takeIf { it.isNotBlank() }
            ?: info.loadCustomLabel(activity)?.toString()?.takeIf { it.isNotBlank() }

    private fun inputManager(): TvInputManager? =
        activity.getSystemService(Context.TV_INPUT_SERVICE) as? TvInputManager

    /** Physical HDMI ports only: CEC devices behind a port have a parentId and are skipped. */
    private fun hdmiPorts(tim: TvInputManager): List<TvInputInfo> =
        tim.tvInputList.filter { it.type == TvInputInfo.TYPE_HDMI && it.parentId == null && !it.isHidden(activity) }

    @Suppress("DEPRECATION")
    private fun launcherActivities(category: String?, base: Intent? = null): List<ResolveInfo> {
        val intent = base ?: Intent(Intent.ACTION_MAIN).addCategory(category)
        return pm.queryIntentActivities(intent, 0)
    }

    /** Caches a PNG of the app icon, served to the page as /icons/<package>.png. */
    private fun iconPath(pkg: String, info: ResolveInfo): String {
        val file = File(iconDir, "$pkg.png")
        return try {
            val updated = pm.getPackageInfo(pkg, 0).lastUpdateTime
            if (!file.exists() || file.lastModified() < updated) {
                val drawable = info.activityInfo.loadIcon(pm)
                val bitmap = Bitmap.createBitmap(ICON_PX, ICON_PX, Bitmap.Config.ARGB_8888)
                drawable.setBounds(0, 0, ICON_PX, ICON_PX)
                drawable.draw(Canvas(bitmap))
                FileOutputStream(file).use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
                bitmap.recycle()
            }
            "/icons/$pkg.png"
        } catch (e: Exception) {
            ""
        }
    }

    private fun start(intent: Intent): String {
        activity.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        return ok()
    }

    private inline fun guard(block: () -> String): String = try {
        block()
    } catch (e: ActivityNotFoundException) {
        error("The TV could not open this screen.")
    } catch (e: SecurityException) {
        error("The TV did not allow this action.", e.javaClass.simpleName)
    } catch (e: Exception) {
        error("The TV could not complete this action.", e.javaClass.simpleName)
    }

    private fun ok() = JSONObject().put("ok", true).toString()
    private fun error(message: String, detail: String = "") =
        JSONObject().put("error", message).apply { if (detail.isNotEmpty()) put("detail", detail) }.toString()

    private companion object {
        const val GOOGLE_TV_HOME = "com.google.android.apps.tv.launcherx"
        const val ICON_PX = 160
        const val MAX_NAME = 40
        val INPUT_ICONS = setOf("console", "handheld", "hdmi", "pc")
        val CUSTOM_ICON = Regex("^c-[a-z0-9-]{1,32}$")
        const val MAX_CUSTOM_ICONS = 8
        const val MAX_ICON_BYTES = 512L * 1024
        val PACKAGE = Regex("^[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)+$")
        val REPLY = Regex("^r[0-9]{1,9}$")
    }
}
