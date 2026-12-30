package com.homelab.app.ui.proxmox
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.proxmox.ProxmoxHAGroup
import com.homelab.app.data.remote.dto.proxmox.ProxmoxHAResource
import com.homelab.app.data.remote.dto.proxmox.ProxmoxReplicationJob
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.proxmox.components.ProxmoxEmptyState
import com.homelab.app.ui.theme.StatusGray
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.servicePanelColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

private fun proxmoxCardColor(
    isDarkTheme: Boolean,
    accent: Color,
): Color = servicePanelColor(isDarkTheme, accent)

@Composable
private fun stateColor(state: String?): Color =
    when (state?.lowercase()) {
        "started", "online", "active" -> StatusGreen
        "stopped", "offline" -> StatusRed
        "error", "failed" -> StatusRed
        "started_standalone", "fence", "fenced" -> StatusOrange
        else -> StatusGray
    }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProxmoxHAScreen(
    onNavigateBack: () -> Unit,
    viewModel: ProxmoxViewModel = hiltViewModel(),
) {
    val haResourcesState by viewModel.haResourcesState.collectAsStateWithLifecycle()
    val haGroupsState by viewModel.haGroupsState.collectAsStateWithLifecycle()
    val replicationJobsState by viewModel.replicationJobsState.collectAsStateWithLifecycle()
    val isDark = isThemeDark()
    val serviceColor = ServiceType.PROXMOX.primaryColor
    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()

    var selectedTab by remember { mutableIntStateOf(0) }
    var isRefreshing by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        viewModel.fetchHAResources()
        viewModel.fetchHAGroups()
    }

    LaunchedEffect(selectedTab) {
        if (selectedTab == 2) {
            viewModel.fetchReplicationJobs()
        }
    }

    fun refresh() {
        isRefreshing = true
        scope.launch {
            viewModel.fetchHAResources()
            viewModel.fetchHAGroups()
            if (selectedTab == 2) viewModel.fetchReplicationJobs()
            isRefreshing = false
        }
    }

    ServicePage(
        ServiceType.PROXMOX,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.proxmox_ha)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { refresh() }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
        snackbarHost = { SnackbarHost(snackbarHostState) },
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = isRefreshing,
            onRefresh = { refresh() },
            modifier = Modifier.padding(padding),
        ) {
            Column(modifier = Modifier.fillMaxSize()) {
                // Tab Row
                PrimaryTabRow(
                    selectedTabIndex = selectedTab,
                    containerColor = Color.Transparent,
                    contentColor = serviceColor,
                ) {
                    Tab(
                        selected = selectedTab == 0,
                        onClick = { selectedTab = 0 },
                        text = {
                            Text(
                                stringResource(R.string.proxmox_ha_resources),
                                style = MaterialTheme.typography.bodySmall,
                            )
                        },
                        icon = { Icon(Icons.Default.Computer, contentDescription = null, modifier = Modifier.size(18.dp)) },
                        unselectedContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Tab(
                        selected = selectedTab == 1,
                        onClick = { selectedTab = 1 },
                        text = { Text(stringResource(R.string.proxmox_ha_groups), style = MaterialTheme.typography.bodySmall) },
                        icon = { Icon(Icons.Default.Group, contentDescription = null, modifier = Modifier.size(18.dp)) },
                        unselectedContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Tab(
                        selected = selectedTab == 2,
                        onClick = { selectedTab = 2 },
                        text = {
                            Text(
                                stringResource(R.string.proxmox_replication),
                                style = MaterialTheme.typography.bodySmall,
                            )
                        },
                        icon = { Icon(Icons.Default.Sync, contentDescription = null, modifier = Modifier.size(18.dp)) },
                        unselectedContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }

                when (selectedTab) {
                    0 -> HAResourcesTab(haResourcesState, serviceColor, isDark, viewModel)
                    1 -> HAGroupsTab(haGroupsState, serviceColor, isDark, viewModel)
                    2 -> ReplicationTab(replicationJobsState, serviceColor, isDark, viewModel, snackbarHostState, scope)
                }
            }
        }
    }
}

@Composable
private fun HAResourcesTab(
    state: UiState<List<ProxmoxHAResource>>,
    serviceColor: Color,
    isDark: Boolean,
    viewModel: ProxmoxViewModel,
) {
    when (val s = state) {
        is UiState.Idle, is UiState.Loading -> {
            LoadingScreen()
        }
        is UiState.Error -> {
            ErrorScreen(
                message = s.message,
                onRetry = s.retryAction ?: { viewModel.fetchHAResources() },
            )
        }
        is UiState.Success -> {
            val resources = s.data
            if (resources.isEmpty()) {
                ProxmoxEmptyState(
                    icon = Icons.Default.Computer,
                    title = stringResource(R.string.proxmox_no_ha_resources),
                )
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    items(resources, key = { it.sid ?: "unknown" }) { resource ->
                        HAResourceCard(resource, serviceColor, isDark)
                    }
                }
            }
        }
        else -> {
            LoadingScreen()
        }
    }
}

