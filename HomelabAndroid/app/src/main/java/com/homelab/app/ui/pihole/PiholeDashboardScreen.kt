package com.homelab.app.ui.pihole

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
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ListAlt
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.pihole.PiholeTopClient
import com.homelab.app.data.remote.dto.pihole.PiholeTopItem
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.PanelRow
import com.homelab.app.ui.components.PanelRows
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusRed
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.*

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PiholeDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    onNavigateToDomains: () -> Unit,
    onNavigateToQueryLog: () -> Unit,
    viewModel: PiholeViewModel = hiltViewModel(),
) {
    val stats by viewModel.stats.collectAsStateWithLifecycle()
    val blocking by viewModel.blocking.collectAsStateWithLifecycle()
    val topBlocked by viewModel.topBlocked.collectAsStateWithLifecycle()
    val topDomains by viewModel.topDomains.collectAsStateWithLifecycle()
    val topClients by viewModel.topClients.collectAsStateWithLifecycle()
    val history by viewModel.history.collectAsStateWithLifecycle()
    val isToggling by viewModel.isToggling.collectAsStateWithLifecycle()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val actionError by viewModel.actionError.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()

    val snackbarHostState = remember { SnackbarHostState() }

    LaunchedEffect(Unit) {
        viewModel.fetchAll()
    }

    LaunchedEffect(actionError) {
        actionError?.let {
            snackbarHostState.showSnackbar(it)
            viewModel.clearActionError()
        }
    }

    ServicePage(
        ServiceType.PIHOLE,
        snackbarHost = { SnackbarHost(snackbarHostState) },
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.service_pihole)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    IconButton(onClick = { viewModel.fetchAll() }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
            )
        },
    ) { paddingValues ->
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

                    // Blocking Card
                    item(span = { GridItemSpan(maxLineSpan) }) {
                        val isBlocking = blocking?.isEnabled == true
                        BlockingCard(
                            isBlocking = isBlocking,
                            isToggling = isToggling,
                            onToggle = { timer -> viewModel.toggleBlocking(timer) },
                        )
                    }

                    // Gravity info
                    if (stats != null) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            SectionHeader(stringResource(R.string.pihole_overview_title))
                        }
                        item {
                            StatCard(
                                icon = Icons.Default.Search,
                                iconBg = ServiceType.PIHOLE.primaryColor,
                                value = formatNum(stats!!.queries.total),
                                label = stringResource(R.string.pihole_total_queries),
                            )
                        }
                        item {
                            StatCard(
                                icon = Icons.Default.PanTool,
                                iconBg = StatusRed,
                                value = formatNum(stats!!.queries.blocked),
                                label = stringResource(R.string.pihole_blocked),
                            )
                        }
                        item {
                            StatCard(
                                icon = Icons.Default.BarChart,
                                iconBg = StatusOrange,
                                value = String.format("%.1f%%", stats!!.queries.percent_blocked),
                                label = stringResource(R.string.pihole_percentage),
                            )
                        }
                        item {
                            StatCard(
                                icon = Icons.Default.Language,
                                iconBg = StatusBlue,
                                value = formatNum(stats!!.queries.unique_domains),
                                label = stringResource(R.string.pihole_domains),
                            )
                        }

                        item(span = { GridItemSpan(maxLineSpan) }) { QueryActivitySection(stats = stats!!) }
                    }

                    if (stats != null) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            PiholeToolsCard(
                                stats = stats!!,
                                onNavigateToDomains = onNavigateToDomains,
                                onNavigateToQueryLog = onNavigateToQueryLog,
                            )
                        }
                    }

                    if (topBlocked.isNotEmpty()) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            TopListSection(
                                title = stringResource(R.string.pihole_top_blocked),
                                items = topBlocked,
                                rankColor = ServiceType.PIHOLE.primaryColor,
                            )
                        }
                    }

                    if (topDomains.isNotEmpty()) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            TopDomainsSection(topDomains = topDomains)
                        }
                    }

                    if (topClients.isNotEmpty()) {
                        item(span = { GridItemSpan(maxLineSpan) }) {
                            TopClientsSection(topClients = topClients)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun BlockingCard(
    isBlocking: Boolean,
    isToggling: Boolean,
    onToggle: (timer: Int?) -> Unit,
) {
    var showDialog by remember { mutableStateOf(false) }
    var showCustomDialog by remember { mutableStateOf(false) }
    var customMinutes by remember { mutableStateOf("") }

    if (showDialog) {
        AlertDialog(
            onDismissRequest = { showDialog = false },
            title = { Text(stringResource(R.string.pihole_blocking_disabled_desc)) },
            text = {
                Column {
                    TextButton(onClick = {
                        onToggle(null)
                        showDialog = false
                    }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.pihole_disable_permanently), color = MaterialTheme.colorScheme.error)
                    }
                    TextButton(onClick = {
                        onToggle(3600)
                        showDialog = false
                    }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.pihole_disable_1h))
                    }
                    TextButton(onClick = {
                        onToggle(300)
                        showDialog = false
                    }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.pihole_disable_5m))
                    }
                    TextButton(onClick = {
                        onToggle(60)
                        showDialog = false
                    }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.pihole_disable_1m))
                    }
                    TextButton(onClick = {
                        showDialog = false
                        customMinutes = ""
                        showCustomDialog = true
                    }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.pihole_disable_custom))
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

    if (showCustomDialog) {
        AlertDialog(
            onDismissRequest = { showCustomDialog = false },
            title = { Text(stringResource(R.string.pihole_custom_disable_title)) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(stringResource(R.string.pihole_custom_disable_desc))
                    OutlinedTextField(
                        value = customMinutes,
                        onValueChange = { customMinutes = it.filter(Char::isDigit).take(4) },
                        singleLine = true,
                        label = { Text(stringResource(R.string.pihole_custom_disable_minutes)) },
                        shape = FieldShape,
                    )
                }
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        val minutes = customMinutes.toIntOrNull()
                        if (minutes != null && minutes > 0) {
                            onToggle(minutes * 60)
                        }
                        showCustomDialog = false
                    },
                    enabled = customMinutes.toIntOrNull()?.let { it > 0 } == true,
                ) {
                    Text(stringResource(R.string.confirm))
                }
            },
            dismissButton = {
                TextButton(onClick = { showCustomDialog = false }) {
                    Text(stringResource(R.string.cancel))
                }
            },
        )
    }

    val haptic = androidx.compose.ui.platform.LocalHapticFeedback.current
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isPressed) 0.98f else 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessLow),
    )

    val runColor = StatusGreen
    val stopColor = StatusRed
    val color = if (isBlocking) runColor else stopColor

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
                        if (isBlocking) {
                            showDialog = true
                        } else {
                            onToggle(null)
                        }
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
            // Icon
            IconTile(
                if (isBlocking) Icons.Default.Shield else Icons.Default.GppBad,
                tint = color,
                size = 56.dp,
                contentDescription =
                    if (isBlocking) {
                        stringResource(
                            R.string.pihole_status_active,
                        )
                    } else {
                        stringResource(R.string.pihole_status_disabled)
                    },
            )

            Spacer(modifier = Modifier.width(14.dp))

            // Text
            Column(modifier = Modifier.weight(1f)) {
                Text(stringResource(R.string.pihole_blocking_title), style = MaterialTheme.typography.titleSmall)
                Text(
                    if (isBlocking) stringResource(R.string.pihole_status_active) else stringResource(R.string.pihole_status_disabled),
                    style = MaterialTheme.typography.bodyMedium,
                )
                Text(
                    if (isBlocking) {
                        stringResource(
                            R.string.pihole_blocking_active_desc,
                        )
                    } else {
                        stringResource(R.string.pihole_blocking_disabled_desc)
                    },
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            Spacer(modifier = Modifier.width(14.dp))

            if (isToggling) {
                CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp, color = color)
            } else {
                StatusBadge(
                    tone = if (isBlocking) StatusTone.Ok else StatusTone.Error,
                    label = if (isBlocking) stringResource(R.string.pihole_blocking_on) else stringResource(R.string.pihole_blocking_off),
                )
            }
        }
    }
}

