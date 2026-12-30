package com.homelab.app.ui.jellyfin

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.JellyfinDashboardSnapshot
import com.homelab.app.data.repository.JellyfinPanel
import com.homelab.app.data.repository.JellyfinSession
import com.homelab.app.data.repository.dataOrNull
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.labelOf
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.NumberFormat

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun JellyfinDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: JellyfinViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.JELLYFIN.primaryColor

    val busy by viewModel.actionBusy.collectAsStateWithLifecycle()
    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(viewModel) {
        viewModel.actionMessages.collect { snackbar.showSnackbar(it) }
    }

    Scaffold(
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_jellyfin),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchDashboard(forceLoading = false) }, enabled = !isRefreshing && !busy) {
                        if (isRefreshing) {
                            CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = accent)
                        } else {
                            Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        containerColor = MaterialTheme.colorScheme.background,
    ) { paddingValues ->
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .background(servicePageBrush(isThemeDark(), accent))
                    .padding(paddingValues),
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    LoadingScreen()
                }
                is UiState.Error ->
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { viewModel.fetchDashboard(forceLoading = true) },
                    )
                UiState.Offline ->
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                        isOffline = true,
                    )
                is UiState.Success ->
                    JellyfinContent(
                        data = state.data,
                        enabled = !busy && !isRefreshing,
                        onScan = viewModel::refreshLibrary,
                        onPause = viewModel::pauseSession,
                        onResume = viewModel::resumeSession,
                        onStop = viewModel::stopSession,
                        instances = instances,
                        selectedInstanceId = viewModel.instanceId,
                        onInstanceSelected = {
                            viewModel.setPreferredInstance(it.id)
                            onNavigateToInstance(it.id)
                        },
                    )
            }
        }
    }
}

@Composable
private fun JellyfinContent(
    data: JellyfinDashboardSnapshot,
    enabled: Boolean,
    onScan: () -> Unit,
    onPause: (String) -> Unit,
    onResume: (String) -> Unit,
    onStop: (String) -> Unit,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
    val numbers = remember { NumberFormat.getIntegerInstance() }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(Spacing.l),
        verticalArrangement = Arrangement.spacedBy(Spacing.m),
    ) {
        item {
            ServiceInstancePicker(
                instances = instances,
                selectedInstanceId = selectedInstanceId,
                onInstanceSelected = onInstanceSelected,
                label = stringResource(R.string.jellyfin_instance),
            )
        }
        item {
            JellyfinCard(stringResource(R.string.jellyfin_server)) {
                Text(data.info.name ?: stringResource(R.string.service_jellyfin), style = MaterialTheme.typography.titleLarge)
                data.info.version?.let { KeyValueRow(labelOf(R.string.jellyfin_version), it) }
                data.info.operatingSystem?.let { KeyValueRow(labelOf(R.string.jellyfin_os), it) }
            }
        }
        item {
            JellyfinCard(stringResource(R.string.jellyfin_library)) {
                JellyfinPanelContent(data.counts) { counts ->
                    val metrics =
                        listOf(
                            R.string.jellyfin_movies_count to counts.movies,
                            R.string.jellyfin_series_count to counts.series,
                            R.string.jellyfin_episodes_count to counts.episodes,
                            R.string.jellyfin_artists_count to counts.artists,
                            R.string.jellyfin_albums_count to counts.albums,
                            R.string.jellyfin_songs_count to counts.songs,
                            R.string.jellyfin_books_count to counts.books,
                        ).mapNotNull { (label, value) -> value?.let { labelOf(label) to numbers.format(it) } }
                    MetricGrid(metrics)
                }
                Button(onClick = onScan, enabled = enabled) {
                    Text(stringResource(R.string.jellyfin_scan_library))
                }
            }
        }
        val sessions = data.sessions.dataOrNull()
        item {
            JellyfinCard(stringResource(R.string.jellyfin_sessions, sessions?.let { numbers.format(it.size) } ?: "—")) {
                JellyfinPanelContent(data.sessions) { list ->
                    if (list.isEmpty()) {
                        PanelNote(stringResource(R.string.jellyfin_no_sessions))
                    } else {
                        PanelRows(list) { session ->
                            JellyfinSessionRow(session, enabled, if (session.isPaused) onResume else onPause, onStop)
                        }
                    }
                }
            }
        }
        val libraries = data.libraries.dataOrNull()
        item {
            JellyfinCard(stringResource(R.string.jellyfin_libraries, libraries?.let { numbers.format(it.size) } ?: "—")) {
                JellyfinPanelContent(data.libraries) { list ->
                    if (list.isEmpty()) {
                        PanelNote(stringResource(R.string.jellyfin_no_libraries))
                    } else {
                        PanelRows(list) { library ->
                            PanelRow(title = library.name, trailing = { PanelNote(jellyfinCollectionTypeLabel(library.collectionType)) })
                        }
                    }
                }
            }
        }
    }
}

