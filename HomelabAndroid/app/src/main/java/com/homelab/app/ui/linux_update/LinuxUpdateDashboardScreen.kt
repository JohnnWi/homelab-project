package com.homelab.app.ui.linux_update

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.PowerSettingsNew
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Sync
import androidx.compose.material.icons.filled.Update
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material.icons.filled.WifiOff
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.linux_update.LinuxUpdateDashboardStats
import com.homelab.app.data.remote.dto.linux_update.LinuxUpdateHistoryEntry
import com.homelab.app.data.remote.dto.linux_update.LinuxUpdatePackageUpdate
import com.homelab.app.data.remote.dto.linux_update.LinuxUpdateSystem
import com.homelab.app.data.repository.LinuxUpdateSystemDetail
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelNote
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceIcon
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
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
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.flow.collectLatest

@Composable
@OptIn(ExperimentalMaterial3Api::class)
fun LinuxUpdateDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: LinuxUpdateViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val selectedFilter by viewModel.selectedFilter.collectAsStateWithLifecycle()
    val filteredSystems by viewModel.filteredSystems.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()
    val selectedSystemId by viewModel.selectedSystemId.collectAsStateWithLifecycle()
    val detailState by viewModel.detailState.collectAsStateWithLifecycle()
    val isRunningAction by viewModel.isRunningAction.collectAsStateWithLifecycle()
    val isRunningDashboardAction by viewModel.isRunningDashboardAction.collectAsStateWithLifecycle()

    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(Unit) {
        viewModel.messages.collectLatest { message ->
            snackbarHostState.showSnackbar(message)
        }
    }

    val accent = ServiceType.LINUX_UPDATE.primaryColor
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f

    ServicePage(
        ServiceType.LINUX_UPDATE,
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_linux_update),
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
                    IconButton(
                        onClick = { viewModel.runDashboardAction(LinuxUpdateViewModel.DashboardAction.CHECK_ALL) },
                        enabled = !isRunningDashboardAction,
                    ) {
                        Icon(
                            Icons.Default.Update,
                            contentDescription = stringResource(R.string.linux_update_action_check_all),
                        )
                    }
                    IconButton(
                        onClick = { viewModel.runDashboardAction(LinuxUpdateViewModel.DashboardAction.REFRESH_CACHE) },
                        enabled = !isRunningDashboardAction,
                    ) {
                        Icon(
                            Icons.Default.Sync,
                            contentDescription = stringResource(R.string.linux_update_action_refresh_cache),
                        )
                    }
                    IconButton(onClick = { viewModel.fetchDashboard(forceLoading = false) }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors =
                    TopAppBarDefaults.topAppBarColors(
                        containerColor = Color.Transparent,
                        titleContentColor = MaterialTheme.colorScheme.onSurface,
                        navigationIconContentColor = MaterialTheme.colorScheme.onSurface,
                        actionIconContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                    ),
            )
        },
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
    ) { paddingValues ->
        Box(modifier = Modifier.fillMaxSize()) {
            when (val state = uiState) {
                UiState.Loading, UiState.Idle -> {
                    LoadingScreen(Modifier.padding(paddingValues))
                }

                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { state.retryAction?.invoke() ?: viewModel.fetchDashboard(forceLoading = true) },
                        modifier = Modifier.padding(paddingValues),
                    )
                }

                UiState.Offline -> {
                    ErrorScreen(
                        message = "",
                        onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                        isOffline = true,
                        modifier = Modifier.padding(paddingValues),
                    )
                }

                is UiState.Success -> {
                    val content = state.data
                    val allSystems = content.systems

                    LazyColumn(
                        modifier =
                            Modifier
                                .fillMaxSize()
                                .padding(paddingValues),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        if (instances.isNotEmpty()) {
                            item {
                                ServiceInstancePicker(
                                    instances = instances,
                                    selectedInstanceId = viewModel.instanceId,
                                    onInstanceSelected = { instance ->
                                        viewModel.setPreferredInstance(instance.id)
                                        onNavigateToInstance(instance.id)
                                    },
                                    label = stringResource(R.string.linux_update_instance_label),
                                )
                            }
                        }

                        item {
                            LinuxUpdateOverviewCard(
                                stats = content.stats,
                                totalSystems = allSystems.size,
                                accent = accent,
                                isRefreshing = isRefreshing || isRunningDashboardAction,
                                selectedFilter = selectedFilter,
                                onSelectFilter = viewModel::selectFilter,
                            )
                        }

                        if (filteredSystems.isEmpty()) {
                            item {
                                LinuxUpdateEmptyState(
                                    isFiltered = allSystems.isNotEmpty() && selectedFilter != LinuxUpdateViewModel.Filter.ALL,
                                )
                            }
                        } else {
                            itemsIndexed(filteredSystems, key = { _, system -> system.id }) { _, system ->
                                LinuxUpdateSystemCard(
                                    system = system,
                                    accent = accent,
                                    onClick = { viewModel.openSystemDetail(system.id) },
                                )
                            }
                        }
                    }
                }
            }

            if (selectedSystemId != null) {
                ModalBottomSheet(onDismissRequest = viewModel::closeSystemDetail) {
                    LinuxUpdateSystemDetailSheet(
                        detailState = detailState,
                        isRunningAction = isRunningAction,
                        onRefresh = { viewModel.refreshSystemDetail(forceLoading = false) },
                        onAction = viewModel::runSystemAction,
                        onUpgradePackage = viewModel::runPackageUpgrade,
                    )
                }
            }
        }
    }
}

