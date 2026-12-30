package com.homelab.app.ui.immich

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ColumnScope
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
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.ImmichDashboardSnapshot
import com.homelab.app.data.repository.ImmichPanel
import com.homelab.app.data.repository.dataOrNull
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.CapacityMeter
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.labelOf
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ResourceFormatters
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.NumberFormat

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ImmichDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: ImmichViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.IMMICH.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_immich),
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
                    ImmichContent(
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

private const val MAX_ALBUMS = 10

@Composable
private fun ImmichContent(
    data: ImmichDashboardSnapshot,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
    val context = LocalContext.current
    val numbers = remember { NumberFormat.getIntegerInstance() }

    fun count(value: Long): String = numbers.format(value)

    fun bytes(value: Long): String = ResourceFormatters.formatBytes(value.toDouble(), context)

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
                label = stringResource(R.string.immich_instance),
            )
        }
        item {
            ImmichCard(stringResource(R.string.immich_server)) {
                Text(data.version, style = MaterialTheme.typography.titleLarge)
                ImmichPanelContent(data.about) { about ->
                    about.build?.let { KeyValueRow(labelOf(R.string.immich_build), it) }
                    if (about.components.isNotEmpty()) {
                        PanelNote(stringResource(R.string.immich_components, about.components.joinToString(" · ")))
                    }
                }
            }
        }
        item {
            ImmichCard(stringResource(R.string.immich_library)) {
                ImmichPanelContent(data.assets) { assets ->
                    MetricGrid(
                        listOf(
                            labelOf(R.string.immich_photos_count) to count(assets.images),
                            labelOf(R.string.immich_videos_count) to count(assets.videos),
                            labelOf(R.string.immich_total_count) to count(assets.total),
                        ),
                    )
                }
            }
        }
        item {
            ImmichCard(stringResource(R.string.immich_account)) {
                ImmichPanelContent(data.user) { user ->
                    Text(user.name, style = MaterialTheme.typography.titleSmall)
                    val used = user.quotaUsage
                    val quota = user.quotaSize
                    if (used != null) {
                        PanelNote(
                            if (quota != null) {
                                stringResource(R.string.immich_quota, bytes(used), bytes(quota))
                            } else {
                                stringResource(R.string.immich_used, bytes(used))
                            },
                        )
                        if (quota != null && quota > 0) {
                            CapacityMeter(
                                fraction = (used.toDouble() / quota).toFloat(),
                                accent = ServiceType.IMMICH.primaryColor,
                                modifier = Modifier.padding(top = Spacing.xs),
                            )
                        }
                    }
                }
            }
        }
        // Server-wide statistics need an administrator key: without one the panel is simply omitted.
        if (data.server != ImmichPanel.Forbidden) {
            item {
                ImmichCard(stringResource(R.string.immich_server_wide)) {
                    ImmichPanelContent(data.server) { server ->
                        MetricGrid(
                            listOf(
                                labelOf(R.string.immich_photos_count) to count(server.photos),
                                labelOf(R.string.immich_videos_count) to count(server.videos),
                                labelOf(R.string.immich_used) to bytes(server.usage),
                            ),
                        )
                    }
                }
            }
        }
        val users =
            data.server
                .dataOrNull()
                ?.users
                .orEmpty()
        if (users.isNotEmpty()) {
            item {
                ImmichCard(stringResource(R.string.immich_users)) {
                    PanelRows(users) { user ->
                        PanelRow(
                            title = user.name,
                            detail =
                                stringResource(R.string.immich_photos_count, count(user.photos)) + " · " +
                                    stringResource(R.string.immich_videos_count, count(user.videos)),
                            trailing = { Text(bytes(user.usage), style = MaterialTheme.typography.labelLarge) },
                        )
                    }
                }
            }
        }
        val albums = data.albums.dataOrNull()
        item {
            ImmichCard(stringResource(R.string.immich_albums, albums?.let { count(it.size.toLong()) } ?: "—")) {
                ImmichPanelContent(data.albums) { list ->
                    PanelNote(stringResource(if (list.isEmpty()) R.string.immich_no_albums else R.string.immich_top_albums))
                    PanelRows(list.take(MAX_ALBUMS)) { album ->
                        PanelRow(
                            title = album.name,
                            detail = if (album.shared) stringResource(R.string.immich_shared) else null,
                            trailing = { Text(count(album.assetCount), style = MaterialTheme.typography.labelLarge) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ImmichCard(
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    HomelabPanel(title = title, accent = ServiceType.IMMICH.primaryColor, contentSpacing = Spacing.xs, content = content)
}

@Composable
private fun <T> ImmichPanelContent(
    panel: ImmichPanel<T>,
    content: @Composable (T) -> Unit,
) {
    when (panel) {
        is ImmichPanel.Available -> content(panel.data)
        ImmichPanel.Forbidden -> PanelNote(stringResource(R.string.immich_forbidden))
        ImmichPanel.Failed -> PanelNote(stringResource(R.string.immich_failed))
    }
}
