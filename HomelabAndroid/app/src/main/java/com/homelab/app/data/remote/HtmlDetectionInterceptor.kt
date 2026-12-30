package com.homelab.app.data.remote

import com.homelab.app.util.Logger
import com.homelab.app.util.ServiceType
import com.homelab.app.util.forLogging
import okhttp3.Interceptor
import okhttp3.Response
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class HtmlDetectionInterceptor
    @Inject
    constructor() : Interceptor {
        override fun intercept(chain: Interceptor.Chain): Response {
            val request = chain.request()
            val response = chain.proceed(request)
            // Preserve Crafty auth statuses even when a proxy returns an HTML error page.
            if ((response.code == 401 || response.code == 403) &&
                request.tag(ServiceType::class.java) == ServiceType.CRAFTY_CONTROLLER
            ) {
                return response
            }

            val contentType = response.header("Content-Type")?.lowercase()
            val isHtmlContentType =
                contentType?.contains("text/html") == true ||
                    contentType?.contains("application/xhtml+xml") == true

            val snippet = runCatching { response.peekBody(2048).string() }.getOrNull()
            val looksLikeHtml =
                snippet
                    ?.trimStart()
                    ?.startsWith("<!doctype html", ignoreCase = true) == true ||
                    snippet
                        ?.trimStart()
                        ?.startsWith("<html", ignoreCase = true) == true

            val isJsonContentType = contentType?.contains("application/json") == true

            if (isHtmlContentType || (looksLikeHtml && !isJsonContentType)) {
                val tag = extractServiceTag(request.url.host)
                Logger.w(tag, "HTML response detected for ${request.method} ${request.url.forLogging()}")
                response.close()
                throw HtmlResponseException(
                    url = request.url.forLogging(),
                    statusCode = response.code,
                    contentType = contentType,
                    snippet = snippet,
                )
            }

            return response
        }

        private fun extractServiceTag(host: String): String {
            val parts = host.split(".")
            if (parts.size <= 1 || parts[0].all { it.isDigit() || it == ':' }) return "Network"
            return parts[0].replaceFirstChar { it.uppercase() }
        }
    }
