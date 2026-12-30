package com.homelab.app.ui.komodo

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.CloudQueue
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.Inventory2
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.RestartAlt
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.repository.KomodoContainerSummary
import com.homelab.app.data.repository.KomodoDashboardData
import com.homelab.app.data.repository.KomodoResourceSummary
import com.homelab.app.data.repository.KomodoStackAction
import com.homelab.app.data.repository.KomodoStackDetail
import com.homelab.app.data.repository.KomodoStackItem
import com.homelab.app.data.repository.KomodoStackService
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.TileCard
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePageBrush
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun KomodoDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: KomodoViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val stacksState by viewModel.stacksState.collectAsStateWithLifecycle()
    val stackDetailState by viewModel.stackDetailState.collectAsStateWithLifecycle()
    val isRunningStackAction by viewModel.isRunningStackAction.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val accent = ServiceType.KOMODO.primaryColor
    val snackbarHostState = remember { SnackbarHostState() }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val scope = rememberCoroutineScope()
    var showStacksSheet by remember { mutableStateOf(false) }
    val actionCompleted = stringResource(R.string.komodo_action_completed)

    LaunchedEffect(Unit) {
        viewModel.events.collect { event ->
            when (event) {
                is KomodoUiEvent.StackActionSucceeded -> snackbarHostState.showSnackbar(actionCompleted)
                is KomodoUiEvent.StackActionFailed -> snackbarHostState.showSnackbar(event.message)
            }
        }
    }

    Scaffold(
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_komodo),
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
        containerColor = MaterialTheme.colorScheme.background,
    ) { paddingValues ->
        Box(
            modifier =
                Modifier
                    .fillMaxSize()
                    .background(komodoPageBrush(accent))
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
                    KomodoContent(
                        data = state.data,
                        instances = instances,
                        selectedInstanceId = viewModel.instanceId,
                        onInstanceSelected = {
                            viewModel.setPreferredInstance(it.id)
                            onNavigateToInstance(it.id)
                        },
                        onStacksClicked = {
                            showStacksSheet = true
                            viewModel.loadStacks()
                        },
                    )
                }
            }
        }

        if (showStacksSheet) {
            ModalBottomSheet(
                onDismissRequest = {
                    showStacksSheet = false
                    viewModel.clearStackDetail()
                },
                sheetState = sheetState,
                containerColor = MaterialTheme.colorScheme.surface,
            ) {
                KomodoStacksSheet(
                    stacksState = stacksState,
                    detailState = stackDetailState,
                    isRunningAction = isRunningStackAction,
                    onBackToList = { viewModel.clearStackDetail() },
                    onRefreshList = { viewModel.loadStacks() },
                    onStackSelected = { viewModel.loadStackDetail(it) },
                    onAction = { stackId, action -> viewModel.runStackAction(stackId, action) },
                    onDismiss = {
                        scope.launch { sheetState.hide() }.invokeOnCompletion {
                            showStacksSheet = false
                            viewModel.clearStackDetail()
                        }
                    },
                )
            }
        }
    }
}

@Composable
private fun KomodoContent(
    data: KomodoDashboardData,
    instances: List<ServiceInstance>,
    selectedInstanceId: String,
    onInstanceSelected: (ServiceInstance) -> Unit,
    onStacksClicked: () -> Unit,
) {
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
                label = stringResource(R.string.komodo_instance_label),
            )
        }

        item { KomodoHero(data) }

        item {
            KomodoMetricRow(
                left =
                    MetricSpec(
                        label = stringResource(R.string.komodo_servers),
                        value = data.servers.total.toString(),
                        detail = statusDetail(data.servers),
                        icon = Icons.Default.Dns,
                        color = ServiceType.KOMODO.primaryColor,
                    ),
                right =
                    MetricSpec(
                        label = stringResource(R.string.komodo_deployments),
                        value = data.deployments.total.toString(),
                        detail = statusDetail(data.deployments),
                        icon = Icons.Default.CloudQueue,
                        color = ServiceType.KOMODO.primaryColor,
                    ),
            )
        }

        item {
            KomodoMetricRow(
                left =
                    MetricSpec(
                        label = stringResource(R.string.komodo_stacks),
                        value = data.stacks.total.toString(),
                        detail = statusDetail(data.stacks),
                        icon = Icons.Default.Inventory2,
                        color = ServiceType.KOMODO.primaryColor,
                        onClick = onStacksClicked,
                    ),
                right =
                    MetricSpec(
                        label = stringResource(R.string.komodo_containers),
                        value = "${data.containers.running}/${data.containers.total}",
                        detail = stringResource(R.string.komodo_running),
                        icon = Icons.Default.Widgets,
                        color = ServiceType.KOMODO.primaryColor,
                    ),
            )
        }

        item { KomodoContainerStatesCard(data.containers) }
    }
}

