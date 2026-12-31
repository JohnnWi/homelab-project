package com.homelab.app.data.repository

import com.homelab.app.data.remote.TlsClientSelector
import io.mockk.mockk
import kotlinx.serialization.json.Json
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import retrofit2.Retrofit
import retrofit2.converter.kotlinx.serialization.asConverterFactory

internal class RepositoryFixtures(
    private val routes: Map<String, String?> = emptyMap(),
) {
    val json = Json { ignoreUnknownKeys = true }
    val requests = mutableListOf<Request>()
    private val responses = ArrayDeque<() -> FixtureResponse>()
    private val mediaType = "application/json".toMediaType()

    private data class FixtureResponse(
        val status: Int,
        val body: String,
        val headers: List<Pair<String, String>> = emptyList(),
    )

    fun enqueue(
        body: String,
        status: Int = 200,
        headers: List<Pair<String, String>> = emptyList(),
    ) {
        responses.addLast { FixtureResponse(status, body, headers) }
    }

    fun enqueueDisconnect() {
        responses.addLast { throw java.io.IOException("offline") }
    }

    val client =
        OkHttpClient
            .Builder()
            .addInterceptor { chain ->
                val request = chain.request()
                synchronized(requests) { requests.add(request) }
                val fixture =
                    if (routes.isEmpty()) {
                        responses.removeFirst()()
                    } else {
                        val payload = routes.getValue(request.url.encodedPath)
                        if (payload == null) FixtureResponse(503, "{}") else FixtureResponse(200, payload)
                    }
                Response
                    .Builder()
                    .request(request)
                    .protocol(Protocol.HTTP_1_1)
                    .code(fixture.status)
                    .message("Fixture")
                    .apply { fixture.headers.forEach { (name, value) -> addHeader(name, value) } }
                    .body(fixture.body.toResponseBody(mediaType))
                    .build()
            }.build()

    val retrofit: Retrofit =
        Retrofit
            .Builder()
            .baseUrl("https://lab.invalid/")
            .client(client)
            .addConverterFactory(json.asConverterFactory(mediaType))
            .build()

    val tls by lazy { TlsClientSelector(mockk(), client, client) }
}
