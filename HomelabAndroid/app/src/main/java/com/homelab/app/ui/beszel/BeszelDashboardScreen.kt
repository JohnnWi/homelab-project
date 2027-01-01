package com.homelab.app.ui.beszel

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.beszel.BeszelSystem
import com.homelab.app.data.remote.dto.beszel.BeszelSystemStatus
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.capacityColor
import com.homelab.app.ui.components.loadColor
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusPurple
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ResourceFormatters
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import java.text.NumberFormat
import java.util.*

private const val BESZEL_AUTO_REFRESH_MS = 60_000L

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BeszelDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    onNavigateToSystem: (String) -> Unit,
    viewModel: BeszelViewModel = hiltViewModel(),
) {
    val systemsState by viewModel.systemsState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val beszelAccent = ServiceType.BESZEL.primaryColor

    val lifecycleOwner = LocalLifecycleOwner.current
    LaunchedEffect(Unit) {
        lifecycleOwner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            viewModel.fetchSystems()
            while (isActive) {
                delay(BESZEL_AUTO_REFRESH_MS)
                viewModel.refreshSystems()
            }
        }
    }

    ServicePage(
        ServiceType.BESZEL,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.service_beszel)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchSystems() }) {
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
            when (val state = systemsState) {
                is UiState.Loading, is UiState.Idle -> {
                    LoadingScreen(Modifier.padding(paddingValues))
                }

                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { viewModel.fetchSystems() },
                        modifier =
                            Modifier
                                .fillMaxSize()
                                .padding(paddingValues),
                    )
                }

                is UiState.Offline -> {
                    ErrorScreen(
                        message = "",
                        onRetry = { viewModel.fetchSystems() },
                        isOffline = true,
                        modifier =
                            Modifier
                                .fillMaxSize()
                                .padding(paddingValues),
                    )
                }

                is UiState.Success -> {
                    val systems = state.data
                    LazyVerticalGrid(
                        columns = GridCells.Fixed(1),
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

                        item(span = { GridItemSpan(maxLineSpan) }) {
                            OverviewCard(systems = systems)
                        }

                        if (systems.isEmpty()) {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                StateMessage(icon = Icons.Default.Dns, title = stringResource(R.string.beszel_no_systems))
                            }
                        } else {
                            items(systems, key = { it.id }) { sys ->
                                SystemCard(system = sys, onClick = { onNavigateToSystem(sys.id) })
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun OverviewCard(systems: List<BeszelSystem>) {
    val onlineCount = systems.count { it.isOnline }
    val offlineCount = systems.count { it.isOffline }
    val beszelColor = ServiceType.BESZEL.primaryColor

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier.padding(16.dp).fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconTile(Icons.Default.Dns, tint = beszelColor, size = 44.dp)
            Spacer(modifier = Modifier.width(14.dp))
            Column {
                Text(
                    stringResource(R.string.beszel_monitored_servers),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Text("${systems.size}", style = MaterialTheme.typography.headlineSmall)
            }
            Spacer(modifier = Modifier.weight(1f))
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    StatusDot(StatusTone.Ok)
                    Text(
                        "$onlineCount ${stringResource(R.string.home_status_online)}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                    StatusDot(if (offlineCount > 0) StatusTone.Error else StatusTone.Unknown)
                    Text(
                        "$offlineCount ${stringResource(R.string.home_status_offline)}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}

@Composable
private fun SystemCard(
    system: BeszelSystem,
    onClick: () -> Unit,
) {
    val isUp = system.isOnline
    val beszelColor = ServiceType.BESZEL.primaryColor
    val memoryColor = StatusPurple // Purple matching iOS

    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isPressed) 0.98f else 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessLow),
        label = "BouncyScale",
    )
    val haptic = androidx.compose.ui.platform.LocalHapticFeedback.current

    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier =
            Modifier
                .fillMaxWidth()
                .scale(scale)
                .clickable(
                    interactionSource = interactionSource,
                    indication = null,
                    onClick = {
                        haptic.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress)
                        onClick()
                    },
                ),
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            // Header
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(system.name, style = MaterialTheme.typography.titleMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    val (statusTone, statusLabel) =
                        when (system.systemStatus) {
                            BeszelSystemStatus.UP -> StatusTone.Ok to stringResource(R.string.home_status_online)
                            BeszelSystemStatus.DOWN -> StatusTone.Error to stringResource(R.string.home_status_offline)
                            BeszelSystemStatus.PAUSED ->
                                StatusTone.Unknown to stringResource(R.string.beszel_status_paused)
                            BeszelSystemStatus.PENDING ->
                                StatusTone.Unknown to stringResource(R.string.beszel_status_pending)
                            BeszelSystemStatus.UNKNOWN -> StatusTone.Unknown to system.status
                        }
                    StatusMark(statusTone, statusLabel)
                    Icon(
                        Icons.Default.ChevronRight,
                        contentDescription = stringResource(R.string.beszel_system_details),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(18.dp),
                    )
                }
            }

            Spacer(modifier = Modifier.height(14.dp))

            if (isUp && system.info != null) {
                val info = system.info
                val extraDiskPercent =
                    info.efs
                        ?.values
                        ?.filterNotNull()
                        ?.maxOrNull()
                        ?: 0.0

                // Metrics
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    MetricBar(
                        icon = Icons.Default.Memory,
                        iconColor = beszelColor,
                        label = stringResource(R.string.beszel_cpu),
                        value = info.cpuValue,
                        barColor = beszelColor,
                    )
                    MetricBar(
                        icon = Icons.Default.SdCard,
                        iconColor = memoryColor,
                        label = stringResource(R.string.beszel_ram),
                        value = info.mpValue,
                        barColor = memoryColor,
                    )
                    DualDiskMetricBar(
                        icon = Icons.Default.Storage,
                        iconColor = StatusBlue,
                        label = stringResource(R.string.beszel_disk),
                        rootPercent = info.dpValue,
                        extraPercent = extraDiskPercent,
                        barColor = StatusBlue,
                    )
                }

                Spacer(modifier = Modifier.height(14.dp))
            }

            // Host text
            Text(system.host, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun MetricBar(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    iconColor: Color,
    label: String,
    value: Double,
    barColor: Color,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, contentDescription = label, modifier = Modifier.size(16.dp), tint = iconColor)
            Spacer(modifier = Modifier.width(6.dp))
            Text(label, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(modifier = Modifier.weight(1f))
            Text(
                ResourceFormatters.formatPercent(value),
                style = MaterialTheme.typography.labelMedium,
                color = loadColor((value / 100.0).toFloat(), MaterialTheme.colorScheme.onSurface),
            )
        }

        SingleBar(percent = value, barColor = loadColor((value / 100.0).toFloat(), barColor))
    }
}

@Composable
private fun DualDiskMetricBar(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    iconColor: Color,
    label: String,
    rootPercent: Double,
    extraPercent: Double,
    barColor: Color,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Icon(icon, contentDescription = null, modifier = Modifier.size(16.dp), tint = iconColor)
            Spacer(modifier = Modifier.width(6.dp))
            Text(label, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(modifier = Modifier.weight(1f))
            // Root disk percentage (primary)
            Text(
                ResourceFormatters.formatPercent(rootPercent),
                style = MaterialTheme.typography.labelMedium,
                color = capacityColor((rootPercent / 100.0).toFloat(), MaterialTheme.colorScheme.onSurface),
            )
        }

        // Root bar
        SingleBar(percent = rootPercent, barColor = capacityColor((rootPercent / 100.0).toFloat(), barColor))

        if (extraPercent > 0.0) {
            // Extra filesystems percentage, same style as other metrics
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                Text(
                    ResourceFormatters.formatPercent(extraPercent),
                    style = MaterialTheme.typography.labelMedium,
                    color = capacityColor((extraPercent / 100.0).toFloat(), MaterialTheme.colorScheme.onSurface),
                )
            }
            SingleBar(percent = extraPercent, barColor = capacityColor((extraPercent / 100.0).toFloat(), barColor))
        }
    }
}

@Composable
private fun SingleBar(
    percent: Double,
    barColor: Color,
) {
    val pct = (percent / 100.0).coerceIn(0.0, 1.0).toFloat()
    val animatedPct by animateFloatAsState(targetValue = pct, animationSpec = spring(dampingRatio = 0.8f))

    Meter(animatedPct, barColor, height = 6.dp)
}

@Composable
private fun InfoChip(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    iconColor: Color,
    text: String,
) {
    Surface(shape = ChipShape, color = MaterialTheme.colorScheme.surfaceContainer) {
        Row(
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Icon(icon, contentDescription = text, modifier = Modifier.size(10.dp), tint = iconColor)
            Text(text, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun NetworkLabel(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    color: Color,
    text: String,
) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Icon(icon, contentDescription = text, modifier = Modifier.size(12.dp), tint = color)
        Text(text, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

// --- Formatters moved to ResourceFormatters ---
