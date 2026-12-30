package com.homelab.app.ui.adguard

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.collectIsPressedAsState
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.ListAlt
import androidx.compose.material.icons.automirrored.filled.Rule
import androidx.compose.material.icons.filled.AutoGraph
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Block
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Gavel
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.adguard.AdGuardStats
import com.homelab.app.data.remote.dto.adguard.AdGuardTopItem
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.ActionTile
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.KeyValueRow
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelCard
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StackedBarChart
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.NumberFormat
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AdGuardHomeDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    onNavigateToQueryLog: (String) -> Unit,
    onNavigateToFilters: () -> Unit,
    onNavigateToRewrites: () -> Unit,
    onNavigateToUserRules: () -> Unit,
    onNavigateToBlockedServices: () -> Unit,
    viewModel: AdGuardHomeViewModel = hiltViewModel(),
) {
    val status by viewModel.status.collectAsStateWithLifecycle()
    val stats by viewModel.stats.collectAsStateWithLifecycle()
    val topQueried by viewModel.topQueried.collectAsStateWithLifecycle()
    val topBlocked by viewModel.topBlocked.collectAsStateWithLifecycle()
    val topClients by viewModel.topClients.collectAsStateWithLifecycle()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val isToggling by viewModel.isTogglingProtection.collectAsStateWithLifecycle()
    val actionError by viewModel.actionError.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val accent = ServiceType.ADGUARD_HOME.primaryColor
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f

    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(Unit) {
        viewModel.fetchDashboard()
    }

    LaunchedEffect(actionError) {
        actionError?.let {
            snackbarHostState.showSnackbar(it)
            viewModel.clearActionError()
        }
    }

    ServicePage(
        ServiceType.ADGUARD_HOME,
        snackbarHost = { SnackbarHost(snackbarHostState) },
        topBar = {
            TopAppBar(
                title = { Text(text = stringResource(R.string.service_adguard_home)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchDashboard(force = true) }) {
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
                        onRetry = { state.retryAction?.invoke() ?: viewModel.fetchDashboard() },
                        modifier = Modifier.padding(paddingValues),
                    )
                }
                is UiState.Offline -> {
                    ErrorScreen(
                        message = "",
                        onRetry = { viewModel.fetchDashboard() },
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

                        item(span = { GridItemSpan(maxLineSpan) }) {
                            ProtectionCard(
                                enabled = status?.protectionEnabled == true,
                                isToggling = isToggling,
                                onToggle = { duration -> viewModel.toggleProtection(duration) },
                            )
                        }

                        if (stats != null) {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                AdGuardSectionHeader(title = stringResource(R.string.adguard_overview))
                            }
                            item {
                                StatCard(
                                    icon = Icons.Default.AutoGraph,
                                    iconBg = ServiceType.ADGUARD_HOME.primaryColor,
                                    value = formatNum(stats!!.numDnsQueries),
                                    label = stringResource(R.string.adguard_total_queries),
                                    onClick = { onNavigateToQueryLog("all") },
                                )
                            }
                            item {
                                StatCard(
                                    icon = Icons.Default.Block,
                                    iconBg = StatusRed,
                                    value = formatNum(stats!!.numBlockedFiltering),
                                    label = stringResource(R.string.adguard_blocked),
                                    onClick = { onNavigateToQueryLog("blocked") },
                                )
                            }
                            item {
                                val pct =
                                    if (stats!!.numDnsQueries > 0) {
                                        (stats!!.numBlockedFiltering.toDouble() / stats!!.numDnsQueries.toDouble()) * 100.0
                                    } else {
                                        0.0
                                    }
                                StatCard(
                                    icon = Icons.Default.BarChart,
                                    iconBg = StatusOrange,
                                    value = String.format(Locale.getDefault(), "%.1f%%", pct),
                                    label = stringResource(R.string.adguard_blocked_percent),
                                )
                            }
                            item {
                                val avgMs = stats!!.avgProcessingTime * 1000.0
                                StatCard(
                                    icon = Icons.Default.Info,
                                    iconBg = StatusBlue,
                                    value = String.format(Locale.getDefault(), "%.2f ms", avgMs),
                                    label = stringResource(R.string.adguard_avg_processing),
                                )
                            }

                            item(span = { GridItemSpan(maxLineSpan) }) {
                                QueryChartSection(stats = stats!!)
                            }
                        }

                        item(span = { GridItemSpan(maxLineSpan) }) {
                            QuickActionsSection(
                                onNavigateToRewrites = onNavigateToRewrites,
                                onNavigateToQueryLog = { onNavigateToQueryLog("all") },
                                onNavigateToUserRules = onNavigateToUserRules,
                                onNavigateToFilters = onNavigateToFilters,
                                onNavigateToBlockedServices = onNavigateToBlockedServices,
                            )
                        }

                        if (status != null) {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                AdGuardSectionHeader(title = stringResource(R.string.adguard_server_info))
                            }
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                HomelabPanel {
                                    PanelRows(
                                        listOf(
                                            stringResource(R.string.adguard_version) to status?.version.orEmpty(),
                                            stringResource(R.string.adguard_dns_address) to
                                                status?.dnsAddresses?.joinToString(", ").orEmpty(),
                                            stringResource(R.string.adguard_dns_port) to status?.dnsPort?.toString().orEmpty(),
                                            stringResource(R.string.adguard_http_port) to status?.httpPort?.toString().orEmpty(),
                                        ),
                                    ) { (label, value) -> KeyValueRow(label, value.ifBlank { "—" }) }
                                }
                            }
                        }

                        if (topQueried.isNotEmpty()) {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                TopListSection(
                                    title = stringResource(R.string.adguard_top_queried),
                                    items = topQueried,
                                    accent = ServiceType.ADGUARD_HOME.primaryColor,
                                )
                            }
                        }

                        if (topBlocked.isNotEmpty()) {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                TopListSection(title = stringResource(R.string.adguard_top_blocked), items = topBlocked, accent = StatusRed)
                            }
                        }

                        if (topClients.isNotEmpty()) {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                TopListSection(
                                    title = stringResource(R.string.adguard_top_clients),
                                    items = topClients,
                                    accent = StatusGreen,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ProtectionCard(
    enabled: Boolean,
    isToggling: Boolean,
    onToggle: (durationSeconds: Int?) -> Unit,
) {
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f
    var showDialog by remember { mutableStateOf(false) }

    if (showDialog) {
        AlertDialog(
            onDismissRequest = { showDialog = false },
            title = {
                Text(
                    if (enabled) {
                        stringResource(R.string.adguard_disable_protection)
                    } else {
                        stringResource(R.string.adguard_enable_protection)
                    },
                )
            },
            text = {
                Column {
                    if (enabled) {
                        for (minutes in listOf(15, 30, 60)) {
                            TextButton(
                                onClick = {
                                    showDialog = false
                                    onToggle(minutes * 60)
                                },
                                modifier = Modifier.fillMaxWidth(),
                            ) {
                                Text(stringResource(R.string.adguard_disable_for_minutes, minutes))
                            }
                        }
                        TextButton(
                            onClick = {
                                showDialog = false
                                onToggle(null)
                            },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(stringResource(R.string.adguard_disable), color = MaterialTheme.colorScheme.error)
                        }
                    } else {
                        Text(stringResource(R.string.adguard_resume_protection_desc))
                        TextButton(
                            onClick = {
                                showDialog = false
                                onToggle(null)
                            },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Text(stringResource(R.string.adguard_enable))
                        }
                    }
                }
            },
            confirmButton = {},
            dismissButton = {
                TextButton(onClick = { showDialog = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }

    val haptic = androidx.compose.ui.platform.LocalHapticFeedback.current
    val interactionSource =
        remember {
            androidx.compose.foundation.interaction
                .MutableInteractionSource()
        }
    val isPressed by interactionSource.collectIsPressedAsState()
    val scale by androidx.compose.animation.core.animateFloatAsState(
        targetValue = if (isPressed) 0.98f else 1f,
        animationSpec =
            androidx.compose.animation.core.spring(
                dampingRatio = androidx.compose.animation.core.Spring.DampingRatioNoBouncy,
                stiffness = androidx.compose.animation.core.Spring.StiffnessLow,
            ),
    )

    val color = if (enabled) StatusGreen else StatusRed

    Surface(
        modifier =
            Modifier
                .fillMaxWidth()
                .scale(scale)
                .clickable(
                    interactionSource = interactionSource,
                    indication = null,
                    enabled = !isToggling,
                    onClick = {
                        haptic.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove)
                        if (enabled) showDialog = true else onToggle(null)
                    },
                ),
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Row(
            modifier = Modifier.padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconTile(if (enabled) Icons.Default.CheckCircle else Icons.Default.Block, tint = color, size = 56.dp)

            Spacer(modifier = Modifier.width(14.dp))

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text =
                        if (enabled) {
                            stringResource(
                                R.string.adguard_protection_enabled,
                            )
                        } else {
                            stringResource(R.string.adguard_protection_paused)
                        },
                    style = MaterialTheme.typography.titleSmall,
                )
                Text(
                    text = if (enabled) stringResource(R.string.adguard_tap_to_pause) else stringResource(R.string.adguard_tap_to_resume),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            if (isToggling) {
                CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = color)
            }
        }
    }
}

@Composable
private fun StatCard(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    iconBg: Color,
    value: String,
    label: String,
    onClick: (() -> Unit)? = null,
) {
    MetricTile(label = label, value = value, icon = icon, tint = iconBg, onClick = onClick)
}

@Composable
private fun QueryChartSection(stats: AdGuardStats) {
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        AdGuardSectionHeader(title = stringResource(R.string.adguard_query_activity))
        Surface(
            shape = PanelShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
            border = panelBorder(),
        ) {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                val maxValue = (stats.dnsQueries.maxOrNull() ?: 0).coerceAtLeast(1)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Column(
                        modifier = Modifier.width(44.dp).height(140.dp),
                        verticalArrangement = Arrangement.SpaceBetween,
                        horizontalAlignment = Alignment.End,
                    ) {
                        Text(
                            text = formatNum(maxValue.toLong()),
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Text(
                            text = formatNum((maxValue / 2).toLong()),
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Text(text = "0", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Spacer(modifier = Modifier.width(8.dp))
                    AdGuardQueryChart(
                        total = stats.dnsQueries,
                        blocked = stats.blockedFiltering,
                        allowedColor = StatusGreen,
                        blockedColor = StatusRed,
                        modifier = Modifier.weight(1f).height(140.dp),
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    LegendDot(color = StatusGreen, label = stringResource(R.string.adguard_allowed))
                    LegendDot(color = StatusRed, label = stringResource(R.string.adguard_blocked_label))
                }
            }
        }
    }
}

@Composable
private fun LegendDot(
    color: Color,
    label: String,
) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).background(color, CircleShape))
        Spacer(modifier = Modifier.width(6.dp))
        Text(text = label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun AdGuardQueryChart(
    total: List<Int>,
    blocked: List<Int>,
    allowedColor: Color,
    blockedColor: Color,
    modifier: Modifier = Modifier,
) {
    if (total.isEmpty()) {
        Text(
            text = stringResource(R.string.adguard_no_data),
            style = MaterialTheme.typography.labelSmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        return
    }
    StackedBarChart(total = total, part = blocked, restColor = allowedColor, partColor = blockedColor, modifier = modifier)
}

@Composable
private fun QuickActionsSection(
    onNavigateToRewrites: () -> Unit,
    onNavigateToQueryLog: () -> Unit,
    onNavigateToUserRules: () -> Unit,
    onNavigateToFilters: () -> Unit,
    onNavigateToBlockedServices: () -> Unit,
) {
    val accent = ServiceType.ADGUARD_HOME.primaryColor
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
        AdGuardSectionHeader(title = stringResource(R.string.adguard_quick_actions))
        PanelCard(onClick = onNavigateToRewrites) {
            PanelRow(
                title = stringResource(R.string.adguard_dns_rewrites),
                modifier = Modifier.padding(horizontal = Spacing.l, vertical = Spacing.xs),
                leading = { IconTile(Icons.Default.Link, tint = accent) },
                trailing = {
                    Icon(
                        Icons.AutoMirrored.Filled.KeyboardArrowRight,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                },
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
            QuickActionCard(stringResource(R.string.adguard_query_log), Icons.AutoMirrored.Filled.ListAlt, accent, onNavigateToQueryLog)
            QuickActionCard(stringResource(R.string.adguard_user_rules), Icons.AutoMirrored.Filled.Rule, accent, onNavigateToUserRules)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
            QuickActionCard(stringResource(R.string.adguard_filter_lists), Icons.Default.Gavel, accent, onNavigateToFilters)
            QuickActionCard(stringResource(R.string.adguard_blocked_services), Icons.Default.Block, accent, onNavigateToBlockedServices)
        }
    }
}

@Composable
private fun RowScope.QuickActionCard(
    title: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    color: Color,
    onClick: () -> Unit,
) {
    ActionTile(icon = icon, label = title, onClick = onClick, modifier = Modifier.weight(1f), tint = color)
}

@Composable
private fun TopListSection(
    title: String,
    items: List<AdGuardTopItem>,
    accent: Color,
) {
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        AdGuardSectionHeader(title = title)
        Surface(
            shape = PanelShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
            border = panelBorder(),
        ) {
            Column {
                val trimmed = items.take(10)
                val maxValue = trimmed.maxOfOrNull { it.count }?.coerceAtLeast(1) ?: 1
                trimmed.forEachIndexed { index, item ->
                    TopItemRow(rank = index + 1, label = item.name, value = item.count, maxValue = maxValue, accent = accent)
                    if (index < trimmed.lastIndex) {
                        androidx.compose.material3.HorizontalDivider(
                            modifier = Modifier.padding(start = 56.dp),
                            color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = if (isDarkTheme) 0.56f else 0.46f),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun TopItemRow(
    rank: Int,
    label: String,
    value: Long,
    maxValue: Long,
    accent: Color,
) {
    Column(
        modifier = Modifier.padding(horizontal = Spacing.l, vertical = Spacing.m),
        verticalArrangement = Arrangement.spacedBy(Spacing.s),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
            Text(
                text = rank.toString(),
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.width(20.dp),
            )
            Text(
                text = label,
                style = MaterialTheme.typography.bodyMedium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(text = formatNum(value), style = MaterialTheme.typography.labelLarge)
        }
        Meter((value.toFloat() / maxValue.toFloat()).coerceAtLeast(0.05f), accent, height = 6.dp)
    }
}

private fun formatNum(value: Long): String = NumberFormat.getInstance().format(value)