@Composable
private fun HAResourceCard(
    resource: ProxmoxHAResource,
    color: Color,
    isDark: Boolean,
) {
    val cardColor = color.copy(alpha = if (isDark) 0.07f else 0.08f)

    val resourceStateColor = stateColor(resource.state)

    PanelCard {
        Row(Modifier.padding(12.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(
                imageVector = if (resource.isVm) Icons.Default.Computer else Icons.Default.Storage,
                contentDescription = null,
                tint = color,
                modifier = Modifier.size(22.dp),
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = resource.resourceId ?: resource.sid ?: stringResource(R.string.proxmox_unknown_status),
                    style = MaterialTheme.typography.labelLarge,
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text =
                            if (resource.isVm) {
                                "VM"
                            } else if (resource.isCt) {
                                stringResource(R.string.proxmox_container_label)
                            } else {
                                (
                                    resource.type
                                        ?: stringResource(R.string.proxmox_unknown_status)
                                )
                            },
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (!resource.group.isNullOrBlank()) {
                        Spacer(Modifier.width(6.dp))
                        Text(
                            "•",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            "${stringResource(R.string.proxmox_group_label)}: ${resource.group}",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(8.dp).background(resourceStateColor, CircleShape))
                Spacer(Modifier.width(6.dp))
                Text(
                    text = resource.state ?: "unknown",
                    color = resourceStateColor,
                    style = MaterialTheme.typography.labelSmall,
                )
            }
        }

        if (!resource.comment.isNullOrBlank() || resource.max_relocate != null || resource.max_restart != null) {
            HorizontalDivider(Modifier.padding(horizontal = 12.dp), color = StatusGray.copy(alpha = 0.15f))
            Row(
                modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (resource.max_relocate != null) {
                    Chip(text = "Max Relocate: ${resource.max_relocate}", fontSize = 11.sp)
                }
                if (resource.max_restart != null) {
                    Chip(text = "Max Restart: ${resource.max_restart}", fontSize = 11.sp)
                }
            }
            if (!resource.comment.isNullOrBlank()) {
                Text(
                    text = resource.comment,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 4.dp),
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
        }
    }
}

@Composable
private fun HAGroupsTab(
    state: UiState<List<ProxmoxHAGroup>>,
    serviceColor: Color,
    isDark: Boolean,
    viewModel: ProxmoxViewModel,
) {
    when (val s = state) {
        is UiState.Idle, is UiState.Loading -> {
            LoadingScreen()
        }
        is UiState.Error -> {
            ErrorScreen(
                message = s.message,
                onRetry = s.retryAction ?: { viewModel.fetchHAGroups() },
            )
        }
        is UiState.Success -> {
            val groups = s.data
            if (groups.isEmpty()) {
                ProxmoxEmptyState(
                    icon = Icons.Default.Group,
                    title = stringResource(R.string.proxmox_no_ha_groups),
                )
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    items(groups, key = { it.group ?: "unknown" }) { group ->
                        HAGroupCard(group, serviceColor, isDark)
                    }
                }
            }
        }
        else -> {
            LoadingScreen()
        }
    }
}

@Composable
private fun HAGroupCard(
    group: ProxmoxHAGroup,
    color: Color,
    isDark: Boolean,
) {
    val cardColor = color.copy(alpha = if (isDark) 0.07f else 0.08f)

    PanelCard {
        Column(Modifier.padding(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Default.Group,
                    contentDescription = null,
                    tint = color,
                    modifier = Modifier.size(22.dp),
                )
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = group.group ?: stringResource(R.string.proxmox_unknown_status),
                        style = MaterialTheme.typography.labelLarge,
                    )
                    if (!group.type.isNullOrBlank()) {
                        Text(
                            "${stringResource(R.string.proxmox_type)}: ${group.type}",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
            }

            if (!group.comment.isNullOrBlank()) {
                Spacer(Modifier.height(8.dp))
                Text(
                    text = group.comment,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    style = MaterialTheme.typography.bodySmall,
                )
            }

            Spacer(Modifier.height(10.dp))

            // Nodes
            if (group.nodeList.isNotEmpty()) {
                Text(
                    stringResource(R.string.proxmox_nodes),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.labelSmall,
                )
                Spacer(Modifier.height(6.dp))
                group.nodeList.forEach { nodeName ->
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(
                                Icons.Default.Dns,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(14.dp),
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(nodeName, style = MaterialTheme.typography.bodySmall)
                        }
                        // Parse priority from nodes string "node:priority"
                        val priority =
                            group.nodes
                                ?.split(",")
                                ?.firstOrNull { it.startsWith("$nodeName:") }
                                ?.split(":")
                                ?.lastOrNull()
                        if (priority != null) {
                            Chip(text = "${stringResource(R.string.proxmox_priority)}: $priority", fontSize = 11.sp)
                        }
                    }
                }
            }

            // Flags
            Row(
                modifier = Modifier.padding(top = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (group.restricted == 1) {
                    Chip(text = stringResource(R.string.proxmox_restricted), fontSize = 11.sp)
                }
                if (group.nofailback == 1) {
                    Chip(text = stringResource(R.string.proxmox_no_failback), fontSize = 11.sp)
                }
            }
        }
    }
}

@Composable
private fun ReplicationTab(
    state: UiState<List<ProxmoxReplicationJob>>,
    serviceColor: Color,
    isDark: Boolean,
    viewModel: ProxmoxViewModel,
    snackbarHostState: SnackbarHostState,
    scope: CoroutineScope,
) {
    when (val s = state) {
        is UiState.Idle, is UiState.Loading -> {
            LoadingScreen()
        }
        is UiState.Error -> {
            ErrorScreen(
                message = s.message,
                onRetry = s.retryAction ?: { viewModel.fetchReplicationJobs() },
            )
        }
        is UiState.Success -> {
            val jobs = s.data
            if (jobs.isEmpty()) {
                ProxmoxEmptyState(
                    icon = Icons.Default.Sync,
                    title = stringResource(R.string.proxmox_no_replication),
                )
            } else {
                LazyColumn(
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    items(jobs, key = { it.id ?: "unknown" }) { job ->
                        ReplicationJobCard(job, serviceColor, isDark, viewModel, snackbarHostState, scope)
                    }
                }
            }
        }
        else -> {
            LoadingScreen()
        }
    }
}

@Composable
private fun ReplicationJobCard(
    job: ProxmoxReplicationJob,
    color: Color,
    isDark: Boolean,
    viewModel: ProxmoxViewModel,
    snackbarHostState: SnackbarHostState,
    scope: CoroutineScope,
) {
    val resources = androidx.compose.ui.platform.LocalContext.current.resources
    val cardColor = color.copy(alpha = if (isDark) 0.07f else 0.08f)

    PanelCard {
        Row(Modifier.padding(12.dp).fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(
                Icons.Default.Sync,
                contentDescription = null,
                tint = if (job.isEnabled) color else StatusGray,
                modifier = Modifier.size(22.dp),
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = "Job ${job.id ?: stringResource(R.string.proxmox_unknown_status)}",
                    style = MaterialTheme.typography.labelLarge,
                )
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = "Guest: ${job.guestId ?: "-"}",
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (!job.source.isNullOrBlank()) {
                        Spacer(Modifier.width(6.dp))
                        Text(
                            "->",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            "${stringResource(R.string.proxmox_target)}: ${job.target}",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (!job.schedule.isNullOrBlank()) {
                        Chip(text = "${stringResource(R.string.proxmox_schedule_label)}: ${job.schedule}", fontSize = 11.sp)
                    }
                    if (job.fail_count != null && job.fail_count > 0) {
                        Chip(text = "${stringResource(R.string.proxmox_failures)}: ${job.fail_count}", fontSize = 11.sp)
                    }
                }
            }
            IconButton(
                onClick = {
                    val jobId = job.id ?: return@IconButton
                    viewModel.triggerReplicationJob(
                        id = jobId,
                        onSuccess = {
                            scope.launch {
                                snackbarHostState.showSnackbar(resources.getString(R.string.proxmox_replication_scheduled, jobId))
                            }
                        },
                    )
                },
                enabled = job.isEnabled,
            ) {
                Icon(
                    Icons.Default.PlayArrow,
                    contentDescription = stringResource(R.string.proxmox_run_now),
                    tint = if (job.isEnabled) color else StatusGray,
                    modifier = Modifier.size(24.dp),
                )
            }
        }
    }
}

@Composable
private fun Chip(
    text: String,
    fontSize: androidx.compose.ui.unit.TextUnit,
) {
    Tag(text)
}