@Composable
private fun KomodoHero(data: KomodoDashboardData) {
    MetricGrid(
        listOf(
            stringResource(R.string.komodo_version) to (data.version?.removePrefix("v") ?: "—"),
            stringResource(R.string.komodo_healthy) to
                (data.servers.healthy + data.deployments.healthy + data.stacks.healthy).toString(),
            stringResource(R.string.komodo_unhealthy) to
                (data.servers.unhealthy + data.deployments.unhealthy + data.stacks.unhealthy).toString(),
        ),
    )
}

@Composable
private fun KomodoMetricRow(
    left: MetricSpec,
    right: MetricSpec,
) {
    Row(horizontalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.fillMaxWidth()) {
        KomodoMetricCard(spec = left, modifier = Modifier.weight(1f))
        KomodoMetricCard(spec = right, modifier = Modifier.weight(1f))
    }
}

@Composable
private fun KomodoMetricCard(
    spec: MetricSpec,
    modifier: Modifier = Modifier,
) {
    PanelCard(modifier = modifier.heightIn(min = 136.dp), onClick = spec.onClick) {
        Column(modifier = Modifier.padding(Spacing.l), verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
                Icon(spec.icon, contentDescription = null, tint = spec.color, modifier = Modifier.size(20.dp))
                Text(
                    text = spec.label,
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                if (spec.onClick != null) {
                    Icon(
                        Icons.AutoMirrored.Filled.ArrowForward,
                        contentDescription = stringResource(R.string.komodo_open_stacks),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(16.dp),
                    )
                }
            }
            Text(
                text = spec.value,
                style = MaterialTheme.typography.headlineMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = Spacing.s),
            )
            Text(
                text = spec.detail,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun KomodoContainerStatesCard(summary: KomodoContainerSummary) {
    HomelabPanel(
        title = stringResource(R.string.komodo_container_states),
        icon = Icons.Default.Widgets,
        accent = ServiceType.KOMODO.primaryColor,
        contentSpacing = Spacing.m,
    ) {
        StateBar(stringResource(R.string.komodo_running), summary.running, summary.total, StatusGreen)
        StateBar(
            stringResource(R.string.komodo_stopped),
            summary.stopped + summary.exited,
            summary.total,
            MaterialTheme.colorScheme.onSurfaceVariant,
        )
        StateBar(stringResource(R.string.komodo_paused), summary.paused, summary.total, StatusOrange)
        StateBar(stringResource(R.string.komodo_unhealthy), summary.unhealthy + summary.restarting, summary.total, StatusRed)
        StateBar(stringResource(R.string.komodo_unknown), summary.unknown, summary.total, MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun StateBar(
    label: String,
    value: Int,
    total: Int,
    color: Color,
) {
    val progress = if (total > 0) (value.toFloat() / total.toFloat()).coerceIn(0f, 1f) else 0f
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = label,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = value.toString(),
                style = MaterialTheme.typography.labelLarge,
            )
        }
        Meter(progress, fill = color, height = 6.dp)
    }
}

@Composable
private fun KomodoStacksSheet(
    stacksState: UiState<List<KomodoStackItem>>,
    detailState: UiState<KomodoStackDetail>,
    isRunningAction: Boolean,
    onBackToList: () -> Unit,
    onRefreshList: () -> Unit,
    onStackSelected: (KomodoStackItem) -> Unit,
    onAction: (String, KomodoStackAction) -> Unit,
    onDismiss: () -> Unit,
) {
    Column(
        modifier =
            Modifier
                .fillMaxWidth()
                .heightIn(min = 360.dp, max = 720.dp)
                .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        when (detailState) {
            is UiState.Success -> {
                KomodoStackDetailHeader(
                    detail = detailState.data,
                    onBackToList = onBackToList,
                    onDismiss = onDismiss,
                )
                KomodoStackActions(
                    stackId = detailState.data.stack.id,
                    isRunningAction = isRunningAction,
                    onAction = onAction,
                )
                KomodoServicesList(services = detailState.data.services)
            }
            UiState.Loading -> {
                KomodoStackSheetTitle(onRefreshList, onDismiss)
                Box(modifier = Modifier.fillMaxWidth().height(240.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = ServiceType.KOMODO.primaryColor)
                }
            }
            is UiState.Error -> {
                KomodoStackSheetTitle(onRefreshList, onDismiss)
                ErrorScreen(
                    message = detailState.message,
                    onRetry = detailState.retryAction ?: onRefreshList,
                )
            }
            UiState.Idle, UiState.Offline -> {
                KomodoStackSheetTitle(onRefreshList, onDismiss)
                when (stacksState) {
                    is UiState.Success ->
                        KomodoStackList(
                            stacks = stacksState.data,
                            onStackSelected = onStackSelected,
                        )
                    UiState.Loading, UiState.Idle ->
                        Box(
                            modifier = Modifier.fillMaxWidth().height(240.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            CircularProgressIndicator(color = ServiceType.KOMODO.primaryColor)
                        }
                    is UiState.Error ->
                        ErrorScreen(
                            message = stacksState.message,
                            onRetry = stacksState.retryAction ?: onRefreshList,
                        )
                    UiState.Offline ->
                        ErrorScreen(
                            message = stringResource(R.string.error_network),
                            onRetry = onRefreshList,
                            isOffline = true,
                        )
                }
            }
        }
    }
}

@Composable
private fun KomodoStackSheetTitle(
    onRefreshList: () -> Unit,
    onDismiss: () -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = stringResource(R.string.komodo_stack_management),
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = stringResource(R.string.komodo_stack_management_subtitle),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        }
        IconButton(onClick = onRefreshList) {
            Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
        }
        IconButton(onClick = onDismiss) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
        }
    }
}

@Composable
private fun KomodoStackList(
    stacks: List<KomodoStackItem>,
    onStackSelected: (KomodoStackItem) -> Unit,
) {
    if (stacks.isEmpty()) {
        StateMessage(
            icon = Icons.Default.Inventory2,
            title = stringResource(R.string.komodo_no_stacks),
            modifier = Modifier.height(220.dp),
        )
        return
    }
    LazyColumn(
        verticalArrangement = Arrangement.spacedBy(8.dp),
        contentPadding = PaddingValues(bottom = 24.dp),
    ) {
        items(stacks, key = { it.id }) { stack ->
            KomodoStackRow(stack = stack, onClick = { onStackSelected(stack) })
        }
    }
}

@Composable
private fun KomodoStackRow(
    stack: KomodoStackItem,
    onClick: () -> Unit,
) {
    PanelCard(onClick = onClick) {
        PanelRow(
            title = stack.name,
            detail = listOfNotNull(stack.server, stack.project).joinToString(" · ").ifBlank { stack.id },
            detailLines = 1,
            modifier = Modifier.padding(horizontal = Spacing.m, vertical = Spacing.xs),
            leading = { IconTile(Icons.Default.Inventory2, tint = ServiceType.KOMODO.primaryColor) },
            trailing = { KomodoStatusChip(stack.status) },
        )
    }
}

@Composable
private fun KomodoStackDetailHeader(
    detail: KomodoStackDetail,
    onBackToList: () -> Unit,
    onDismiss: () -> Unit,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onBackToList) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
        }
        Column(modifier = Modifier.weight(1f)) {
            Text(
                text = detail.stack.name,
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text =
                    listOfNotNull(detail.stack.server, detail.stack.project).joinToString(" · ").ifBlank {
                        stringResource(R.string.komodo_stack_services_count, detail.services.size)
                    },
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
        KomodoStatusChip(detail.stack.status)
        IconButton(onClick = onDismiss) {
            Icon(Icons.Default.Close, contentDescription = stringResource(R.string.close))
        }
    }
}

