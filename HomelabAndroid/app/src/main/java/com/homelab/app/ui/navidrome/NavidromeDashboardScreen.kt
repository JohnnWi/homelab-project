package com.homelab.app.ui.navidrome

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.NavidromeDashboardSnapshot
import com.homelab.app.data.repository.NavidromePanel
import com.homelab.app.data.repository.dataOrNull
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NavidromeDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: NavidromeViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.NAVIDROME.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_navidrome),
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
                    IconButton(onClick = { viewModel.fetchDashboard(forceLoading = false) }, enabled = !isRefreshing) {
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
                    NavidromeContent(
                        data = state.data,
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
private fun NavidromeContent(
    data: NavidromeDashboardSnapshot,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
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
                label = stringResource(R.string.navidrome_instance),
            )
        }
        item {
            HomelabPanel(title = stringResource(R.string.navidrome_server), accent = ServiceType.NAVIDROME.primaryColor) {
                KeyValueRow(data.server.type ?: "Navidrome", data.server.serverVersion ?: data.server.version)
            }
        }
        item {
            HomelabPanel(title = stringResource(R.string.navidrome_library), accent = ServiceType.NAVIDROME.primaryColor) {
                data.library.dataOrNull()?.let { library ->
                    KeyValueRow(stringResource(R.string.navidrome_artists), library.artists.toString())
                    KeyValueRow(stringResource(R.string.navidrome_albums), library.albums.toString())
                }
                data.songs.dataOrNull()?.let { count ->
                    KeyValueRow(stringResource(R.string.navidrome_songs), count.toString())
                }
                if (data.library is NavidromePanel.Failed || data.songs is NavidromePanel.Failed) {
                    PanelNote(stringResource(R.string.error_network))
                }
            }
        }
        item {
            StatusPanel(R.string.navidrome_recent, data.recent) { albums ->
                if (albums.isEmpty()) PanelNote(stringResource(R.string.navidrome_empty))
                albums.forEach { album ->
                    Text(album.name, style = MaterialTheme.typography.titleMedium)
                    PanelNote(listOfNotNull(album.artist, album.year).joinToString(" · "))
                }
            }
        }
        item {
            StatusPanel(R.string.navidrome_playing, data.playing) { entries ->
                if (entries.isEmpty()) PanelNote(stringResource(R.string.navidrome_idle))
                entries.forEach { entry ->
                    Text(entry.title, style = MaterialTheme.typography.titleMedium)
                    PanelNote(listOfNotNull(entry.artist, entry.album).joinToString(" · "))
                    KeyValueRow(entry.username, stringResource(R.string.navidrome_ago, entry.minutesAgo))
                }
            }
        }
    }
}

@Composable
private fun <T> StatusPanel(
    title: Int,
    result: NavidromePanel<T>,
    content: @Composable (T) -> Unit,
) {
    HomelabPanel(title = stringResource(title), accent = ServiceType.NAVIDROME.primaryColor, contentSpacing = Spacing.xs) {
        when (result) {
            is NavidromePanel.Available -> content(result.data)
            NavidromePanel.Failed -> PanelNote(stringResource(R.string.error_network))
        }
    }
}
