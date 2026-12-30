package com.homelab.app.ui.media

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.homelab.app.R
import com.homelab.app.data.repository.*
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.Notice
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.trackColor
import com.homelab.app.util.ServiceType
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import org.json.JSONObject

@Composable
internal fun BazarrDashboard(
    instance: ServiceInstance,
    snapshot: MediaArrSnapshot,
    error: String?,
    refreshing: Boolean,
    model: MediaServiceDashboardViewModel,
) {
    var section by remember { mutableStateOf(BazarrSection.Episodes) }
    var movies by remember { mutableStateOf(false) }
    var target by remember { mutableStateOf<BazarrTarget?>(null) }
    var pending by remember { mutableStateOf<JSONObject?>(null) }
    var revision by remember { mutableIntStateOf(0) }
    var offset by remember { mutableIntStateOf(0) }
    var busy by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var done by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val invalid = stringResource(R.string.baz_invalid)
    val kind = if (movies) "movies" else "episodes"
    val split = section == BazarrSection.Blacklist || section == BazarrSection.History
    val selected = target
    val route =
        when {
            selected != null -> "${selected.providers}?${selected.query}=${selected.id}"
            split -> "$kind/${section.route}"
            else -> section.route
        } + if (selected == null && offset > 0) "?start=$offset&length=50" else ""
    var page by remember(route, revision, refreshing) { mutableStateOf<BazarrPage?>(null) }
    var loadError by remember(route, revision, refreshing) { mutableStateOf<String?>(null) }
    val list = rememberLazyListState()
    LaunchedEffect(route, revision, refreshing) {
        if (refreshing) return@LaunchedEffect
        try {
            val result = model.bazarrPage(instance, route)
            page =
                if (selected == null) {
                    result
                } else {
                    result.copy(
                        rows = result.rows.sortedByDescending { it.optDouble("score", 0.0) },
                    )
                }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            loadError = if (e is org.json.JSONException) invalid else e.message ?: invalid
        }
    }
    LaunchedEffect(route) { list.scrollToItem(0) }

    fun navigate(
        next: BazarrSection,
        movie: Boolean = false,
        search: BazarrTarget? = null,
        start: Int = 0,
    ) {
        section = next
        movies = movie
        target = search
        offset = start
        failure = null
        done = false
    }

    fun submit(action: BazarrAction) {
        if (busy || refreshing) return
        busy = true
        failure = null
        done = false
        scope.launch {
            try {
                model.bazarrAction(instance, action)
                target = null
                if (action.method == "DELETE" && page?.rows?.size == 1) offset = 0
                done = true
                revision++
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                failure = e.message ?: invalid
            } finally {
                busy = false
            }
        }
    }

    val enabled = !busy && !refreshing
    pending?.let { row ->
        AlertDialog(
            onDismissRequest = { pending = null },
            title = { Text(stringResource(R.string.baz_confirm)) },
            text = { Text(row.blacklistLabel()) },
            confirmButton = {
                TextButton(enabled = enabled, onClick = {
                    pending = null
                    submit(
                        BazarrAction(
                            "$kind/blacklist",
                            "DELETE",
                            mapOf(
                                "provider" to row.field("provider"),
                                "subs_id" to row.field("subs_id"),
                            ),
                        ),
                    )
                }) { Text(stringResource(R.string.baz_remove), color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = {
                TextButton(onClick = { pending = null }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }

    Column(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
        Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            BazarrSection.values().forEach { tab ->
                FilterChip(
                    section == tab,
                    { navigate(tab) },
                    enabled = enabled,
                    label = { Text(stringResource(tab.label)) },
                )
            }
        }
        if (split) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(false, true).forEach { movie ->
                    FilterChip(
                        movies == movie,
                        { navigate(section, movie) },
                        enabled = enabled,
                        label = { Text(stringResource(if (movie) R.string.baz_film else R.string.baz_tv)) },
                    )
                }
            }
        }
        if (selected != null) {
            TextButton(enabled = enabled, onClick = { navigate(section, start = offset) }) {
                Text(stringResource(R.string.baz_back))
            }
            Text(selected.title, style = MaterialTheme.typography.titleMedium)
        }
        if (busy || (page == null && loadError == null)) {
            LinearProgressIndicator(
                modifier = Modifier.fillMaxWidth(),
                color = ServiceType.BAZARR.primaryColor,
                trackColor = MaterialTheme.colorScheme.surfaceContainerHighest,
            )
        }
        listOfNotNull(error, failure, loadError).forEach {
            Notice(StatusTone.Error, it, Modifier.padding(top = 8.dp))
        }
        if (done) Notice(StatusTone.Ok, stringResource(R.string.baz_done), Modifier.padding(top = 8.dp))
        LazyColumn(
            Modifier.weight(1f),
            state = list,
            verticalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(vertical = 12.dp),
        ) {
            item {
                HomelabPanel(
                    title = snapshot.version?.let { "Bazarr · $it" } ?: "Bazarr",
                    trailing = {
                        IconButton(enabled = enabled, onClick = { revision++ }) {
                            Icon(
                                Icons.Default.Refresh,
                                contentDescription = stringResource(if (loadError == null) R.string.refresh else R.string.retry),
                            )
                        }
                    },
                ) {
                    if (snapshot.metrics.isNotEmpty()) {
                        MetricGrid(
                            snapshot.metrics.map { localizedMetricLabel(it.label) to localizedMetricValue(it) },
                            columns = 2,
                        )
                    }
                    snapshot.warnings.forEach { Notice(StatusTone.Warning, it) }
                }
            }
            page?.let { data ->
                if (data.rows.isEmpty()) {
                    item {
                        StateMessage(icon = Icons.Default.CheckCircle, title = stringResource(R.string.baz_empty))
                    }
                }
                items(data.rows) { row ->
                    PanelCard {
                        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            when {
                                selected != null -> ProviderRow(row, selected, enabled, ::submit)
                                section == BazarrSection.Tasks -> {
                                    Text(row.field("name").ifBlank { row.field("job_id") }, style = MaterialTheme.typography.titleMedium)
                                    StatusMark(
                                        if (row.optBoolean("job_running")) StatusTone.Ok else StatusTone.Unknown,
                                        stringResource(if (row.optBoolean("job_running")) R.string.baz_running else R.string.baz_idle),
                                    )
                                    PanelNote(stringResource(R.string.baz_next, row.field("next_run_time").ifBlank { "—" }))
                                    val id = row.field("job_id")
                                    if (id.isBlank()) {
                                        PanelNote(invalid)
                                    } else {
                                        TextButton(enabled = enabled, onClick = {
                                            submit(BazarrAction("system/tasks", "POST", mapOf("taskid" to id)))
                                        }) { Text(stringResource(R.string.baz_run)) }
                                    }
                                }
                                section == BazarrSection.Blacklist -> {
                                    Text(row.blacklistLabel(), style = MaterialTheme.typography.bodyMedium)
                                    if (row.field("provider").isBlank() || row.field("subs_id").isBlank()) {
                                        PanelNote(invalid)
                                    } else {
                                        TextButton(enabled = enabled, onClick = { pending = row }) {
                                            Text(stringResource(R.string.baz_remove), color = MaterialTheme.colorScheme.error)
                                        }
                                    }
                                }
                                section == BazarrSection.History -> {
                                    Text(row.bazarrTitle(), style = MaterialTheme.typography.titleMedium)
                                    PanelNote(
                                        listOf(
                                            row.field("description"),
                                            row.field("provider"),
                                            row.languageLabel(),
                                            row.field("timestamp"),
                                        ).filter { it.isNotBlank() }.joinToString(" · ").ifBlank { invalid },
                                    )
                                }
                                else ->
                                    WantedRow(row, section == BazarrSection.Movies, enabled, ::submit) {
                                        navigate(section, search = it, start = offset)
                                    }
                            }
                        }
                    }
                }
                if (selected == null) {
                    item {
                        Row {
                            if (offset > 0) {
                                TextButton(enabled = enabled, onClick = { navigate(section, movies) }) {
                                    Text(stringResource(R.string.baz_first))
                                }
                            }
                            val end = offset + data.rows.size
                            if (end < data.total && end > offset) {
                                TextButton(enabled = enabled, onClick = {
                                    navigate(section, movies, start = end)
                                }) { Text(stringResource(R.string.baz_more, end, data.total)) }
                            }
                        }
                    }
                }
            }
        }
    }
}

private fun JSONObject.languageLabel(): String {
    val language = optJSONObject("language") ?: return field("language")
    return language.field("name").ifBlank { language.field("code2") }
}

private fun JSONObject.blacklistLabel() =
    listOf(bazarrTitle(), field("provider"), languageLabel(), field("subs_id"))
        .filter { it.isNotBlank() }
        .joinToString(" · ")

@Composable
private fun WantedRow(
    row: JSONObject,
    movie: Boolean,
    enabled: Boolean,
    submit: (BazarrAction) -> Unit,
    search: (BazarrTarget) -> Unit,
) {
    val target = row.bazarrTarget(movie)
    Text(target?.title ?: row.bazarrTitle(), style = MaterialTheme.typography.titleMedium)
    if (target == null) {
        PanelNote(stringResource(R.string.baz_invalid))
        return
    }
    val missing = row.optJSONArray("missing_subtitles")
    if (missing == null || missing.length() == 0) {
        PanelNote(stringResource(R.string.baz_invalid))
    } else {
        for (index in 0 until missing.length()) {
            val language = missing.optJSONObject(index)
            val code = language?.field("code2").orEmpty()
            if (language == null || code.isBlank()) {
                PanelNote(stringResource(R.string.baz_invalid))
            } else {
                val forced = language.optBoolean("forced")
                val hi = language.optBoolean("hi")
                val label =
                    language.field("name").ifBlank { code } +
                        (if (forced) " · " + stringResource(R.string.baz_forced) else "") + (if (hi) " · HI" else "")
                FilledTonalButton(
                    enabled = enabled,
                    onClick = {
                        submit(
                            BazarrAction(
                                "${target.kind}/subtitles",
                                "PATCH",
                                target.ids +
                                    mapOf(
                                        "language" to code,
                                        "forced" to forced.toString(),
                                        "hi" to hi.toString(),
                                    ),
                            ),
                        )
                    },
                    shape = FieldShape,
                ) { Text(stringResource(R.string.baz_auto, label)) }
            }
        }
    }
    TextButton(enabled = enabled, onClick = { search(target) }) { Text(stringResource(R.string.baz_manual)) }
    Text(
        stringResource(if (movie) R.string.baz_movie_actions else R.string.baz_series_actions),
        style = MaterialTheme.typography.labelMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    Row(Modifier.horizontalScroll(rememberScrollState())) {
        listOf("scan-disk" to R.string.baz_scan, "search-missing" to R.string.baz_missing, "sync" to R.string.baz_sync)
            .forEach { (action, label) ->
                TextButton(enabled = enabled, onClick = {
                    submit(
                        BazarrAction(
                            if (movie) "movies" else "series",
                            "PATCH",
                            (target.ids - "episodeid") + ("action" to action),
                        ),
                    )
                }) { Text(stringResource(label)) }
            }
    }
}

@Composable
private fun ProviderRow(
    row: JSONObject,
    target: BazarrTarget,
    enabled: Boolean,
    submit: (BazarrAction) -> Unit,
) {
    val provider = row.field("provider")
    val subtitle = row.field("subtitle")
    Text("$provider · ${row.languageLabel()} · ${row.field("score")}", style = MaterialTheme.typography.titleMedium)
    PanelNote(row.field("release_info"))
    if (provider.isBlank() || subtitle.isBlank()) {
        PanelNote(stringResource(R.string.baz_invalid))
    } else {
        Button(
            enabled = enabled,
            onClick = {
                submit(
                    BazarrAction(
                        target.providers,
                        "POST",
                        target.ids +
                            mapOf(
                                "provider" to provider,
                                "subtitle" to subtitle,
                                "original_format" to "false",
                                "hi" to row.optBoolean("hearing_impaired").toString(),
                                "forced" to row.optBoolean("forced").toString(),
                            ),
                    ),
                )
            },
            shape = FieldShape,
        ) { Text(stringResource(R.string.baz_download)) }
    }
}
