package com.homelab.app.ui.dockmon

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.AutoFixHigh
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.RestartAlt
import androidx.compose.material.icons.filled.Terminal
import androidx.compose.material.icons.filled.Update
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.DockmonContainer
import com.homelab.app.data.repository.DockmonDashboardData
import com.homelab.app.data.repository.DockmonHost
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.flow.collectLatest

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DockmonDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: DockmonViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val selectedHostId by viewModel.selectedHostId.collectAsStateWithLifecycle()
    val containers by viewModel.visibleContainers.collectAsStateWithLifecycle()
    val selectedContainer by viewModel.selectedContainer.collectAsStateWithLifecycle()
    val selectedContainerId by viewModel.selectedContainerId.collectAsStateWithLifecycle()
    val logsState by viewModel.logsState.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val isRunningAction by viewModel.isRunningAction.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }
    val accent = ServiceType.DOCKMON.primaryColor

    LaunchedEffect(Unit) {
        viewModel.messages.collectLatest { message ->
            snackbarHostState.showSnackbar(message)
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_dockmon),
                        style = MaterialTheme.typography.headlineSmall,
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
                            CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                        } else {
                            Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                        }
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        snackbarHost = { SnackbarHost(snackbarHostState) },
        containerColor = MaterialTheme.colorScheme.background,
    ) { paddingValues ->
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .background(dockmonPageBrush(accent))
                    .padding(paddingValues),
        ) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    LoadingScreen()
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = state.retryAction ?: { viewModel.fetchDashboard(forceLoading = true) },
                    )
                }
                UiState.Offline -> {
                    ErrorScreen(
                        message = stringResource(R.string.error_network),
                        onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                        isOffline = true,
                    )
                }
                is UiState.Success -> {
                    DockmonContent(
                        data = state.data,
                        instances = instances,
                        selectedInstanceId = viewModel.instanceId,
                        selectedHostId = selectedHostId,
                        containers = containers,
                        onInstanceSelected = {
                            viewModel.setPreferredInstance(it.id)
                            onNavigateToInstance(it.id)
                        },
                        onHostSelected = viewModel::selectHost,
                        onContainerSelected = viewModel::openContainer,
                    )
                }
            }
        }
    }

    if (selectedContainerId != null) {
        ModalBottomSheet(onDismissRequest = viewModel::closeContainer) {
            DockmonContainerSheet(
                container = selectedContainer,
                logsState = logsState,
                isRunningAction = isRunningAction,
                onRefreshLogs = { viewModel.refreshLogs(forceLoading = true) },
                onRestart = viewModel::restartSelectedContainer,
                onUpdate = viewModel::updateSelectedContainer,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
        }
    }
}

@Composable
private fun DockmonContent(
    data: DockmonDashboardData,
    instances: List<com.homelab.app.domain.model.ServiceInstance>,
    selectedInstanceId: String,
    selectedHostId: String?,
    containers: List<DockmonContainer>,
    onInstanceSelected: (com.homelab.app.domain.model.ServiceInstance) -> Unit,
    onHostSelected: (String?) -> Unit,
    onContainerSelected: (String) -> Unit,
) {
    val accent = ServiceType.DOCKMON.primaryColor
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        item {
            ServiceInstancePicker(
                instances = instances,
                selectedInstanceId = selectedInstanceId,
                onInstanceSelected = onInstanceSelected,
                label = stringResource(R.string.dockmon_instance_label),
            )
        }

        item {
            DockmonHero(data = data)
        }

        item {
            DockmonHostStrip(
                hosts = data.hosts,
                selectedHostId = selectedHostId,
                onHostSelected = onHostSelected,
            )
        }

        if (containers.isEmpty()) {
            item {
                EmptyDockmonCard()
            }
        } else {
            items(containers, key = { it.id }) { container ->
                DockmonContainerCard(
                    container = container,
                    host = data.hosts.firstOrNull { it.id == container.hostId },
                    accent = accent,
                    onClick = { onContainerSelected(container.id) },
                )
            }
        }
    }
}

@Composable
private fun DockmonHero(data: DockmonDashboardData) {
    val accent = ServiceType.DOCKMON.primaryColor
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s), modifier = Modifier.fillMaxWidth()) {
        MetricTile(
            label = stringResource(R.string.dockmon_containers),
            value = "${data.runningContainers}/${data.containers.size}",
            modifier = Modifier.weight(1f),
            icon = Icons.Default.Widgets,
            tint = accent,
        )
        MetricTile(
            label = stringResource(R.string.dockmon_updates),
            value = "${data.updateCount}",
            modifier = Modifier.weight(1f),
            icon = Icons.Default.Update,
            tint = if (data.updateCount > 0) StatusOrange else accent,
        )
        MetricTile(
            label = stringResource(R.string.dockmon_auto_restart),
            value = "${data.autoRestartCount}",
            modifier = Modifier.weight(1f),
            icon = Icons.Default.AutoFixHigh,
            tint = accent,
        )
    }
}