@Composable
private fun PiholeToolsCard(
    stats: com.homelab.app.data.remote.dto.pihole.PiholeStats,
    onNavigateToDomains: () -> Unit,
    onNavigateToQueryLog: () -> Unit,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(modifier = Modifier.fillMaxWidth()) {
            // Gravity summary
            Row(
                modifier = Modifier.padding(16.dp).fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconTile(
                    Icons.Default.Storage,
                    tint = ServiceType.PIHOLE.primaryColor,
                    size = 44.dp,
                    contentDescription = stringResource(R.string.pihole_gravity_domains),
                )
                Spacer(modifier = Modifier.width(14.dp))
                Column {
                    Text(
                        stringResource(R.string.pihole_gravity_domains),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Text(
                        formatNum(stats.gravity.domains_being_blocked),
                        style = MaterialTheme.typography.titleMedium,
                    )
                }
                Spacer(modifier = Modifier.weight(1f))
                if (stats.gravity.last_update > 0) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Icon(
                            Icons.Default.Schedule,
                            contentDescription = stringResource(R.string.pihole_gravity_domains),
                            modifier = Modifier.size(12.dp),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        val date = Date(stats.gravity.last_update * 1000)
                        val formatter = SimpleDateFormat("dd MMM HH:mm", Locale.getDefault())
                        Text(
                            formatter.format(date),
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            softWrap = false,
                        )
                    }
                }
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            // Domain management row
            Row(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .clickable { onNavigateToDomains() }
                        .padding(16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconTile(
                    Icons.AutoMirrored.Filled.ListAlt,
                    tint = ServiceType.PIHOLE.primaryColor,
                    contentDescription = stringResource(R.string.pihole_domain_management),
                )
                Spacer(modifier = Modifier.width(16.dp))
                Text(
                    stringResource(R.string.pihole_domain_management),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f),
                )
                Icon(
                    Icons.Default.ChevronRight,
                    contentDescription = stringResource(R.string.pihole_domain_management),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            // Query log row
            Row(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .clickable { onNavigateToQueryLog() }
                        .padding(16.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconTile(
                    Icons.AutoMirrored.Filled.ListAlt,
                    tint = StatusBlue,
                    contentDescription = stringResource(R.string.pihole_query_log),
                )
                Spacer(modifier = Modifier.width(16.dp))
                Text(
                    stringResource(R.string.pihole_query_log),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.weight(1f),
                )
                Icon(
                    Icons.Default.ChevronRight,
                    contentDescription = stringResource(R.string.pihole_query_log),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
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
) {
    MetricTile(label = label, value = value, icon = icon, tint = iconBg)
}

@Composable
private fun QueryActivitySection(stats: com.homelab.app.data.remote.dto.pihole.PiholeStats) {
    val maxQuery = maxOf(stats.queries.total, 1)

    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionHeader(stringResource(R.string.pihole_query_activity))
        Surface(
            shape = PanelShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
            border = panelBorder(),
        ) {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                ActivityBar(
                    label = stringResource(R.string.pihole_blocked),
                    value = stats.queries.blocked,
                    max = maxQuery,
                    color = StatusRed,
                )
                ActivityBar(
                    label = stringResource(R.string.pihole_cached),
                    value = stats.queries.cached,
                    max = maxQuery,
                    color = StatusGreen,
                )
                ActivityBar(
                    label = stringResource(R.string.pihole_forwarded),
                    value = stats.queries.forwarded,
                    max = maxQuery,
                    color = StatusBlue,
                )
            }
        }
    }
}

@Composable
private fun ActivityBar(
    label: String,
    value: Int,
    max: Int,
    color: Color,
) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.xs)) {
        Row(modifier = Modifier.fillMaxWidth()) {
            Text(text = label, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
            Text(text = formatNum(value), style = MaterialTheme.typography.labelLarge)
        }
        Meter(value.toFloat() / max.toFloat(), color, height = 6.dp)
    }
}

@Composable
private fun TopListSection(
    title: String,
    items: List<PiholeTopItem>,
    rankColor: Color,
    trailing: @Composable (() -> Unit)? = null,
) {
    val maxCount = (items.maxOfOrNull { it.count } ?: 1).coerceAtLeast(1)
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
        SectionHeader(title, trailing = trailing)
        HomelabPanel {
            PanelRows(items.withIndex().toList()) { (idx, item) ->
                Column(modifier = Modifier.padding(vertical = Spacing.m), verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
                        Text(
                            text = "${idx + 1}",
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.width(20.dp),
                        )
                        Text(
                            text = item.domain,
                            style = MaterialTheme.typography.bodyMedium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                        Text(formatNum(item.count), style = MaterialTheme.typography.labelLarge)
                    }
                    Meter(item.count.toFloat() / maxCount.toFloat(), rankColor, height = 6.dp)
                }
            }
        }
    }
}

@Composable
private fun TopDomainsSection(topDomains: List<PiholeTopItem>) {
    TopListSection(
        title = stringResource(R.string.pihole_top_domains),
        items = topDomains,
        rankColor = StatusGreen,
        trailing = { Tag(stringResource(R.string.pihole_total_suffix).format(formatNum(topDomains.sumOf { it.count }))) },
    )
}

@Composable
private fun TopClientsSection(topClients: List<PiholeTopClient>) {
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
        SectionHeader(stringResource(R.string.pihole_top_clients))
        HomelabPanel {
            PanelRows(topClients) { client ->
                PanelRow(
                    title = client.name.ifEmpty { client.ip },
                    detail = client.ip.takeIf { client.name.isNotEmpty() },
                    leading = { IconTile(Icons.Default.Person, tint = ServiceType.PIHOLE.primaryColor) },
                    trailing = { Text(formatNum(client.count), style = MaterialTheme.typography.labelLarge) },
                )
            }
        }
    }
}

private fun formatNum(n: Int): String = NumberFormat.getInstance(Locale.getDefault()).format(n)
