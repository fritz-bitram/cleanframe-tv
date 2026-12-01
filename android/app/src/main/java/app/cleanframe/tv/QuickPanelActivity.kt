package app.cleanframe.tv

import android.app.Activity
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.StateListDrawable
import android.media.tv.TvContract
import android.media.tv.TvInputInfo
import android.media.tv.TvInputManager
import android.os.Bundle
import android.provider.Settings
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * The Settings button while another app or an HDMI input is on screen: a panel on the right half
 * with Picture, Sound, the HDMI inputs and the full settings, as Google TV's own panel offered
 * before its Home was switched off. The app underneath stays visible.
 */
class QuickPanelActivity : Activity() {
    private lateinit var list: LinearLayout

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val metrics = resources.displayMetrics
        window.setGravity(Gravity.END or Gravity.TOP)
        window.setLayout((metrics.widthPixels * 0.42f).toInt(), WindowManager.LayoutParams.MATCH_PARENT)
        window.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))

        val panel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = GradientDrawable().apply {
                setColor(0xF2121416.toInt())
                cornerRadii = floatArrayOf(dp(28f), dp(28f), 0f, 0f, 0f, 0f, dp(28f), dp(28f))
            }
            setPadding(dp(40), dp(44), dp(32), dp(28))
        }
        panel.addView(TextView(this).apply {
            text = "Settings"
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 30f)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            letterSpacing = -0.02f
            setPadding(dp(16), 0, 0, dp(20))
        })
        list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        panel.addView(ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            isFocusable = false
            addView(list)
        }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        setContentView(panel)
        build()
    }

    private fun build() {
        list.removeAllViews()
        row("Picture", "Picture mode, brightness, colour") { openPage(PICTURE) }
        row("Sound", "Sound mode, speakers, audio output") { openPage(SOUND) }
        val inputs = hdmiInputs()
        if (inputs.isNotEmpty()) {
            section("Inputs")
            inputs.forEach { (info, name) ->
                val label = info.loadLabel(this).toString()
                row(name, if (name == label) "" else label) { switchTo(info) }
            }
        }
        section("More")
        row("All settings", "Network, apps, remotes, system") { launch(Intent(Settings.ACTION_SETTINGS)) }
        row("CleanFrame", "Home screen, wallpaper, remote buttons") {
            launch(Intent(this, MainActivity::class.java).putExtra(MainActivity.EXTRA_OPEN, "settings")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        }
        list.getChildAt(0)?.requestFocus()
    }

    private fun section(title: String) {
        list.addView(TextView(this).apply {
            text = title
            setTextColor(0x99FFFFFF.toInt())
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
            setPadding(dp(16), dp(22), 0, dp(8))
        })
    }

    private fun row(title: String, detail: String, action: () -> Unit) {
        val ink = ColorStateList(arrayOf(intArrayOf(android.R.attr.state_focused), intArrayOf()), intArrayOf(0xFF15171A.toInt(), Color.WHITE))
        val mute = ColorStateList(arrayOf(intArrayOf(android.R.attr.state_focused), intArrayOf()), intArrayOf(0xB315171A.toInt(), 0x99FFFFFF.toInt()))
        val item = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            isFocusable = true
            isClickable = true
            minimumHeight = dp(60)
            gravity = Gravity.CENTER_VERTICAL
            setPadding(dp(16), dp(10), dp(16), dp(10))
            background = StateListDrawable().apply {
                addState(intArrayOf(android.R.attr.state_focused), GradientDrawable().apply { setColor(Color.WHITE); cornerRadius = dp(14f) })
                addState(intArrayOf(), ColorDrawable(Color.TRANSPARENT))
            }
            setOnClickListener { action() }
        }
        item.addView(TextView(this).apply {
            text = title
            setTextColor(ink)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 19f)
            typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
            isDuplicateParentStateEnabled = true
            maxLines = 1
        })
        if (detail.isNotEmpty()) item.addView(TextView(this).apply {
            text = detail
            setTextColor(mute)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 13f)
            isDuplicateParentStateEnabled = true
            maxLines = 1
        })
        list.addView(item, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT).apply { bottomMargin = dp(4) })
    }

    /** The TV's own picture or sound page: TCL's page if it can be found, else Display & sound, else all settings. */
    private fun openPage(kind: Page) {
        val candidates = mutableListOf<Intent>()
        findOwnPage(kind)?.let { candidates.add(Intent().setComponent(it)) }
        kind.actions.forEach { candidates.add(Intent(it)) }
        candidates.add(Intent(Settings.ACTION_SETTINGS))
        for (intent in candidates) {
            if (intent.component == null && packageManager.resolveActivity(intent, 0) == null) continue
            if (launch(intent, quiet = true)) {
                GuardLog.write(this, "Einstellungsseite ${kind.name}: ${intent.component?.flattenToShortString() ?: intent.action}")
                return
            }
        }
    }

    /** An exported picture/sound activity in the TV maker's settings app, shortest name first. */
    private fun findOwnPage(kind: Page): ComponentName? {
        for (pkg in SETTINGS_PACKAGES) {
            val activities = try {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(pkg, PackageManager.GET_ACTIVITIES).activities
            } catch (e: PackageManager.NameNotFoundException) {
                null
            } ?: continue
            val best = activities.filter { it.exported && it.enabled && it.permission == null }
                .map { it.name }
                .filter { name -> val simple = name.substringAfterLast('.'); kind.match.containsMatchIn(simple) && !SKIP.containsMatchIn(simple) }
                .minByOrNull { it.substringAfterLast('.').length }
            if (best != null) return ComponentName(pkg, best)
        }
        return null
    }

    private fun hdmiInputs(): List<Pair<TvInputInfo, String>> {
        val tim = getSystemService(Context.TV_INPUT_SERVICE) as? TvInputManager ?: return emptyList()
        val names = getSharedPreferences("input-names", Context.MODE_PRIVATE)
        return try {
            tim.tvInputList.filter { it.type == TvInputInfo.TYPE_HDMI && it.parentId == null && !it.isHidden(this) }
                .filter { tim.getInputState(it.id) != TvInputManager.INPUT_STATE_DISCONNECTED }
                .map { info ->
                    info to (names.getString(info.id, null)?.takeIf { it.isNotBlank() }
                        ?: info.loadCustomLabel(this)?.toString()?.takeIf { it.isNotBlank() }
                        ?: info.loadLabel(this).toString())
                }
        } catch (e: Exception) {
            emptyList()
        }
    }

    private fun switchTo(info: TvInputInfo) {
        launch(Intent(Intent.ACTION_VIEW, TvContract.buildChannelUriForPassthroughInput(info.id)))
    }

    private fun launch(intent: Intent, quiet: Boolean = false): Boolean = try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
        true
    } catch (e: Exception) {
        if (!quiet) GuardLog.write(this, "Panel: ${intent.component ?: intent.action} abgelehnt (${e.javaClass.simpleName})")
        false
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        if (keyCode == KeyEvent.KEYCODE_SETTINGS || keyCode == KeyEvent.KEYCODE_MENU) { finish(); return true }
        return super.onKeyDown(keyCode, event)
    }

    override fun onResume() { super.onResume(); showing = true; current = java.lang.ref.WeakReference(this) }
    override fun onPause() { showing = false; super.onPause() }

    /** Leaving the panel (Home, another app) closes it instead of leaving it behind. */
    override fun onUserLeaveHint() { finish() }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()
    private fun dp(v: Float) = v * resources.displayMetrics.density

    enum class Page(val match: Regex, val actions: List<String>) {
        PICTURE(Regex("^(Tcl)?Pic(ture)?(Setting|Settings|Menu|Main)?(Activity)?$", RegexOption.IGNORE_CASE),
            listOf("android.settings.DISPLAY_SETTINGS")),
        SOUND(Regex("^(Tcl)?(Sound|Audio)(Setting|Settings|Menu|Main)?(Activity)?$", RegexOption.IGNORE_CASE),
            listOf("android.settings.SOUND_SETTINGS", "android.settings.DISPLAY_SETTINGS")),
    }

    companion object {
        private val PICTURE = Page.PICTURE
        private val SOUND = Page.SOUND
        private val SETTINGS_PACKAGES = listOf("com.tcl.settings", "com.tcl.tvsettings")
        private val SKIP = Regex("advanced|expert|reset|restore|test|factory|debug|calibr|dialog|guide", RegexOption.IGNORE_CASE)

        /** True while the panel is on screen (the Settings button then closes it). */
        @Volatile
        var showing = false
        private var current: java.lang.ref.WeakReference<QuickPanelActivity>? = null

        fun close() { current?.get()?.let { it.runOnUiThread { it.finish() } } }

        fun open(context: Context) {
            context.startActivity(Intent(context, QuickPanelActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}
