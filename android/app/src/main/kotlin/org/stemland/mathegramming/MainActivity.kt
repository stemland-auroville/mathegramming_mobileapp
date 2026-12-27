package org.stemland.mathegramming

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // A link from the book opens once, not again when the app comes back from
        // the list of recent apps
        val fromRecents = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (fromRecents || savedInstanceState != null) intent.data = null
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger, "org.stemland.mathegramming/web_view"
        )
        channel?.setMethodCallHandler { call, result ->
                val webView = (call.arguments as? Number)
                    ?.let { findWebView(flutterEngine, it.toLong()) }
                when (call.method) {
                    "focus" -> {
                        if (webView != null && !webView.hasFocus()) webView.requestFocus()
                        result.success(null)
                    }
                    "serveAssets" -> result.success(webView?.let(::serveAssets))
                    else -> result.notImplemented()
                }
            }
    }

    /** Returns the address of the editor, or null if this Android is too old. */
    private fun serveAssets(webView: WebView): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return null
        webView.webViewClient = AssetWebViewClient(webView.webViewClient, assets) {
            channel?.invokeMethod("renderGone", null)
        }
        return AssetWebViewClient.EDITOR_URL
    }

    @Suppress("DEPRECATION") // the other overload is for plugins, not for apps
    private fun findWebView(engine: FlutterEngine, id: Long): WebView? =
        WebViewFlutterAndroidExternalApi.getWebView(engine, id)
}
