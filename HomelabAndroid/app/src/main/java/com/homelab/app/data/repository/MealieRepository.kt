package com.homelab.app.data.repository

import android.content.Context
import com.homelab.app.R
import com.homelab.app.data.remote.TlsClientSelector
import com.homelab.app.util.ServiceType
import dagger.hilt.android.qualifiers.ApplicationContext
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneOffset
import javax.inject.Inject
import javax.inject.Singleton

sealed interface MealiePanel<out T> {
    data class Available<out T>(
        val data: T,
    ) : MealiePanel<T>

    data object Forbidden : MealiePanel<Nothing>

    data object Failed : MealiePanel<Nothing>
}

fun <T> MealiePanel<T>.dataOrNull(): T? = (this as? MealiePanel.Available<T>)?.data

data class MealieStatistics(
    val totalRecipes: Int,
    val totalUsers: Int,
    val totalCategories: Int,
    val totalTags: Int,
    val totalTools: Int,
)

data class MealieRecipe(
    val name: String,
    val category: String?,
    val rating: Double?,
    val dateAdded: Instant?,
    val createdAt: Instant?,
)

data class MealieSummary(
    val version: String?,
    val statistics: MealieStatistics,
)

data class MealieDashboardSnapshot(
    val statistics: MealiePanel<MealieStatistics>,
    val recent: MealiePanel<List<MealieRecipe>>,
    val today: MealiePanel<List<String>>,
)

private fun JsonObject.text(key: String) =
    (get(key) as? JsonPrimitive)
        ?.takeIf { it.isString }
        ?.contentOrNull
        ?.trim()
        ?.ifEmpty { null }

internal fun parseMealieUser(response: JsonElement) =
    with(response.jsonObject) {
        requireNotNull(text("username") ?: text("fullName") ?: text("email"))
    }

internal fun parseMealieVersion(response: JsonElement) = response.jsonObject.text("version")

internal fun parseMealieStatistics(response: JsonElement) =
    with(response.jsonObject) {
        MealieStatistics(
            getValue("totalRecipes").jsonPrimitive.int,
            getValue("totalUsers").jsonPrimitive.int,
            getValue("totalCategories").jsonPrimitive.int,
            getValue("totalTags").jsonPrimitive.int,
            getValue("totalTools").jsonPrimitive.int,
        )
    }

// Use UTC for zone-less values so sorting is independent of the device time zone.
private fun mealieDate(value: String?): Instant? {
    val iso = value?.replace(' ', 'T') ?: return null
    return runCatching { OffsetDateTime.parse(iso).toInstant() }.getOrNull()
        ?: runCatching { LocalDateTime.parse(iso).toInstant(ZoneOffset.UTC) }.getOrNull()
        ?: runCatching { LocalDate.parse(iso).atStartOfDay().toInstant(ZoneOffset.UTC) }.getOrNull()
}

internal fun parseMealieRecipes(response: JsonElement) =
    response.jsonObject
        .getValue("items")
        .jsonArray
        .map { element ->
            val item = element.jsonObject
            val category = (item["recipeCategory"] as? JsonArray)?.firstOrNull() as? JsonObject
            MealieRecipe(
                requireNotNull(item.text("name")),
                category?.text("name"),
                (item["rating"] as? JsonPrimitive)?.doubleOrNull?.takeIf { it.isFinite() },
                mealieDate(item.text("dateAdded")),
                mealieDate(item.text("createdAt")),
            )
        }.sortedWith(
            compareByDescending<MealieRecipe> { it.dateAdded ?: it.createdAt }.thenByDescending { it.createdAt },
        ).take(10)

internal fun parseMealieMeals(response: JsonElement) =
    response.jsonArray.mapNotNull {
        val meal = it.jsonObject
        meal.text("title") ?: (meal["recipe"] as? JsonObject)?.text("name") ?: meal.text("text")
    }

