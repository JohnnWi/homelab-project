package com.homelab.app.ui.gotify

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
import com.homelab.app.data.repository.GotifyDashboardSnapshot
import com.homelab.app.data.repository.GotifyPanel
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
fun GotifyDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: GotifyViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.GOTIFY.primaryColor

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_gotify),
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
                    GotifyContent(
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
private fun GotifyContent(
    data: GotifyDashboardSnapshot,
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
                label = stringResource(R.string.gotify_instance),
            )
        }
        item {
            StatusPanel(R.string.gotify_server, data.server) {
                KeyValueRow(stringResource(R.string.gotify_version), it.version)
                KeyValueRow(stringResource(R.string.gotify_health), it.health)
                KeyValueRow(stringResource(R.string.gotify_database), it.database)
                KeyValueRow(stringResource(R.string.gotify_user), it.user)
            }
        }
        item {
            StatusPanel(R.string.gotify_apps, data.applications) { apps ->
                if (apps.isEmpty()) PanelNote(stringResource(R.string.gotify_empty))
                apps.forEach {
                    Text(it.name, style = MaterialTheme.typography.titleSmall)
                    if (it.description.isNotBlank()) Text(it.description)
                    KeyValueRow(stringResource(R.string.gotify_default), it.defaultPriority?.toString() ?: "—")
                }
            }
        }
        item {
            StatusPanel(R.string.gotify_clients, data.clients) { clients ->
                if (clients.isEmpty()) PanelNote(stringResource(R.string.gotify_empty))
                clients.forEach {
                    Text(it.name, style = MaterialTheme.typography.titleSmall)
                    KeyValueRow(stringResource(R.string.gotify_used), date(it.lastUsed))
                }
            }
        }
        item {
            StatusPanel(R.string.gotify_messages, data.messages) { messages ->
                if (messages.isEmpty()) PanelNote(stringResource(R.string.gotify_empty))
                messages.forEach {
                    Text(it.application, style = MaterialTheme.typography.titleSmall)
                    if (it.title.isNotBlank()) Text(it.title, style = MaterialTheme.typography.titleMedium)
                    Text(it.body)
                    KeyValueRow(stringResource(R.string.gotify_priority), it.priority?.toString() ?: "—")
                    PanelNote(date(it.date))
                }
            }
        }
    }
}

@Composable
private fun <T> StatusPanel(
    title: Int,
    result: GotifyPanel<T>,
    content: @Composable (T) -> Unit,
) {
    HomelabPanel(title = stringResource(title), accent = ServiceType.GOTIFY.primaryColor, contentSpacing = Spacing.xs) {
        when (result) {
            is GotifyPanel.Available -> content(result.data)
            GotifyPanel.Forbidden -> PanelNote(stringResource(R.string.error_forbidden))
            GotifyPanel.Failed -> PanelNote(stringResource(R.string.error_network))
        }
    }
}