@Composable
private fun KomodoStackActions(
    stackId: String,
    isRunningAction: Boolean,
    onAction: (String, KomodoStackAction) -> Unit,
) {
    val accent = ServiceType.KOMODO.primaryColor
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
        SectionHeader(stringResource(R.string.komodo_stack_actions))
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s), modifier = Modifier.fillMaxWidth()) {
            KomodoActionButton(R.string.komodo_deploy, Icons.Default.CloudQueue, accent, !isRunningAction) {
                onAction(stackId, KomodoStackAction.DEPLOY)
            }
            KomodoActionButton(R.string.komodo_start, Icons.Default.PlayArrow, StatusGreen, !isRunningAction) {
                onAction(stackId, KomodoStackAction.START)
            }
            KomodoActionButton(R.string.komodo_stop, Icons.Default.Stop, StatusRed, !isRunningAction) {
                onAction(stackId, KomodoStackAction.STOP)
            }
            KomodoActionButton(R.string.komodo_restart, Icons.Default.RestartAlt, accent, !isRunningAction) {
                onAction(stackId, KomodoStackAction.RESTART)
            }
        }
    }
}

@Composable
private fun RowScope.KomodoActionButton(
    labelRes: Int,
    icon: ImageVector,
    tint: Color,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    ActionTile(icon, stringResource(labelRes), onClick, Modifier.weight(1f), tint = tint, enabled = enabled)
}

