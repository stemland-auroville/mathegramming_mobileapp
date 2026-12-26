package org.stemland.mathegramming

import android.content.res.AssetManager
import android.graphics.Bitmap
import android.net.http.SslError
import android.os.Build
import android.webkit.HttpAuthHandler
import android.webkit.RenderProcessGoneDetail
import android.webkit.SslErrorHandler
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.annotation.RequiresApi
import io.flutter.FlutterInjector
import java.io.ByteArrayInputStream
import java.io.IOException

/**
 * Serves the bundled copy of Snap! to the web view at a fixed address.
 *
 * The web view calls [shouldInterceptRequest] on a thread of its own, so the
 * page loads while Flutter is still busy starting. Everything else goes to
 * [inner], the client of the webview_flutter plugin.
 */
@RequiresApi(Build.VERSION_CODES.O)
class AssetWebViewClient(
    private val inner: WebViewClient,
    private val assets: AssetManager,
    private val onGone: () -> Unit,
) : WebViewClient() {

    override fun shouldInterceptRequest(
        view: WebView,
        request: WebResourceRequest,
    ): WebResourceResponse? {
        // Google reserves this host for apps, so it is never a real website
        if (request.url.host != HOST) return inner.shouldInterceptRequest(view, request)
        val path = request.url.path.orEmpty().trimStart('/')
        return try {
            val key = FlutterInjector.instance().flutterLoader()
                .getLookupKeyForAsset("assets/snap/$path")
            WebResourceResponse(mimeType(path), "utf-8", assets.open(key))
        } catch (_: IOException) {
            WebResourceResponse(
                "text/plain", "utf-8", 404, "Not Found", emptyMap(),
                ByteArrayInputStream(ByteArray(0)),
            )
        }
    }

    private fun mimeType(path: String) = when (path.substringAfterLast('.')) {
        "html" -> "text/html"
        "js" -> "text/javascript"
        "css" -> "text/css"
        "json" -> "application/json"
        "png" -> "image/png"
        "wav" -> "audio/wav"
        else -> "application/octet-stream"
    }

    override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) =
        inner.shouldOverrideUrlLoading(view, request)

    override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) =
        inner.onPageStarted(view, url, favicon)

    override fun onPageFinished(view: WebView, url: String) = inner.onPageFinished(view, url)

    override fun onReceivedError(
        view: WebView,
        request: WebResourceRequest,
        error: WebResourceError,
    ) = inner.onReceivedError(view, request, error)

    override fun onReceivedHttpError(
        view: WebView,
        request: WebResourceRequest,
        response: WebResourceResponse,
    ) = inner.onReceivedHttpError(view, request, response)

    override fun onReceivedHttpAuthRequest(
        view: WebView,
        handler: HttpAuthHandler,
        host: String,
        realm: String,
    ) = inner.onReceivedHttpAuthRequest(view, handler, host, realm)

    override fun onReceivedSslError(view: WebView, handler: SslErrorHandler, error: SslError) =
        inner.onReceivedSslError(view, handler, error)

    override fun doUpdateVisitedHistory(view: WebView, url: String, isReload: Boolean) =
        inner.doUpdateVisitedHistory(view, url, isReload)

    /**
     * The page's process crashed or the system ended it to free memory. Saying
     * that we handle it keeps the app running: Flutter then puts a new web
     * view in place of this one, which cannot be used again.
     */
    override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
        if (!inner.onRenderProcessGone(view, detail)) onGone()
        return true
    }

    companion object {
        private const val HOST = "appassets.androidplatform.net"
        const val EDITOR_URL = "https://$HOST/editor.html"
    }
}