@Composable
private fun LinuxUpdateOverviewCard(
    stats: LinuxUpdateDashboardStats,
    totalSystems: Int,
    accent: Color,
    isRefreshing: Boolean,
    selectedFilter: LinuxUpdateViewModel.Filter,
    onSelectFilter: (LinuxUpdateViewModel.Filter) -> Unit,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                ServiceIcon(
                    type = ServiceType.LINUX_UPDATE,
                    size = 48.dp,
                    iconSize = 30.dp,
                    cornerRadius = 12.dp,
                )

                Spacer(modifier = Modifier.width(12.dp))

                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = stringResource(R.string.linux_update_overview_title),
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                if (isRefreshing) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(18.dp),
                        strokeWidth = 2.dp,
                        color = accent,
                    )
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                LinuxUpdateStatTile(
                    modifier = Modifier.weight(1f),
                    title = stringResource(R.string.linux_update_total_systems),
                    value = totalSystems.toString(),
                    icon = Icons.Default.Dns,
                    tint = accent,
                    selected = selectedFilter == LinuxUpdateViewModel.Filter.ALL,
                    onClick = {
                        val next =
                            if (selectedFilter == LinuxUpdateViewModel.Filter.ALL) {
                                LinuxUpdateViewModel.Filter.ALL
                            } else {
                                LinuxUpdateViewModel.Filter.ALL
                            }
                        onSelectFilter(next)
                    },
                )
                LinuxUpdateStatTile(
                    modifier = Modifier.weight(1f),
                    title = stringResource(R.string.linux_update_updates_total),
                    value = stats.totalUpdates.toString(),
                    icon = Icons.Default.Update,
                    tint = StatusOrange,
                    selected = selectedFilter == LinuxUpdateViewModel.Filter.UPDATES,
                    onClick = {
                        onSelectFilter(
                            if (selectedFilter == LinuxUpdateViewModel.Filter.UPDATES) {
                                LinuxUpdateViewModel.Filter.ALL
                            } else {
                                LinuxUpdateViewModel.Filter.UPDATES
                            },
                        )
                    },
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                LinuxUpdateStatTile(
                    modifier = Modifier.weight(1f),
                    title = stringResource(R.string.linux_update_check_issues),
                    value = stats.checkIssues.toString(),
                    icon = Icons.Default.ErrorOutline,
                    tint = MaterialTheme.colorScheme.error,
                    selected = selectedFilter == LinuxUpdateViewModel.Filter.ISSUES,
                    onClick = {
                        onSelectFilter(
                            if (selectedFilter == LinuxUpdateViewModel.Filter.ISSUES) {
                                LinuxUpdateViewModel.Filter.ALL
                            } else {
                                LinuxUpdateViewModel.Filter.ISSUES
                            },
                        )
                    },
                )
                LinuxUpdateStatTile(
                    modifier = Modifier.weight(1f),
                    title = stringResource(R.string.linux_update_needs_reboot),
                    value = stats.needsReboot.toString(),
                    icon = Icons.Default.Sync,
                    tint = accent,
                    selected = selectedFilter == LinuxUpdateViewModel.Filter.REBOOT,
                    onClick = {
                        onSelectFilter(
                            if (selectedFilter == LinuxUpdateViewModel.Filter.REBOOT) {
                                LinuxUpdateViewModel.Filter.ALL
                            } else {
                                LinuxUpdateViewModel.Filter.REBOOT
                            },
                        )
                    },
                )
            }
        }
    }
}

