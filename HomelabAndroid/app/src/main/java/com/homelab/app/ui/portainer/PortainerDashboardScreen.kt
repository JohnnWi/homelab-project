package com.homelab.app.ui.portainer

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.*
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.portainer.DockerSnapshotRaw
import com.homelab.app.data.remote.dto.portainer.PortainerEndpoint
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.MetricGrid
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ResourceFormatters
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PortainerDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    onNavigateToContainers: (endpointId: Int) -> Unit,
    viewModel: PortainerViewModel = hiltViewModel(),
) {
    val haptic = LocalHapticFeedback.current
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val endpoints by viewModel.endpoints.collectAsStateWithLifecycle()
    val selectedEndpoint by viewModel.selectedEndpoint.collectAsStateWithLifecycle()
    val containers by viewModel.containers.collectAsStateWithLifecycle()
    val accent = ServiceType.PORTAINER.primaryColor
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f

    LaunchedEffect(Unit) {
        viewModel.fetchAll()
    }

    ServicePage(
        ServiceType.PORTAINER,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.service_portainer)) },
                navigationIcon = {
                    IconButton(onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        onNavigateBack()
                    }) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                        viewModel.fetchAll()
                    }) {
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
    ) { paddingValues ->
        Box(modifier = Modifier.fillMaxSize()) {
            when (val state = uiState) {
                is UiState.Loading, is UiState.Idle -> {
                    LoadingScreen(Modifier.padding(paddingValues))
                }
                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { state.retryAction?.invoke() ?: viewModel.fetchAll() },
                        modifier = Modifier.padding(paddingValues),
                    )
                }
                is UiState.Offline -> {
                    ErrorScreen(
                        message = "",
                        onRetry = { viewModel.fetchAll() },
                        isOffline = true,
                        modifier = Modifier.padding(paddingValues),
                    )
                }
                is UiState.Success -> {
                    LazyVerticalGrid(
                        columns = GridCells.Fixed(2),
                        modifier =
                            Modifier
                                .fillMaxSize()
                                .padding(paddingValues),
                        contentPadding = PaddingValues(16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            ServiceInstancePicker(
                                instances = instances,
                                selectedInstanceId = viewModel.instanceId,
                                onInstanceSelected = { instance ->
                                    viewModel.setPreferredInstance(instance.id)
                                    onNavigateToInstance(instance.id)
                                },
                            )
                        }

                        // Endpoint Picker if > 1
                        if (endpoints.size > 1) {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                Column(verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
                                    SectionHeader(stringResource(R.string.portainer_endpoints))
                                    LazyRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                        items(endpoints) { ep ->
                                            EndpointCard(
                                                endpoint = ep,
                                                isSelected = selectedEndpoint?.id == ep.id,
                                                onClick = { viewModel.selectEndpoint(ep) },
                                            )
                                        }
                                    }
                                }
                            }
                        }

                        if (selectedEndpoint != null) {
                            val raw = selectedEndpoint?.snapshots?.firstOrNull()?.dockerSnapshotRaw
                            val hasInfo =
                                (raw?.resolvedOperatingSystem?.isNotBlank() == true && raw.resolvedOperatingSystem != "N/A") ||
                                    (raw?.resolvedServerVersion?.isNotBlank() == true && raw.resolvedServerVersion != "N/A") ||
                                    (raw?.resolvedArchitecture?.isNotBlank() == true && raw.resolvedArchitecture != "N/A")

                            if (hasInfo) {
                                item(span = { GridItemSpan(maxLineSpan) }) {
                                    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
                                        SectionHeader(stringResource(R.string.portainer_info_title))
                                        ServerInfoSection(endpoint = selectedEndpoint!!, raw = raw!!)
                                    }
                                }
                            }

                            val snapshot = selectedEndpoint?.snapshots?.firstOrNull()
                            val total = containers.size
                            val running = containers.count { it.state == "running" }
                            val stopped = containers.count { it.state == "exited" || it.state == "dead" }
                            val stackCount = snapshot?.stackCount ?: 0

                            item(span = { GridItemSpan(maxLineSpan) }) {
                                SectionHeader(stringResource(R.string.portainer_containers))
                            }
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                ContainerSummaryCard(
                                    total = total,
                                    running = running,
                                    stopped = stopped,
                                    stacks = stackCount,
                                    onViewAll = { onNavigateToContainers(selectedEndpoint!!.id) },
                                )
                            }

                            if (snapshot != null) {
                                item(span = { GridItemSpan(maxLineSpan) }) {
                                    SectionHeader(stringResource(R.string.beszel_resources_title))
                                }
                                item {
                                    ResourceCard(
                                        icon = Icons.Default.Image,
                                        value = "${snapshot.imageCount}",
                                        label = stringResource(R.string.portainer_images),
                                        color = accent,
                                    )
                                }
                                item {
                                    ResourceCard(
                                        icon = Icons.Default.SdStorage,
                                        value = "${snapshot.volumeCount}",
                                        label = stringResource(R.string.portainer_volumes),
                                        color = accent,
                                    )
                                }
                                item {
                                    val cpuValue =
                                        if (snapshot.totalCpu >
                                            0
                                        ) {
                                            "${snapshot.totalCpu}"
                                        } else {
                                            stringResource(R.string.not_available)
                                        }
                                    ResourceCard(
                                        icon = Icons.Default.Memory,
                                        value = cpuValue,
                                        label = stringResource(R.string.portainer_cpu_label),
                                        color = accent,
                                    )
                                }
                                item {
                                    val context = LocalContext.current
                                    val memoryValue =
                                        if (snapshot.totalMemory > 0) {
                                            ResourceFormatters.formatBytes(snapshot.totalMemory.toDouble(), context)
                                        } else {
                                            stringResource(R.string.not_available)
                                        }
                                    ResourceCard(
                                        icon = Icons.Default.Storage,
                                        value = memoryValue,
                                        label = stringResource(R.string.beszel_memory),
                                        color = accent,
                                    )
                                }

                                if (snapshot.healthyContainerCount > 0 || snapshot.unhealthyContainerCount > 0) {
                                    item(span = { GridItemSpan(maxLineSpan) }) {
                                        SectionHeader(
                                            stringResource(R.string.portainer_health).lowercase().replaceFirstChar { it.uppercase() },
                                        )
                                    }
                                    if (snapshot.healthyContainerCount > 0) {
                                        item {
                                            MiniStatCard(
                                                label = stringResource(R.string.portainer_healthy),
                                                value = snapshot.healthyContainerCount,
                                                color = StatusGreen,
                                            )
                                        }
                                    }
                                    if (snapshot.unhealthyContainerCount > 0) {
                                        item {
                                            MiniStatCard(
                                                label = stringResource(R.string.portainer_unhealthy),
                                                value = snapshot.unhealthyContainerCount,
                                                color = StatusRed,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun EndpointCard(
    endpoint: PortainerEndpoint,
    isSelected: Boolean,
    onClick: () -> Unit,
) {
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isPressed) 0.95f else 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessLow),
        label = "BouncyScale",
    )
    val haptic = LocalHapticFeedback.current

    Surface(
        modifier =
            Modifier
                .width(200.dp)
                .scale(scale)
                .clickable(
                    interactionSource = interactionSource,
                    indication = null,
                    onClick = {
                        haptic.performHapticFeedback(HapticFeedbackType.LongPress)
                        onClick()
                    },
                ),
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(if (isSelected) ServiceType.PORTAINER.primaryColor else MaterialTheme.colorScheme.outlineVariant),
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                StatusMark(
                    if (endpoint.isOnline) StatusTone.Ok else StatusTone.Error,
                    stringResource(if (endpoint.isOnline) R.string.home_status_online else R.string.home_status_offline),
                )
                Spacer(modifier = Modifier.width(8.dp))
                if (isSelected) {
                    Tag(stringResource(R.string.portainer_active), color = ServiceType.PORTAINER.primaryColor)
                }
            }
            Spacer(modifier = Modifier.height(12.dp))
            Text(
                text = endpoint.name,
                style = MaterialTheme.typography.titleMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Text(
                text = endpoint.url,
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun ServerInfoSection(
    endpoint: PortainerEndpoint,
    raw: DockerSnapshotRaw,
) {
    val context = LocalContext.current
    val snapshot = endpoint.snapshots?.firstOrNull()
    val notAvailable = stringResource(R.string.not_available)

    fun known(value: String?): String = value?.takeIf { it.isNotBlank() && it != "N/A" } ?: notAvailable
    HomelabPanel(
        title = endpoint.name,
        icon = Icons.Default.Dns,
        accent = ServiceType.PORTAINER.primaryColor,
        trailing = {
            StatusMark(
                if (endpoint.isOnline) StatusTone.Ok else StatusTone.Error,
                stringResource(if (endpoint.isOnline) R.string.home_status_online else R.string.home_status_offline),
            )
        },
    ) {
        PanelRows(
            listOf(
                stringResource(R.string.portainer_os_label) to known(raw.resolvedOperatingSystem),
                stringResource(R.string.portainer_docker_label) to known(raw.resolvedServerVersion),
                stringResource(R.string.portainer_arch_label) to known(raw.resolvedArchitecture),
                stringResource(R.string.portainer_cpu_label) to
                    (snapshot?.totalCpu?.takeIf { it > 0 }?.let { "$it ${stringResource(R.string.beszel_cores)}" } ?: notAvailable),
                stringResource(R.string.portainer_ram_label) to
                    (
                        snapshot?.totalMemory?.takeIf { it > 0 }?.let { ResourceFormatters.formatBytes(it.toDouble(), context) }
                            ?: notAvailable
                    ),
            ),
        ) { (label, value) -> KeyValueRow(label, value, Modifier.padding(vertical = Spacing.xs)) }
    }
}

@Composable
private fun MiniStatCard(
    label: String,
    value: Int,
    color: Color,
) {
    MetricTile(label = label, value = "$value", icon = Icons.Default.FavoriteBorder, tint = color)
}

@Composable
private fun ResourceCard(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    value: String,
    label: String,
    color: Color,
) {
    MetricTile(label = label, value = value, icon = icon, tint = color)
}

@Composable
private fun ContainerSummaryCard(
    total: Int,
    running: Int,
    stopped: Int,
    stacks: Int,
    onViewAll: () -> Unit,
) {
    HomelabPanel(contentSpacing = Spacing.m) {
        MetricGrid(
            metrics =
                listOf(
                    stringResource(R.string.portainer_total) to "$total",
                    stringResource(R.string.portainer_running) to "$running",
                    stringResource(R.string.portainer_stopped) to "$stopped",
                    stringResource(R.string.portainer_stacks) to "$stacks",
                ),
            columns = 2,
        )
        FilledTonalButton(onClick = onViewAll, shape = FieldShape, modifier = Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.portainer_all_containers))
            Spacer(modifier = Modifier.width(Spacing.xs))
            Icon(Icons.Default.ChevronRight, contentDescription = null, modifier = Modifier.size(18.dp))
        }
    }
}
