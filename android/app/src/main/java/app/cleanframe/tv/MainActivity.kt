package app.cleanframe.tv

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.KeyEvent
import android.view.View
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.WebViewAssetLoader
import java.io.File

/**
 * Full-screen shell for the CleanFrame web UI. The page and its assets come from the APK;
 * the only native surface is [TvBridge], exposed as window.CleanFrameAndroid.
 */
class MainActivity : Activity() {
    private lateinit var web: WebView

    @SuppressLint("SetJavaScriptEnabled", "JavascriptInterface")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val iconDir = File(filesDir, "icons").apply { mkdirs() }
        val loader = WebViewAssetLoader.Builder()
            .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(this))
            .addPathHandler("/icons/", WebViewAssetLoader.InternalStoragePathHandler(this, iconDir))
            .build()

        web = WebView(this).apply {
            setBackgroundColor(Color.BLACK)
            isFocusable = true
            isFocusableInTouchMode = true
            overScrollMode = View.OVER_SCROLL_NEVER
            isVerticalScrollBarEnabled = false
            isHorizontalScrollBarEnabled = false
            settings.apply {
                javaScriptEnabled = true
                domStorageEnabled = true // CleanFrame keeps its preferences in localStorage.
                allowFileAccess = false
                allowContentAccess = false
                cacheMode = WebSettings.LOAD_NO_CACHE
                mediaPlaybackRequiresUserGesture = true
                textZoom = 100 // the TV's font-size setting must not resize the 1920x1080 layout
            }
            webViewClient = object : WebViewClient() {
                override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse? =
                    loader.shouldInterceptRequest(request.url)

                // The bridge is only for CleanFrame's own pages.
                override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
                    request.url.host != ORIGIN_HOST
            }
            addJavascriptInterface(TvBridge(this@MainActivity, iconDir) { script -> post { evaluateJavascript(script, null) } }, "CleanFrameAndroid")
        }
        setContentView(web)
        web.loadUrl("https://$ORIGIN_HOST/assets/index.html")
        web.requestFocus()
    }

    /** The remote helper asks for CleanFrame's settings (Settings button pressed on Home). */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getStringExtra(EXTRA_OPEN) == "settings") openSettings()
    }

    private fun openSettings() {
        web.evaluateJavascript("window.CleanFrameRemote&&window.CleanFrameRemote.openSettings()", null)
    }

    /** Android delivers Back to the activity, not the page. Forward it as CleanFrame's Back key. */
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // Settings/Menu reach CleanFrame directly when the remote helper is off.
        if (event.keyCode == KeyEvent.KEYCODE_SETTINGS || event.keyCode == KeyEvent.KEYCODE_MENU) {
            if (event.action == KeyEvent.ACTION_UP) openSettings()
            return true
        }
        if (event.keyCode == KeyEvent.KEYCODE_BACK || event.keyCode == KeyEvent.KEYCODE_ESCAPE) {
            val type = when (event.action) {
                KeyEvent.ACTION_DOWN -> "keydown"
                KeyEvent.ACTION_UP -> "keyup"
                else -> null
            }
            if (type != null) {
                val repeat = event.action == KeyEvent.ACTION_DOWN && event.repeatCount > 0
                web.evaluateJavascript(
                    "(function(){var e=document.createEvent('Event');e.initEvent('$type',true,true);" +
                        "e.keyCode=27;e.repeat=$repeat;document.dispatchEvent(e);})()", null
                )
            }
            return true // A Home app never closes on Back.
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onResume() {
        super.onResume()
        HomeGuard.bypass = false
        HomeGuard.ensureEnabled(this)
        web.onResume()
        web.requestFocus()
    }

    override fun onPause() {
        web.onPause()
        super.onPause()
    }

    override fun onDestroy() {
        web.destroy()
        super.onDestroy()
    }

    companion object {
        const val ORIGIN_HOST = WebViewAssetLoader.DEFAULT_DOMAIN
        const val EXTRA_OPEN = "open"
    }
}