@Composable
private fun LinuxUpdateStatTile(
    modifier: Modifier = Modifier,
    title: String,
    value: String,
    icon: ImageVector,
    tint: Color,
    selected: Boolean,
    onClick: () -> Unit,
) {
    MetricTile(label = title, value = value, modifier = modifier, icon = icon, tint = tint, selected = selected, onClick = onClick)
}

@Composable
private fun LinuxUpdateSystemCard(
    system: LinuxUpdateSystem,
    accent: Color,
    onClick: () -> Unit,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier =
            Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick),
    ) {
        Column(
            modifier = Modifier.padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = system.name.ifBlank { system.hostname.ifBlank { "System" } },
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )

                Spacer(modifier = Modifier.width(6.dp))
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
                    contentDescription = stringResource(R.string.patchmon_open_details),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            Text(
                text = system.osSummary,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                MetricPill(label = stringResource(R.string.patchmon_security_chip), value = system.securityCount.toString())
                MetricPill(label = stringResource(R.string.linux_update_updates_total), value = system.updateCount.toString())
                MetricPill(label = stringResource(R.string.linux_update_detail_kept_back), value = system.keptBackCount.toString())
            }

            Row(verticalAlignment = Alignment.CenterVertically) {
                StatusMark(systemStatusTone(system), systemStatusLabel(system))

                if (system.needsRebootFlag) {
                    Spacer(modifier = Modifier.width(8.dp))
                    StatusBadge(StatusTone.Warning, stringResource(R.string.patchmon_reboot_badge))
                }

                Spacer(modifier = Modifier.weight(1f))

                if (!system.cacheAge.isNullOrBlank()) {
                    Text(
                        text = system.cacheAge,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }

            system.activeOperation?.let { operation ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(14.dp),
                        strokeWidth = 2.dp,
                        color = accent,
                    )
                    Text(
                        text = operationLabel(operation.type),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun LinuxUpdateSystemDetailSheet(
    detailState: UiState<LinuxUpdateSystemDetail>,
    isRunningAction: Boolean,
    onRefresh: () -> Unit,
    onAction: (LinuxUpdateViewModel.SystemAction) -> Unit,
    onUpgradePackage: (String) -> Unit,
) {
    when (val state = detailState) {
        UiState.Loading, UiState.Idle -> {
            Box(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = 260.dp),
                contentAlignment = Alignment.Center,
            ) {
                CircularProgressIndicator()
            }
        }

        is UiState.Error -> {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    text = state.message,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Button(onClick = { state.retryAction?.invoke() ?: onRefresh() }, shape = FieldShape) {
                    Text(stringResource(R.string.retry))
                }
            }
        }

        UiState.Offline -> {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp, vertical = 16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    text = stringResource(R.string.error_server_unreachable),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Button(onClick = onRefresh, shape = FieldShape) {
                    Text(stringResource(R.string.retry))
                }
            }
        }

        is UiState.Success -> {
            LinuxUpdateSystemDetailContent(
                detail = state.data,
                isRunningAction = isRunningAction,
                onRefresh = onRefresh,
                onAction = onAction,
                onUpgradePackage = onUpgradePackage,
            )
        }
    }
}

@Composable
private fun LinuxUpdateSystemDetailContent(
    detail: LinuxUpdateSystemDetail,
    isRunningAction: Boolean,
    onRefresh: () -> Unit,
    onAction: (LinuxUpdateViewModel.SystemAction) -> Unit,
    onUpgradePackage: (String) -> Unit,
) {
    val system = detail.system

    LazyColumn(
        modifier =
            Modifier
                .fillMaxWidth()
                .heightIn(max = 720.dp),
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    text = system.name.ifBlank { system.hostname.ifBlank { "System" } },
                    style = MaterialTheme.typography.titleLarge,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = system.osSummary,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        item {
            OutlinedButton(onClick = onRefresh, enabled = !isRunningAction, shape = FieldShape) {
                Icon(Icons.Default.Refresh, contentDescription = null)
                Spacer(modifier = Modifier.width(8.dp))
                Text(stringResource(R.string.refresh))
            }
        }

        item {
            LinuxUpdateActionButtons(
                supportsFullUpgrade = system.supportsFullUpgrade,
                isRunningAction = isRunningAction,
                onAction = onAction,
            )
        }

        item {
            SectionTitle(title = stringResource(R.string.linux_update_detail_system_info))
            Spacer(modifier = Modifier.height(8.dp))
            Surface(
                shape = PanelShape,
                color = MaterialTheme.colorScheme.surfaceContainerLow,
                border = panelBorder(),
            ) {
                Column(
                    modifier =
                        Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 12.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    DetailRow(stringResource(R.string.patchmon_detail_hostname), system.hostname)
                    DetailRow(stringResource(R.string.patchmon_architecture), system.arch ?: stringResource(R.string.not_available))
                    DetailRow(stringResource(R.string.linux_update_updates_total), system.updateCount.toString())
                    DetailRow(stringResource(R.string.patchmon_security_chip), system.securityCount.toString())
                    DetailRow(stringResource(R.string.linux_update_detail_kept_back), system.keptBackCount.toString())
                    DetailRow(stringResource(R.string.linux_update_detail_status), systemStatusLabel(system))
                    DetailRow(
                        stringResource(R.string.linux_update_detail_cache_age),
                        system.cacheAge ?: stringResource(R.string.not_available),
                    )
                    DetailRow(
                        stringResource(R.string.linux_update_detail_last_check),
                        system.lastCheck?.completedAt ?: system.lastCheck?.startedAt ?: stringResource(R.string.not_available),
                    )
                }
            }
        }

        item {
            SectionTitle(
                title = stringResource(R.string.linux_update_detail_updates),
                trailing = detail.updates.size.toString(),
            )
        }

        if (detail.updates.isEmpty()) {
            item {
                PlaceholderCard(text = stringResource(R.string.linux_update_detail_no_updates))
            }
        } else {
            items(detail.updates, key = { it.id }) { update ->
                LinuxUpdatePackageCard(
                    item = update,
                    isRunningAction = isRunningAction,
                    upgradeLabel = stringResource(R.string.linux_update_action_upgrade_package),
                    onUpgradePackage = { onUpgradePackage(update.packageName) },
                )
            }
        }

        item {
            SectionTitle(
                title = stringResource(R.string.linux_update_detail_hidden_updates),
                trailing = detail.hiddenUpdates.size.toString(),
            )
        }

        if (detail.hiddenUpdates.isEmpty()) {
            item {
                PlaceholderCard(text = stringResource(R.string.linux_update_detail_no_hidden_updates))
            }
        } else {
            items(detail.hiddenUpdates, key = { it.id }) { update ->
                LinuxUpdatePackageCard(
                    item = update,
                    isRunningAction = true,
                    upgradeLabel = stringResource(R.string.linux_update_detail_hidden_tag),
                    onUpgradePackage = {},
                )
            }
        }

        item {
            SectionTitle(
                title = stringResource(R.string.linux_update_detail_history),
                trailing = detail.history.size.toString(),
            )
        }

        if (detail.history.isEmpty()) {
            item {
                PlaceholderCard(text = stringResource(R.string.linux_update_detail_no_history))
            }
        } else {
            items(detail.history, key = { it.id }) { entry ->
                LinuxUpdateHistoryCard(entry = entry)
            }
        }
    }
}

@Composable
private fun LinuxUpdateActionButtons(
    supportsFullUpgrade: Boolean,
    isRunningAction: Boolean,
    onAction: (LinuxUpdateViewModel.SystemAction) -> Unit,
) {
    val accent = ServiceType.LINUX_UPDATE.primaryColor
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
        ActionTile(
            icon = Icons.Default.Refresh,
            label = stringResource(R.string.linux_update_action_check),
            onClick = { onAction(LinuxUpdateViewModel.SystemAction.CHECK) },
            modifier = Modifier.weight(1f),
            tint = accent,
            enabled = !isRunningAction,
        )
        ActionTile(
            icon = Icons.Default.Update,
            label = stringResource(R.string.linux_update_action_upgrade),
            onClick = { onAction(LinuxUpdateViewModel.SystemAction.UPGRADE_ALL) },
            modifier = Modifier.weight(1f),
            tint = accent,
            enabled = !isRunningAction,
        )
        if (supportsFullUpgrade) {
            ActionTile(
                icon = Icons.Default.Sync,
                label = stringResource(R.string.linux_update_action_full_upgrade),
                onClick = { onAction(LinuxUpdateViewModel.SystemAction.FULL_UPGRADE) },
                modifier = Modifier.weight(1f),
                tint = accent,
                enabled = !isRunningAction,
            )
        }
        ActionTile(
            icon = Icons.Default.PowerSettingsNew,
            label = stringResource(R.string.linux_update_action_reboot),
            onClick = { onAction(LinuxUpdateViewModel.SystemAction.REBOOT) },
            modifier = Modifier.weight(1f),
            tint = MaterialTheme.colorScheme.error,
            enabled = !isRunningAction,
        )
    }
}

