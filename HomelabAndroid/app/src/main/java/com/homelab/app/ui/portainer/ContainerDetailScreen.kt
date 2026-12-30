package com.homelab.app.ui.portainer

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Public
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.portainer.*
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.CodeBlock
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.TileCard
import com.homelab.app.ui.components.loadColor
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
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
import java.time.Instant

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ContainerDetailScreen(
    onNavigateBack: () -> Unit,
    viewModel: ContainerDetailViewModel = hiltViewModel(),
) {
    val container by viewModel.container.collectAsStateWithLifecycle()
    val stats by viewModel.stats.collectAsStateWithLifecycle()
    val logs by viewModel.logs.collectAsStateWithLifecycle()
    val composeFile by viewModel.composeFile.collectAsStateWithLifecycle()
    val isLoading by viewModel.isLoading.collectAsStateWithLifecycle()
    val error by viewModel.error.collectAsStateWithLifecycle()

    val tabs =
        remember(composeFile) {
            val list =
                mutableListOf<Int>(R.string.portainer_info_tab, R.string.portainer_stats, R.string.portainer_logs, R.string.portainer_env)
            if (composeFile != null) list.add(R.string.portainer_compose)
            list
        }

    var selectedTabIndex by remember(tabs) { mutableIntStateOf(0) }

    LaunchedEffect(selectedTabIndex, tabs) {
        val tabResId = tabs.getOrNull(selectedTabIndex)
        when (tabResId) {
            R.string.portainer_stats -> viewModel.fetchStats()
            R.string.portainer_logs -> viewModel.fetchLogs()
        }
    }

    ServicePage(
        ServiceType.PORTAINER,
        topBar = {
            TopAppBar(
                title = { Text(container?.displayName ?: stringResource(R.string.portainer_details)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { paddingValues ->
        if (isLoading && container == null) {
            LoadingScreen(Modifier.padding(paddingValues))
        } else if (error != null && container == null) {
            ErrorScreen(
                message = error ?: stringResource(R.string.error_unknown),
                onRetry = { viewModel.fetchContainerDetails() },
                modifier = Modifier.padding(paddingValues),
            )
        } else {
            Column(
                modifier =
                    Modifier
                        .fillMaxSize()
                        .padding(paddingValues)
                        .padding(horizontal = 16.dp, vertical = 12.dp),
            ) {
                container?.let { detail ->
                    ContainerHeaderCard(
                        detail = detail,
                        onAction = { viewModel.executeAction(it) },
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Spacer(modifier = Modifier.height(12.dp))
                }

                // Tabs + Content card
                val haptic = LocalHapticFeedback.current
                Surface(
                    shape = PanelShape,
                    color = MaterialTheme.colorScheme.surfaceContainerLow,
                    modifier = Modifier.fillMaxWidth(),
                    border = panelBorder(),
                ) {
                    Column {
                        PrimaryScrollableTabRow(
                            selectedTabIndex = selectedTabIndex,
                            containerColor = Color.Transparent,
                            edgePadding = Spacing.s,
                            divider = { HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant) },
                        ) {
                            tabs.forEachIndexed { index, resId ->
                                Tab(
                                    selected = selectedTabIndex == index,
                                    onClick = {
                                        haptic.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove)
                                        selectedTabIndex = index
                                    },
                                    text = { Text(stringResource(resId), maxLines = 1) },
                                    unselectedContentColor = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }

                        Column(
                            modifier =
                                Modifier
                                    .fillMaxWidth()
                                    .verticalScroll(rememberScrollState())
                                    .padding(16.dp),
                            verticalArrangement = Arrangement.spacedBy(16.dp),
                        ) {
                            val tabResId = tabs.getOrNull(selectedTabIndex)
                            when (tabResId) {
                                R.string.portainer_info_tab -> InfoTabContent(detail = container)
                                R.string.portainer_stats -> StatsTabContent(stats = stats)
                                R.string.portainer_logs -> LogsTabContent(logs = logs)
                                R.string.portainer_env -> EnvTabContent(detail = container)
                                R.string.portainer_compose -> ComposeTabContent(composeFile = composeFile)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun InfoTabContent(detail: com.homelab.app.data.remote.dto.portainer.ContainerDetail?) {
    if (detail == null) return

    InfoSection(
        title = stringResource(R.string.portainer_section_container),
        icon = Icons.Default.Dns,
    ) {
        InfoRow(stringResource(R.string.portainer_id_label), detail.id.ifBlank { stringResource(R.string.not_available) })
        InfoRow(
            stringResource(R.string.portainer_created),
            detail.created.takeIf { it.isNotBlank() }?.let(ResourceFormatters::formatDateTime) ?: stringResource(R.string.not_available),
        )
        InfoRow(
            stringResource(R.string.portainer_hostname_label),
            detail.config.hostname.ifBlank { stringResource(R.string.not_available) },
        )
        InfoRow(stringResource(R.string.portainer_workdir_label), detail.config.workingDir ?: stringResource(R.string.not_available))
        InfoRow(stringResource(R.string.portainer_image), detail.config.image.ifBlank { stringResource(R.string.not_available) })
    }

    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

    InfoSection(
        title = stringResource(R.string.portainer_section_network),
        icon = Icons.Default.Public,
    ) {
        InfoRow(
            stringResource(R.string.portainer_network_mode_label),
            detail.hostConfig.networkMode.ifBlank {
                stringResource(R.string.not_available)
            },
        )
        val networks = detail.networkSettings.networks
        if (networks.isEmpty()) {
            InfoRow(stringResource(R.string.portainer_network_ip), stringResource(R.string.not_available))
        } else {
            networks.forEach { (name, net) ->
                InfoRow(name, net.ipAddress.ifBlank { stringResource(R.string.not_available) })
            }
        }
    }

    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

    InfoSection(
        title = stringResource(R.string.portainer_section_volumes),
        icon = Icons.Default.Storage,
    ) {
        if (detail.mounts.isEmpty()) {
            Text(
                text = stringResource(R.string.portainer_volumes_empty),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        } else {
            detail.mounts.forEach { mount ->
                VolumeChip(mount = mount)
            }
        }
    }
}

@Composable
private fun ContainerHeaderCard(
    detail: com.homelab.app.data.remote.dto.portainer.ContainerDetail,
    onAction: (ContainerAction) -> Unit,
    modifier: Modifier = Modifier,
) {
    val statusLabel =
        when {
            detail.state.paused -> stringResource(R.string.portainer_paused)
            detail.state.running -> stringResource(R.string.portainer_running)
            else -> stringResource(R.string.portainer_stopped)
        }
    val uptimeSeconds = calculateUptimeSeconds(detail.state.startedAt)
    val uptimeLabel =
        uptimeSeconds?.let {
            ResourceFormatters.formatUptimeHours(it.toDouble(), androidx.compose.ui.platform.LocalContext.current)
        } ?: detail.state.status.ifBlank { stringResource(R.string.not_available) }

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = modifier,
    ) {
        Column(modifier = Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(
                    text = detail.displayName,
                    style = MaterialTheme.typography.titleLarge,
                    modifier = Modifier.weight(1f),
                    maxLines = 1,
                )
                val pillStatus = if (detail.state.paused) "paused" else detail.state.status
                StatusPill(label = statusLabel, status = pillStatus)
            }

            Text(
                text = detail.config.image.ifBlank { stringResource(R.string.not_available) },
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )

            Text(
                text = "${stringResource(R.string.beszel_uptime)}: $uptimeLabel",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )

            val actions =
                buildList {
                    if (detail.state.running && !detail.state.paused) {
                        add(
                            ActionSegment(
                                stringResource(R.string.portainer_stop),
                                Icons.Default.Stop,
                                StatusRed,
                            ) { onAction(ContainerAction.stop) },
                        )
                        add(
                            ActionSegment(
                                stringResource(R.string.portainer_restart),
                                Icons.Default.Refresh,
                                MaterialTheme.colorScheme.primary,
                            ) {
                                onAction(ContainerAction.restart)
                            },
                        )
                        add(
                            ActionSegment(
                                stringResource(R.string.portainer_pause),
                                Icons.Default.Pause,
                                MaterialTheme.colorScheme.primary,
                            ) {
                                onAction(ContainerAction.pause)
                            },
                        )
                    } else if (detail.state.paused) {
                        add(
                            ActionSegment(
                                stringResource(R.string.portainer_resume),
                                Icons.Default.PlayArrow,
                                StatusGreen,
                            ) { onAction(ContainerAction.unpause) },
                        )
                        add(
                            ActionSegment(
                                stringResource(R.string.portainer_stop),
                                Icons.Default.Stop,
                                StatusRed,
                            ) { onAction(ContainerAction.stop) },
                        )
                    } else {
                        add(
                            ActionSegment(
                                stringResource(R.string.portainer_start),
                                Icons.Default.PlayArrow,
                                StatusGreen,
                            ) { onAction(ContainerAction.start) },
                        )
                    }
                }
            ActionSegmentGroup(actions = actions)
        }
    }
}

@Composable
private fun StatusPill(
    label: String,
    status: String,
) {
    val tone =
        when (status.lowercase()) {
            "running" -> StatusTone.Ok
            "paused" -> StatusTone.Warning
            "dead" -> StatusTone.Error
            else -> StatusTone.Unknown
        }
    StatusBadge(tone, label)
}

private data class ActionSegment(
    val label: String,
    val icon: androidx.compose.ui.graphics.vector.ImageVector,
    val color: Color,
    val onClick: () -> Unit,
)

@Composable
private fun ActionSegmentGroup(actions: List<ActionSegment>) {
    if (actions.isEmpty()) return
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
        actions.forEach { action ->
            ActionTile(action.icon, action.label, action.onClick, Modifier.weight(1f), tint = action.color)
        }
    }
}

@Composable
private fun InfoSection(
    title: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(icon, contentDescription = title, tint = ServiceType.PORTAINER.primaryColor, modifier = Modifier.size(20.dp))
            Text(text = title, style = MaterialTheme.typography.titleMedium)
        }
        content()
    }
}

@Composable
private fun VolumeChip(mount: com.homelab.app.data.remote.dto.portainer.ContainerMount) {
    TileCard {
        Column(modifier = Modifier.padding(Spacing.m), verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s), verticalAlignment = Alignment.CenterVertically) {
                Tag(mount.type)
                Text(text = mount.destination, style = MaterialTheme.typography.labelLarge)
            }
            if (mount.source.isNotBlank()) {
                Text(
                    text = mount.source,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun StatsTabContent(stats: com.homelab.app.data.remote.dto.portainer.ContainerStats?) {
    if (stats == null) {
        Box(modifier = Modifier.fillMaxWidth().height(200.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = ServiceType.PORTAINER.primaryColor)
        }
        return
    }

    // CPU Calculation (simplified)
    val cpuDelta = stats.cpu_stats.cpu_usage.total_usage - stats.precpu_stats.cpu_usage.total_usage
    val systemDelta = (stats.cpu_stats.system_cpu_usage ?: 0) - (stats.precpu_stats.system_cpu_usage ?: 0)
    var cpuPercent = 0.0
    if (systemDelta > 0.0 && cpuDelta > 0.0) {
        cpuPercent = (cpuDelta.toDouble() / systemDelta.toDouble()) * (stats.cpu_stats.online_cpus ?: 1) * 100.0
    }

    // Mem Calculation (simplified)
    val memUsage = stats.memory_stats.usage - (stats.memory_stats.stats?.cache ?: 0)
    val memLimit = stats.memory_stats.limit
    val memPercent = if (memLimit > 0) (memUsage.toDouble() / memLimit.toDouble()) * 100 else 0.0
    val context = androidx.compose.ui.platform.LocalContext.current
    val memoryLabel =
        if (memLimit > 0) {
            "${com.homelab.app.util.ResourceFormatters.formatBytes(
                memUsage.toDouble(),
                context,
            )} / ${com.homelab.app.util.ResourceFormatters.formatBytes(memLimit.toDouble(), context)}"
        } else {
            stringResource(R.string.not_available)
        }

    val totalRx = stats.networks?.values?.sumOf { it.rx_bytes } ?: 0L
    val totalTx = stats.networks?.values?.sumOf { it.tx_bytes } ?: 0L
    val totalNet = totalRx + totalTx

    val cpuProgress = (cpuPercent / 100.0).coerceIn(0.0, 1.0).toFloat()
    val memProgress = (memPercent / 100.0).coerceIn(0.0, 1.0).toFloat()
    val memPercentLabel = if (memLimit > 0) ResourceFormatters.formatPercent(memPercent) else stringResource(R.string.not_available)

    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        TileCard {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = stringResource(R.string.portainer_cpu_usage),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text(
                    text = ResourceFormatters.formatPercent(cpuPercent),
                    style = MaterialTheme.typography.titleLarge,
                )
                Meter(cpuProgress, fill = loadColor(cpuProgress, ServiceType.PORTAINER.primaryColor), height = 6.dp)
            }
        }

        TileCard {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = stringResource(R.string.beszel_memory),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text(
                    text = memoryLabel,
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Meter(memProgress, fill = loadColor(memProgress, ServiceType.PORTAINER.primaryColor), height = 6.dp)
                Text(
                    text = stringResource(R.string.portainer_memory_percent) + ": " + memPercentLabel,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }

        if (stats.networks != null && stats.networks.isNotEmpty()) {
            TileCard {
                Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = stringResource(R.string.portainer_section_network),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    InfoRow(
                        label = stringResource(R.string.beszel_download),
                        value =
                            com.homelab.app.util.ResourceFormatters
                                .formatBytes(totalRx.toDouble(), context),
                    )
                    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    InfoRow(
                        label = stringResource(R.string.beszel_upload),
                        value =
                            com.homelab.app.util.ResourceFormatters
                                .formatBytes(totalTx.toDouble(), context),
                    )
                    if (totalNet > 0) {
                        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                        InfoRow(
                            label = stringResource(R.string.beszel_network_io),
                            value =
                                com.homelab.app.util.ResourceFormatters
                                    .formatBytes(totalNet.toDouble(), context),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun EnvTabContent(detail: com.homelab.app.data.remote.dto.portainer.ContainerDetail?) {
    val env =
        detail
            ?.config
            ?.env
            .orEmpty()
            .filter { it.isNotBlank() }
    if (env.isEmpty()) {
        Text(
            text = stringResource(R.string.portainer_env_empty),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        return
    }

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        env.forEach { entry ->
            val parts = entry.split("=", limit = 2)
            val key = parts.firstOrNull().orEmpty()
            val value = parts.getOrNull(1).orEmpty()
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    text = key,
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text(
                    text = if (value.isNotBlank()) value else stringResource(R.string.not_available),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurface,
                )
            }
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
        }
    }
}

@Composable
private fun LogsTabContent(logs: String?) {
    if (logs == null) {
        Box(modifier = Modifier.fillMaxWidth().height(200.dp), contentAlignment = Alignment.Center) {
            CircularProgressIndicator(color = ServiceType.PORTAINER.primaryColor)
        }
        return
    }

    // Only the tail: laying out a very long text would freeze the screen
    CodeBlock(logs.takeLast(5000))
}

@Composable
private fun InfoRow(
    label: String,
    value: String,
) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 12.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.weight(1f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            softWrap = false,
        )
        Spacer(modifier = Modifier.width(12.dp))
        Text(
            text = value,
            style = MaterialTheme.typography.titleSmall,
            modifier = Modifier.weight(1f),
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            softWrap = false,
            textAlign = androidx.compose.ui.text.style.TextAlign.End,
        )
    }
}

@Composable
private fun ComposeTabContent(composeFile: String?) {
    if (composeFile == null) return

    CodeBlock(composeFile)
}

private fun calculateUptimeSeconds(startedAt: String?): Long? {
    if (startedAt.isNullOrBlank()) return null
    return runCatching {
        val started = Instant.parse(startedAt)
        val now = Instant.now()
        kotlin.math.max(0, now.epochSecond - started.epochSecond)
    }.getOrNull()
}