/** What is playing leads the row; who and where follow. An idle session only shows the user. */
@Composable
private fun JellyfinSessionRow(
    session: JellyfinSession,
    enabled: Boolean,
    onToggle: (String) -> Unit,
    onStop: (String) -> Unit,
) {
    val user = session.userName ?: stringResource(R.string.jellyfin_unknown_user)
    val device = listOfNotNull(session.client, session.deviceName).joinToString(" · ")
    val playing = session.nowPlaying
    PanelRow(
        title = playing?.let { listOfNotNull(it.seriesName, it.title).joinToString(" – ") } ?: user,
        detail = if (playing == null) device else listOf(user, device).filter { it.isNotEmpty() }.joinToString(" · "),
        trailing = {
            when {
                playing == null -> StatusBadge(StatusTone.Unknown, stringResource(R.string.jellyfin_idle))
                session.isPaused -> StatusBadge(StatusTone.Info, stringResource(R.string.jellyfin_paused))
                else -> StatusBadge(StatusTone.Ok, stringResource(R.string.jellyfin_playing))
            }
        },
    )
    if (playing != null) {
        Row {
            TextButton(onClick = { onToggle(session.id) }, enabled = enabled) {
                Text(stringResource(if (session.isPaused) R.string.portainer_resume else R.string.portainer_pause))
            }
            TextButton(onClick = { onStop(session.id) }, enabled = enabled) {
                Text(stringResource(R.string.portainer_stop))
            }
        }
    }
}

/** Types introduced by future server versions are shown exactly as the server reports them. */
@Composable
private fun jellyfinCollectionTypeLabel(type: String?): String =
    when (type) {
        null, "unknown" -> stringResource(R.string.jellyfin_type_mixed)
        "movies" -> stringResource(R.string.jellyfin_type_movies)
        "tvshows" -> stringResource(R.string.jellyfin_type_tvshows)
        "music" -> stringResource(R.string.jellyfin_type_music)
        "musicvideos" -> stringResource(R.string.jellyfin_type_musicvideos)
        "trailers" -> stringResource(R.string.jellyfin_type_trailers)
        "homevideos" -> stringResource(R.string.jellyfin_type_homevideos)
        "boxsets" -> stringResource(R.string.jellyfin_type_boxsets)
        "books" -> stringResource(R.string.jellyfin_type_books)
        "photos" -> stringResource(R.string.jellyfin_type_photos)
        "livetv" -> stringResource(R.string.jellyfin_type_livetv)
        "playlists" -> stringResource(R.string.jellyfin_type_playlists)
        "folders" -> stringResource(R.string.jellyfin_type_folders)
        else -> type
    }

@Composable
private fun JellyfinCard(
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    HomelabPanel(title = title, accent = ServiceType.JELLYFIN.primaryColor, contentSpacing = Spacing.xs, content = content)
}

@Composable
private fun <T> JellyfinPanelContent(
    panel: JellyfinPanel<T>,
    content: @Composable (T) -> Unit,
) {
    when (panel) {
        is JellyfinPanel.Available -> content(panel.data)
        JellyfinPanel.Forbidden -> PanelNote(stringResource(R.string.jellyfin_forbidden))
        JellyfinPanel.Failed -> PanelNote(stringResource(R.string.jellyfin_failed))
    }
}
