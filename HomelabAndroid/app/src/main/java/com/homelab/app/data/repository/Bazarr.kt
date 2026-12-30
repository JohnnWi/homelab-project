package com.homelab.app.data.repository

import com.homelab.app.R
import org.json.JSONObject

internal enum class BazarrSection(
    val label: Int,
    val route: String,
) {
    Episodes(R.string.baz_episodes, "episodes/wanted"),
    Movies(R.string.baz_movies, "movies/wanted"),
    Tasks(R.string.baz_tasks, "system/tasks"),
    History(R.string.baz_history, "history"),
    Blacklist(R.string.baz_blacklist, "blacklist"),
}

internal data class BazarrTarget(
    val id: Int,
    val series: Int?,
    val title: String,
) {
    val kind = if (series == null) "movies" else "episodes"
    val query = if (series == null) "radarrid" else "episodeid"
    val ids = mapOf(query to id.toString()) + if (series == null) emptyMap() else mapOf("seriesid" to series.toString())
    val providers = "providers/$kind"
}

internal data class BazarrPage(
    val rows: List<JSONObject>,
    val total: Int,
)

internal data class BazarrAction(
    val route: String,
    val method: String,
    val fields: Map<String, String>,
)

internal fun JSONObject.field(key: String) = if (isNull(key)) "" else optString(key).trim()

internal fun JSONObject.bazarrTarget(movie: Boolean): BazarrTarget? {
    val id = optInt(if (movie) "radarrId" else "sonarrEpisodeId")
    val series = optInt("sonarrSeriesId")
    if (id <= 0 || (!movie && series <= 0)) return null
    return BazarrTarget(id, if (movie) null else series, bazarrTitle().ifBlank { "#$id" })
}

internal fun JSONObject.bazarrTitle() =
    listOf("seriesTitle", "episode_number", "episodeTitle", "title")
        .map { field(it) }
        .filter { it.isNotBlank() }
        .distinct()
        .joinToString(" · ")
