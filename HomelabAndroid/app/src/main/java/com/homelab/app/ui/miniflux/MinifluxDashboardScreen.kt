package com.homelab.app.ui.miniflux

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
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.MinifluxDashboardSnapshot
import com.homelab.app.data.repository.MinifluxPanel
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
import java.text.DateFormat

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MinifluxDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: MinifluxViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.MINIFLUX.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_miniflux),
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
                    MinifluxContent(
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
private fun MinifluxContent(
    data: MinifluxDashboardSnapshot,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
) {
    val formatter = remember { DateFormat.getDateTimeInstance() }

    fun date(value: java.time.Instant?) = value?.let { formatter.format(java.util.Date.from(it)) } ?: "—"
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
                label = stringResource(R.string.miniflux_instance),
            )
        }
        item {
            HomelabPanel(title = stringResource(R.string.miniflux_overview), accent = ServiceType.MINIFLUX.primaryColor) {
                val counters = data.counters.dataOrNull()
                KeyValueRow(stringResource(R.string.miniflux_user), data.profile.username)
                KeyValueRow(
                    stringResource(R.string.miniflux_feeds),
                    data.feeds
                        .dataOrNull()
                        ?.size
                        ?.toString() ?: "—",
                )
                KeyValueRow(
                    stringResource(R.string.miniflux_categories),
                    data.categories
                        .dataOrNull()
                        ?.size
                        ?.toString() ?: "—",
                )
                KeyValueRow(stringResource(R.string.miniflux_unread), counters?.unread?.toString() ?: "—")
                KeyValueRow(stringResource(R.string.miniflux_read), counters?.read?.toString() ?: "—")
            }
        }
        item {
            StatusPanel(R.string.miniflux_feeds, data.feeds) { feeds ->
                if (feeds.isEmpty()) PanelNote(stringResource(R.string.miniflux_empty))
                val unreads = data.counters.dataOrNull()?.unreads
                feeds.forEach { feed ->
                    Text(feed.title, style = MaterialTheme.typography.titleMedium)
                    feed.category?.let { PanelNote(it.title) }
                    val unread = unreads?.getOrDefault(feed.id.toString(), 0L)
                    KeyValueRow(stringResource(R.string.miniflux_unread), unread?.toString() ?: "—")
                    if (feed.parsingErrorCount > 0) {
                        Text(
                            stringResource(R.string.miniflux_errors, feed.parsingErrorCount),
                            color = MaterialTheme.colorScheme.error,
                        )
                    }
                    if (feed.disabled) PanelNote(stringResource(R.string.miniflux_disabled))
                }
            }
        }
        item {
            StatusPanel(R.string.miniflux_entries, data.entries) { page ->
                if (page.entries.isEmpty()) PanelNote(stringResource(R.string.miniflux_empty))
                page.entries.take(10).forEach { entry ->
                    Text(entry.title, style = MaterialTheme.typography.titleMedium)
                    entry.feed?.let { PanelNote(it.title) }
                    PanelNote(date(entry.publishedAt))
                }
            }
        }
    }
}

@Composable
private fun <T> StatusPanel(
    title: Int,
    result: MinifluxPanel<T>,
    content: @Composable (T) -> Unit,
) {
    HomelabPanel(title = stringResource(title), accent = ServiceType.MINIFLUX.primaryColor, contentSpacing = Spacing.xs) {
        when (result) {
            is MinifluxPanel.Available -> content(result.data)
            MinifluxPanel.Forbidden -> PanelNote(stringResource(R.string.error_forbidden))
            MinifluxPanel.Failed -> PanelNote(stringResource(R.string.error_network))
        }
    }
}