@Composable
private fun DockmonHostStrip(
    hosts: List<DockmonHost>,
    selectedHostId: String?,
    onHostSelected: (String?) -> Unit,
) {
    DockmonCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(R.string.dockmon_hosts),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.weight(1f),
            )
            Text(
                "${hosts.count { it.isOnline }}/${hosts.size}",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
        Spacer(modifier = Modifier.height(12.dp))
        if (hosts.isEmpty()) {
            Text(stringResource(R.string.dockmon_no_hosts), color = MaterialTheme.colorScheme.onSurfaceVariant)
        } else {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                item {
                    FilterChip(
                        selected = selectedHostId == null,
                        onClick = { onHostSelected(null) },
                        label = { Text(stringResource(R.string.dockmon_all_hosts)) },
                    )
                }
                items(hosts, key = { it.id }) { host ->
                    FilterChip(
                        selected = selectedHostId == host.id,
                        onClick = { onHostSelected(host.id) },
                        label = { Text(host.name, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                        leadingIcon = {
                            StatusDot(if (host.isOnline) StatusTone.Ok else StatusTone.Error)
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun DockmonContainerCard(
    container: DockmonContainer,
    host: DockmonHost?,
    accent: Color,
    onClick: () -> Unit,
) {
    DockmonCard(onClick = onClick) {
        Row(verticalAlignment = Alignment.Top) {
            IconTile(
                Icons.Default.Widgets,
                tint = accent,
                size = 40.dp,
                contentDescription = container.status,
            )
            Spacer(modifier = Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = container.name,
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    if (container.updateAvailable) {
                        StatusBadge(StatusTone.Warning, stringResource(R.string.dockmon_update_available))
                    }
                }
                Text(
                    text = container.image,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    StatusMark(
                        if (container.isRunning) StatusTone.Ok else StatusTone.Unknown,
                        if (container.isRunning) stringResource(R.string.dockmon_running) else stringResource(R.string.dockmon_stopped),
                    )
                    if (container.autoRestart) Tag(stringResource(R.string.dockmon_auto_restart))
                    if (host != null) Tag(host.name)
                }
            }
        }
    }
}

@Composable
private fun DockmonContainerSheet(
    container: DockmonContainer?,
    logsState: UiState<String>,
    isRunningAction: Boolean,
    onRefreshLogs: () -> Unit,
    onRestart: () -> Unit,
    onUpdate: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val accent = ServiceType.DOCKMON.primaryColor
    LazyColumn(
        modifier = modifier.fillMaxWidth(),
        contentPadding = PaddingValues(bottom = 28.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            Text(
                text = container?.name ?: stringResource(R.string.dockmon_containers),
                style = MaterialTheme.typography.headlineSmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            if (container != null) {
                Spacer(modifier = Modifier.height(6.dp))
                DetailLine(stringResource(R.string.dockmon_current_image), container.image)
                container.latestImage?.let { DetailLine(stringResource(R.string.dockmon_latest_image), it) }
                container.portsSummary?.let { DetailLine(stringResource(R.string.dockmon_ports), it) }
            }
        }

        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                OutlinedButton(
                    onClick = onRestart,
                    enabled = !isRunningAction && container != null,
                    modifier = Modifier.weight(1f),
                    shape = FieldShape,
                ) {
                    Icon(
                        Icons.Default.RestartAlt,
                        contentDescription = stringResource(R.string.dockmon_restart_container),
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(stringResource(R.string.dockmon_restart_container), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Button(
                    onClick = onUpdate,
                    enabled = !isRunningAction && container != null,
                    modifier = Modifier.weight(1f),
                    shape = FieldShape,
                ) {
                    if (isRunningAction) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp),
                            strokeWidth = 2.dp,
                            color = MaterialTheme.colorScheme.onPrimary,
                        )
                    } else {
                        Icon(
                            Icons.Default.Update,
                            contentDescription = stringResource(R.string.dockmon_update_container),
                            modifier = Modifier.size(18.dp),
                        )
                    }
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(stringResource(R.string.dockmon_update_container), maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }

        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = stringResource(R.string.dockmon_logs),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f),
                )
                IconButton(onClick = onRefreshLogs) {
                    Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh), tint = accent)
                }
            }
        }

        item {
            Surface(
                shape = TileShape,
                color = MaterialTheme.colorScheme.surfaceContainerLowest,
                border = panelBorder(),
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 220.dp, max = 360.dp),
            ) {
                when (logsState) {
                    UiState.Idle, UiState.Loading ->
                        Box(Modifier.fillMaxWidth().height(220.dp), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(color = accent)
                        }
                    is UiState.Error ->
                        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Icon(
                                Icons.Default.Terminal,
                                contentDescription = stringResource(R.string.error),
                                tint = MaterialTheme.colorScheme.error,
                            )
                            Text(logsState.message, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    is UiState.Success ->
                        SelectionContainer {
                            Text(
                                text = logsState.data.ifBlank { stringResource(R.string.no_data) },
                                modifier = Modifier.padding(12.dp),
                                style = MaterialTheme.typography.bodySmall,
                                fontFamily = FontFamily.Monospace,
                                color = MaterialTheme.colorScheme.onSurface,
                            )
                        }
                    UiState.Offline -> Text(stringResource(R.string.error_network), modifier = Modifier.padding(16.dp))
                }
            }
        }
    }
}

@Composable
private fun EmptyDockmonCard() {
    HomelabPanel { PanelNote(stringResource(R.string.dockmon_no_containers)) }
}

@Composable
private fun DockmonCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    PanelCard(modifier = modifier, onClick = onClick) {
        Column(modifier = Modifier.padding(Spacing.l), content = content)
    }
}

@Composable
private fun DetailLine(
    label: String,
    value: String,
) = KeyValueRow(label, value)

@Composable
private fun dockmonPageBrush(accent: Color): Brush = servicePageBrush(isThemeDark(), accent)