@Composable
private fun KomodoServicesList(services: List<KomodoStackService>) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionHeader(stringResource(R.string.komodo_stack_services))
        if (services.isEmpty()) {
            Text(
                text = stringResource(R.string.komodo_no_stack_services),
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(vertical = 24.dp),
            )
        } else {
            LazyColumn(
                verticalArrangement = Arrangement.spacedBy(8.dp),
                contentPadding = PaddingValues(bottom = 28.dp),
                modifier = Modifier.heightIn(max = 320.dp),
            ) {
                items(services, key = { it.name }) { service ->
                    KomodoServiceRow(service)
                }
            }
        }
    }
}

@Composable
private fun KomodoServiceRow(service: KomodoStackService) {
    TileCard {
        PanelRow(
            title = service.name,
            detail = service.image ?: service.containerName ?: "—",
            detailLines = 1,
            modifier = Modifier.padding(horizontal = Spacing.m, vertical = Spacing.xs),
            trailing = {
                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
                    KomodoStatusChip(service.status)
                    if (service.updateAvailable) {
                        StatusBadge(StatusTone.Warning, stringResource(R.string.komodo_update_available))
                    }
                }
            },
        )
    }
}

@Composable
private fun KomodoStatusChip(label: String) {
    StatusMark(komodoStatusTone(label), label.replaceFirstChar { it.uppercase() })
}

private fun komodoStatusTone(status: String): StatusTone {
    val normalized = status.lowercase()
    return when {
        "down" in normalized || "dead" in normalized || "unhealthy" in normalized -> StatusTone.Error
        "running" in normalized || "healthy" in normalized -> StatusTone.Ok
        "paused" in normalized || "restarting" in normalized || "deploying" in normalized -> StatusTone.Warning
        else -> StatusTone.Unknown
    }
}

@Composable
private fun statusDetail(summary: KomodoResourceSummary): String =
    if (summary.unhealthy > 0) {
        "${summary.unhealthy} ${stringResource(R.string.komodo_unhealthy)}"
    } else if (summary.healthy > 0) {
        "${summary.healthy} ${stringResource(R.string.komodo_healthy)}"
    } else if (summary.running > 0) {
        "${summary.running} ${stringResource(R.string.komodo_running)}"
    } else {
        "${summary.unknown} ${stringResource(R.string.komodo_unknown)}"
    }

@Composable
private fun komodoPageBrush(accent: Color): Brush = servicePageBrush(isThemeDark(), accent)

private data class MetricSpec(
    val label: String,
    val value: String,
    val detail: String,
    val icon: ImageVector,
    val color: Color,
    val onClick: (() -> Unit)? = null,
)
