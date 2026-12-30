package com.homelab.app.data.remote

import com.homelab.app.data.repository.ServiceInstancesRepository
import kotlinx.coroutines.runBlocking
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.Interceptor
import okhttp3.Response
import javax.inject.Inject
import javax.inject.Singleton

@Singleton
class SmartFallbackInterceptor
    @Inject
    constructor(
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

            // Routing definitivo (decisione E-01): un solo percorso, nessun
            // rilevamento della rete Wi-Fi. Se l'istanza ha un URL di fallback,
            // quello e l'indirizzo raggiungibile da ovunque e viene usato
            // sempre; altrimenti si usa l'URL dell'istanza.
            val primaryUrl = connection.url.toHttpUrlOrNull()
            val fallbackUrl = connection.fallbackUrl?.toHttpUrlOrNull()

            val targetHost = fallbackUrl ?: primaryUrl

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

            return chain.proceed(request)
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
    }
