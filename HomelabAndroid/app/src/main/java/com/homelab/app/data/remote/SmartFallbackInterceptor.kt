package com.homelab.app.data.remote

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import com.homelab.app.data.local.SettingsManager
import com.homelab.app.data.repository.ServiceInstancesRepository
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor
import okhttp3.Response
import java.io.IOException
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class SmartFallbackInterceptor
    @Inject
    constructor(
        @param:ApplicationContext private val context: Context,
        private val settingsManager: SettingsManager,
        private val serviceInstancesRepository: ServiceInstancesRepository,
    ) : Interceptor {
        override fun intercept(chain: Interceptor.Chain): Response {
            var request = chain.request()

            val instanceIdHeader = request.header("X-Homelab-Instance-Id")
            val bypassHeader = request.header("X-Homelab-Bypass")

            if (bypassHeader == "true" || instanceIdHeader.isNullOrBlank()) {
                return chain.proceed(request)
            }

            val connection =
                runBlocking { serviceInstancesRepository.getInstance(instanceIdHeader) }
                    ?: return chain.proceed(request)

            val configuredSsid = runBlocking { settingsManager.internalSsid.first() }
            val isConnectedToHomeWifi = isHomeWifi(configuredSsid)

            // 3. Logica di Routing Primaria (Internal vs External)
            val primaryUrl = connection.url.toHttpUrlOrNull()
            val fallbackUrl = connection.fallbackUrl?.toHttpUrlOrNull()

            val targetHost = if (isConnectedToHomeWifi || fallbackUrl == null) primaryUrl else fallbackUrl

            if (targetHost != null && primaryUrl != null) {
                val newUrl =
                    rewriteUrl(
                        originalUrl = request.url,
                        sourceBase = primaryUrl,
                        targetBase = targetHost,
                    )

                request =
                    request
                        .newBuilder()
                        .url(newUrl)
                        .build()
            }

            // A lost response can mean the migration is already queued. Neither fallback
            // nor OkHttp transport recovery may replay the submission.
            if (request.header("X-Homelab-Service") == "Proxmox" &&
                request.method == "POST" && request.url.encodedPath.endsWith("/migrate")
            ) {
                val body = requireNotNull(request.body)
                val oneShot =
                    object : okhttp3.RequestBody() {
                        override fun contentType() = body.contentType()

                        override fun contentLength() = body.contentLength()

                        override fun writeTo(sink: okio.BufferedSink) = body.writeTo(sink)

                        override fun isOneShot() = true
                    }
                return chain.proceed(request.newBuilder().post(oneShot).build())
            }

            if (request.method !in setOf("GET", "HEAD", "OPTIONS") ||
                !isConnectedToHomeWifi || primaryUrl == null || fallbackUrl == null
            ) {
                return chain.proceed(request)
            }

            val response =
                try {
                    chain.proceed(request)
                } catch (e: IOException) {
                    if (e is HtmlResponseException) throw e
                    null
                }
            if (response != null && response.code !in 500..504) return response
            response?.close()

            val fbUrl = rewriteUrl(request.url, primaryUrl, fallbackUrl)
            return chain.proceed(request.newBuilder().url(fbUrl).build())
        }

        private fun rewriteUrl(
            originalUrl: HttpUrl,
            sourceBase: HttpUrl,
            targetBase: HttpUrl,
        ): HttpUrl {
            val relativePath =
                extractRelativePath(
                    requestPath = originalUrl.encodedPath,
                    sourceBasePath = sourceBase.encodedPath,
                )

            return originalUrl
                .newBuilder()
                .scheme(targetBase.scheme)
                .host(targetBase.host)
                .port(targetBase.port)
                .encodedPath(joinPaths(targetBase.encodedPath, relativePath))
                .build()
        }

        private fun extractRelativePath(
            requestPath: String,
            sourceBasePath: String,
        ): String {
            val normalizedBase = normalizeBasePath(sourceBasePath)
            return when {
                normalizedBase.isEmpty() -> requestPath
                requestPath == normalizedBase -> "/"
                requestPath.startsWith("$normalizedBase/") -> requestPath.removePrefix(normalizedBase)
                else -> requestPath
            }
        }

        private fun joinPaths(
            basePath: String,
            relativePath: String,
        ): String {
            val normalizedBase = normalizeBasePath(basePath)
            val normalizedRelative =
                when {
                    relativePath.isBlank() || relativePath == "/" -> ""
                    relativePath.startsWith("/") -> relativePath
                    else -> "/$relativePath"
                }
            return (normalizedBase + normalizedRelative).ifBlank { "/" }
        }

        private fun normalizeBasePath(path: String): String {
            if (path.isBlank() || path == "/") return ""
            return path.removeSuffix("/")
        }

        private fun isHomeWifi(configuredSsid: String?): Boolean {
            if (configuredSsid.isNullOrBlank()) return false

            val connectivityManager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
            val network = connectivityManager.activeNetwork ?: return false
            val capabilities = connectivityManager.getNetworkCapabilities(network) ?: return false

            if (capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)) {
                val info = capabilities.transportInfo as? android.net.wifi.WifiInfo
                val currentSsid = info?.ssid?.replace("\"", "")
                return currentSsid == configuredSsid
            }
            return false
        }
    }