@Composable
private fun LinuxUpdatePackageCard(
    item: LinuxUpdatePackageUpdate,
    isRunningAction: Boolean,
    upgradeLabel: String,
    onUpgradePackage: () -> Unit,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = item.packageName,
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )

                if (item.isSecurityFlag) {
                    StatusBadge(StatusTone.Error, stringResource(R.string.patchmon_security_chip))
                }
                if (item.isKeptBackFlag) {
                    Spacer(modifier = Modifier.width(6.dp))
                    Tag(stringResource(R.string.linux_update_detail_kept_back))
                }
            }

            Text(
                text = "${item.currentVersion ?: "-"} → ${item.newVersion ?: "-"}",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )

            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = item.pkgManager.ifBlank { "system" },
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )

                Spacer(modifier = Modifier.weight(1f))

                OutlinedButton(
                    onClick = onUpgradePackage,
                    enabled = !isRunningAction && upgradeLabel != stringResource(R.string.linux_update_detail_hidden_tag),
                    shape = FieldShape,
                ) {
                    Text(upgradeLabel)
                }
            }
        }
    }
}

@Composable
private fun LinuxUpdateHistoryCard(entry: LinuxUpdateHistoryEntry) {
    val statusTone =
        when (entry.status.lowercase()) {
            "success", "done" -> StatusTone.Ok
            "warning" -> StatusTone.Warning
            "failed", "error" -> StatusTone.Error
            else -> StatusTone.Unknown
        }

    val headline =
        when (entry.action.lowercase()) {
            "check" -> stringResource(R.string.linux_update_action_check)
            "upgrade_all" -> stringResource(R.string.linux_update_action_upgrade)
            "full_upgrade_all" -> stringResource(R.string.linux_update_action_full_upgrade)
            "upgrade_package" -> stringResource(R.string.linux_update_action_upgrade_package)
            "reboot" -> stringResource(R.string.linux_update_action_reboot)
            else ->
                entry.action.replace('_', ' ').replaceFirstChar { char ->
                    if (char.isLowerCase()) char.titlecase() else char.toString()
                }
        }

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(
            modifier =
                Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = headline,
                    style = MaterialTheme.typography.titleSmall,
                    modifier = Modifier.weight(1f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                StatusMark(statusTone, entry.status.ifBlank { "—" })
            }

            entry.completedAt?.let { completedAt ->
                Text(
                    text = completedAt,
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            val body =
                entry.error?.takeIf { it.isNotBlank() }
                    ?: entry.output?.takeIf { it.isNotBlank() }
            if (body != null) {
                Text(
                    text = body,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 5,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun SectionTitle(
    title: String,
    trailing: String? = null,
) = SectionHeader(title, count = trailing)

@Composable
private fun DetailRow(
    label: String,
    value: String,
) = KeyValueRow(label, value)

@Composable
private fun PlaceholderCard(text: String) {
    HomelabPanel { PanelNote(text) }
}

@Composable
private fun RowScope.MetricPill(
    label: String,
    value: String,
) {
    MetricTile(label = label, value = value, modifier = Modifier.weight(1f))
}

@Composable
private fun LinuxUpdateEmptyState(isFiltered: Boolean) {
    val icon = if (isFiltered) Icons.Default.Warning else Icons.Default.WifiOff
    val text =
        if (isFiltered) {
            stringResource(R.string.linux_update_no_systems_filter)
        } else {
            stringResource(R.string.linux_update_no_systems)
        }

    PanelCard {
        StateMessage(icon = icon, title = text, modifier = Modifier.height(220.dp))
    }
}

@Composable
private fun operationLabel(type: String): String =
    when (type.lowercase()) {
        "check" -> stringResource(R.string.home_verifying)
        "upgrade_all", "full_upgrade_all", "upgrade_package" -> stringResource(R.string.linux_update_updates_total)
        "reboot" -> stringResource(R.string.patchmon_reboot_required)
        else -> type.replace('_', ' ').replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }
    }

@Composable
private fun systemStatusLabel(system: LinuxUpdateSystem): String =
    when {
        system.hasCheckIssue -> stringResource(R.string.linux_update_status_issue)
        system.isReachableFlag == false -> stringResource(R.string.linux_update_status_unreachable)
        system.updateCount > 0 -> stringResource(R.string.linux_update_status_updates)
        else -> stringResource(R.string.linux_update_status_up_to_date)
    }

private fun systemStatusTone(system: LinuxUpdateSystem): StatusTone =
    when {
        system.hasCheckIssue -> StatusTone.Error
        system.isReachableFlag == false -> StatusTone.Error
        system.updateCount > 0 -> StatusTone.Warning
        else -> StatusTone.Ok
    }
