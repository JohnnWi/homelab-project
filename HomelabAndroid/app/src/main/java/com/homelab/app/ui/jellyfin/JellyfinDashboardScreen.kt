package com.homelab.app.ui.jellyfin

import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.remember
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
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
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.NumberFormat

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun JellyfinDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: JellyfinViewModel = hiltViewModel()
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.JELLYFIN.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_jellyfin),
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchDashboard(forceLoading = false) }, enabled = !isRefreshing) {
                        if (isRefreshing) {
                            CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = accent)
                        } else {
                            Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = MaterialTheme.colorScheme.background)
            )
        },
        containerColor = MaterialTheme.colorScheme.background
    ) { paddingValues ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(paddingValues)
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = accent)
                    }
                }
                is UiState.Error -> ErrorScreen(
                    message = state.message,
                    onRetry = state.retryAction ?: { viewModel.fetchDashboard(forceLoading = true) }
                )
                UiState.Offline -> ErrorScreen(
                    message = stringResource(R.string.error_network),
                    onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                    isOffline = true
                )
                is UiState.Success -> JellyfinContent(
                    data = state.data,
                    instances = instances,
                    selectedInstanceId = viewModel.instanceId,
                    onInstanceSelected = {
                        viewModel.setPreferredInstance(it.id)
                        onNavigateToInstance(it.id)
                    }
                )
            }
        }
    }
}

@Composable
private fun JellyfinContent(
    data: JellyfinDashboardSnapshot,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit
) {
    val numbers = remember { NumberFormat.getIntegerInstance() }

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(20.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            ServiceInstancePicker(
                instances = instances,
                selectedInstanceId = selectedInstanceId,
                onInstanceSelected = onInstanceSelected,
                label = stringResource(R.string.jellyfin_instance)
            )
        }
        item {
            JellyfinCard(stringResource(R.string.jellyfin_server)) {
                Text(data.info.name ?: stringResource(R.string.service_jellyfin), style = MaterialTheme.typography.titleLarge)
                data.info.version?.let { Text(stringResource(R.string.jellyfin_version, it)) }
                data.info.operatingSystem?.let { Text(stringResource(R.string.jellyfin_os, it)) }
            }
        }
        item {
            JellyfinCard(stringResource(R.string.jellyfin_library)) {
                JellyfinPanelContent(data.counts) { counts ->
                    listOf(
                        R.string.jellyfin_movies_count to counts.movies,
                        R.string.jellyfin_series_count to counts.series,
                        R.string.jellyfin_episodes_count to counts.episodes,
                        R.string.jellyfin_artists_count to counts.artists,
                        R.string.jellyfin_albums_count to counts.albums,
                        R.string.jellyfin_songs_count to counts.songs,
                        R.string.jellyfin_books_count to counts.books
                    ).forEach { (label, value) ->
                        if (value != null) Text(stringResource(label, numbers.format(value)))
                    }
                }
            }
        }
        val sessions = data.sessions.dataOrNull()
        item {
            JellyfinSectionTitle(
                stringResource(R.string.jellyfin_sessions, sessions?.let { numbers.format(it.size) } ?: "—")
            )
            JellyfinPanelContent(data.sessions) { list ->
                if (list.isEmpty()) {
                    Text(stringResource(R.string.jellyfin_no_sessions), style = MaterialTheme.typography.bodySmall)
                }
            }
        }
        items(sessions.orEmpty(), key = { "session-${it.id}" }) { session -> JellyfinSessionCard(session) }
        val libraries = data.libraries.dataOrNull()
        item {
            JellyfinSectionTitle(
                stringResource(R.string.jellyfin_libraries, libraries?.let { numbers.format(it.size) } ?: "—")
            )
            JellyfinPanelContent(data.libraries) { list ->
                if (list.isEmpty()) {
                    Text(stringResource(R.string.jellyfin_no_libraries), style = MaterialTheme.typography.bodySmall)
                }
            }
        }
        items(libraries.orEmpty(), key = { "library-${it.id}" }) { library ->
            JellyfinCard(library.name) { Text(jellyfinCollectionTypeLabel(library.collectionType)) }
        }
    }
}

@Composable
private fun JellyfinSessionCard(session: JellyfinSession) {
    JellyfinCard(session.userName ?: stringResource(R.string.jellyfin_unknown_user)) {
        val device = listOfNotNull(session.client, session.deviceName).joinToString(" · ")
        if (device.isNotEmpty()) {
            Text(device, style = MaterialTheme.typography.bodySmall)
        }
        val playing = session.nowPlaying
        if (playing == null) {
            Text(stringResource(R.string.jellyfin_idle))
        } else {
            Text(
                text = listOfNotNull(playing.seriesName, playing.title).joinToString(" – "),
                fontWeight = FontWeight.SemiBold
            )
            Text(
                text = stringResource(if (session.isPaused) R.string.jellyfin_paused else R.string.jellyfin_playing),
                color = ServiceType.JELLYFIN.primaryColor
            )
        }
    }
}

/** Types introduced by future server versions are shown exactly as the server reports them. */
@Composable
private fun jellyfinCollectionTypeLabel(type: String?): String = when (type) {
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
private fun JellyfinSectionTitle(text: String) {
    Text(text, style = MaterialTheme.typography.titleMedium, color = ServiceType.JELLYFIN.primaryColor)
}

@Composable
private fun JellyfinCard(title: String, content: @Composable ColumnScope.() -> Unit) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLow) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            JellyfinSectionTitle(title)
            content()
        }
    }
}

@Composable
private fun <T> JellyfinPanelContent(panel: JellyfinPanel<T>, content: @Composable (T) -> Unit) {
    when (panel) {
        is JellyfinPanel.Available -> content(panel.data)
        JellyfinPanel.Forbidden -> Text(stringResource(R.string.jellyfin_forbidden), style = MaterialTheme.typography.bodySmall)
        JellyfinPanel.Failed -> Text(stringResource(R.string.jellyfin_failed), style = MaterialTheme.typography.bodySmall)
    }
}