@Singleton
class MealieRepository
    @Inject
    constructor(
        private val instances: ServiceInstancesRepository,
        private val tls: TlsClientSelector,
        private val json: Json,
        @param:ApplicationContext private val context: Context,
    ) {
        private class HttpStatusException(
            val code: Int,
            message: String,
        ) : IllegalStateException(message)

        private inner class Server(
            private val client: OkHttpClient,
            private val root: HttpUrl,
            private val token: String,
        ) {
            fun request(path: String): JsonElement {
                val endpoint =
                    root
                        .newBuilder()
                        .query(null)
                        .fragment(null)
                        .encodedPath(root.encodedPath.trimEnd('/') + "/api/" + path)
                        .apply {
                            if (path == "recipes") {
                                addQueryParameter("page", "1")
                                addQueryParameter("perPage", "10")
                                addQueryParameter("orderBy", "created_at")
                                addQueryParameter("orderDirection", "desc")
                            }
                        }.build()
                val request =
                    Request
                        .Builder()
                        .url(endpoint)
                        .header("Authorization", "Bearer $token")
                        .header("Accept", "application/json")
                        .build()
                return client.newCall(request).execute().use { response ->
                    if (response.code != 200) {
                        val message =
                            when (response.code) {
                                401, 403 -> R.string.error_invalid_credentials
                                else -> R.string.error_network
                            }
                        throw HttpStatusException(response.code, context.getString(message))
                    }
                    try {
                        json.parseToJsonElement(response.body?.string().orEmpty())
                    } catch (_: kotlinx.serialization.SerializationException) {
                        error(context.getString(R.string.error_parsing))
                    }
                }
            }
        }

        private fun <T> panel(read: () -> T): MealiePanel<T> =
            try {
                MealiePanel.Available(read())
            } catch (e: CancellationException) {
                throw e
            } catch (e: HttpStatusException) {
                if (e.code == 403) MealiePanel.Forbidden else MealiePanel.Failed
            } catch (_: Exception) {
                MealiePanel.Failed
            }

        suspend fun authenticate(
            url: String,
            apiKey: String,
            fallbackUrl: String?,
            allowSelfSigned: Boolean,
        ) {
            withServer(url, apiKey, fallbackUrl, allowSelfSigned) { _ -> }
        }

        suspend fun getDashboard(instanceId: String): MealieDashboardSnapshot =
            withInstance(instanceId) { server ->
                val statistics = async { panel { parseMealieStatistics(server.request("households/statistics")) } }
                val recent = async { panel { parseMealieRecipes(server.request("recipes")) } }
                val today = async { panel { parseMealieMeals(server.request("households/mealplans/today")) } }
                MealieDashboardSnapshot(statistics.await(), recent.await(), today.await())
            }

        suspend fun getSummary(instanceId: String): MealieSummary =
            withInstance(instanceId) { server ->
                val version = async { panel { parseMealieVersion(server.request("app/about")) } }
                val statistics = parseMealieStatistics(server.request("households/statistics"))
                MealieSummary(version.await().dataOrNull(), statistics)
            }

        private suspend fun <T> withInstance(
            instanceId: String,
            read: suspend CoroutineScope.(Server) -> T,
        ): T {
            val instance = requireNotNull(instances.getInstance(instanceId))
            require(instance.type == ServiceType.MEALIE)
            return withServer(instance.url, instance.apiKey.orEmpty(), instance.fallbackUrl, instance.allowSelfSigned, read)
        }

        /** Runs [read] on the first URL whose authorization endpoint, which requires a valid key, answers correctly. */
        private suspend fun <T> withServer(
            url: String,
            apiKey: String,
            fallback: String?,
            allowSelfSigned: Boolean,
            read: suspend CoroutineScope.(Server) -> T,
        ): T =
            withContext(Dispatchers.IO) {
                val key = apiKey.trim()
                require(key.isNotEmpty() && key.all { it.code in 33..126 }) { context.getString(R.string.login_error_api_key_required) }
                val client =
                    tls
                        .forAllowSelfSigned(allowSelfSigned)
                        .newBuilder()
                        .followRedirects(false)
                        .build()
                var failure: Exception? = null
                for (base in listOfNotNull(url, fallback).map { it.trim() }.filter { it.isNotBlank() }.distinct()) {
                    val connection =
                        try {
                            val server = Server(client, (if ("://" in base) base else "https://$base").toHttpUrl(), key)
                            val response = server.request("users/self")
                            runCatching { parseMealieUser(response) }.getOrNull()
                                ?: error(context.getString(R.string.error_parsing))
                            server
                        } catch (e: CancellationException) {
                            throw e
                        } catch (e: Exception) {
                            failure = e
                            null
                        }
                    if (connection != null) return@withContext read(connection)
                }
                throw failure ?: IllegalArgumentException(context.getString(R.string.login_error_url_required))
            }
    }
