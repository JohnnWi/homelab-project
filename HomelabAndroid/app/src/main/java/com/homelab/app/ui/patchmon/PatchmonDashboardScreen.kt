package com.homelab.app.ui.patchmon

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Dns
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Security
import androidx.compose.material.icons.filled.Update
import androidx.compose.material.icons.filled.Widgets
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.patchmon.PatchmonHost
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.ServiceIcon
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.StatusMark
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.time.Duration
import java.time.OffsetDateTime

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PatchmonDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    onNavigateToHostDetail: (String) -> Unit,
    viewModel: PatchmonViewModel = hiltViewModel(),
) {
    val hostsState by viewModel.hostsState.collectAsStateWithLifecycle()
    val selectedGroup by viewModel.selectedGroup.collectAsStateWithLifecycle()
    val groups by viewModel.availableGroups.collectAsStateWithLifecycle()
    val summary by viewModel.dashboardSummary.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()

    val patchmonColor = ServiceType.PATCHMON.primaryColor

    ServicePage(
        ServiceType.PATCHMON,
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_patchmon),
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
                    IconButton(onClick = { viewModel.fetchHosts(forceLoading = false) }) {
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
        Box(
            modifier =
                Modifier
                    .fillMaxSize(),
        ) {
            when (val state = hostsState) {
                is UiState.Loading -> {
                    LoadingScreen(Modifier.padding(paddingValues))
                }

                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        modifier = Modifier.padding(paddingValues),
                        onRetry = { state.retryAction?.invoke() ?: viewModel.fetchHosts(forceLoading = true) },
                    )
                }

                is UiState.Success -> {
                    val hosts = state.data

                    LazyColumn(
                        modifier =
                            Modifier
                                .fillMaxSize()
                                .padding(paddingValues),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        item {
                            ServiceInstancePicker(
                                instances = instances,
                                selectedInstanceId = viewModel.instanceId,
                                onInstanceSelected = { instance ->
                                    viewModel.setPreferredInstance(instance.id)
                                    onNavigateToInstance(instance.id)
                                },
                                label = stringResource(R.string.patchmon_instance_label),
                            )
                        }

                        item {
                            PatchmonOverviewCard(
                                title = stringResource(R.string.patchmon_dashboard_title),
                                summary = summary,
                                accent = patchmonColor,
                                isRefreshing = isRefreshing,
                            )
                        }

                        if (groups.isNotEmpty()) {
                            item {
                                GroupFilterRow(
                                    groups = groups,
                                    selectedGroup = selectedGroup,
                                    accent = patchmonColor,
                                    onSelectGroup = viewModel::selectGroup,
                                )
                            }
                        }

                        if (hosts.isEmpty()) {
                            item { EmptyHostCard() }
                        } else {
                            itemsIndexed(hosts, key = { _, host -> host.id }) { index, host ->
                                PatchmonHostCard(
                                    host = host,
                                    accent = patchmonColor,
                                    index = index,
                                    onClick = { onNavigateToHostDetail(host.id) },
                                )
                            }
                        }
                    }
                }

                else -> Unit
            }
        }
    }
}

@Composable
private fun PatchmonOverviewCard(
    title: String,
    summary: PatchmonViewModel.DashboardSummary,
    accent: Color,
    isRefreshing: Boolean,
) {
    val offlineHosts = (summary.totalHosts - summary.activeHosts).coerceAtLeast(0)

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
            Row(
                verticalAlignment = Alignment.CenterVertically,
            ) {
                ServiceIcon(
                    type = ServiceType.PATCHMON,
                    size = 50.dp,
                    iconSize = 30.dp,
                    cornerRadius = 14.dp,
                )

                Spacer(modifier = Modifier.width(14.dp))

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Text(
                        text = title,
                        style = MaterialTheme.typography.titleMedium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = summary.totalHosts.toString(),
                        style = MaterialTheme.typography.headlineLarge,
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

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                SummaryLine(
                    text = "${summary.activeHosts} ${stringResource(R.string.patchmon_hosts_active)}",
                    tone = StatusTone.Ok,
                )
                SummaryLine(
                    text = "$offlineHosts ${stringResource(R.string.home_status_offline)}",
                    tone = StatusTone.Unknown,
                )
                SummaryLine(
                    text = "${summary.rebootRequired} ${stringResource(R.string.patchmon_reboot_required)}",
                    tone = if (summary.rebootRequired > 0) StatusTone.Warning else StatusTone.Unknown,
                )
            }
        }
    }
}

@Composable
private fun SummaryLine(
    text: String,
    tone: StatusTone,
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        StatusDot(tone)
        Text(
            text = text,
            style = MaterialTheme.typography.bodyMedium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
    }
}

@Composable
private fun GroupFilterRow(
    groups: List<String>,
    selectedGroup: String?,
    accent: Color,
    onSelectGroup: (String?) -> Unit,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier.padding(12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                IconTile(Icons.Default.Dns, tint = accent)
                Text(
                    text = stringResource(R.string.patchmon_host_groups),
                    style = MaterialTheme.typography.labelLarge,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                item("all") {
                    FilterChip(
                        selected = selectedGroup == null,
                        onClick = { onSelectGroup(null) },
                        label = {
                            Text(
                                stringResource(R.string.patchmon_group_all),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        },
                    )
                }
                items(groups, key = { it }) { group ->
                    FilterChip(
                        selected = selectedGroup == group,
                        onClick = { onSelectGroup(group) },
                        label = {
                            Text(
                                text = group,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                softWrap = false,
                            )
                        },
                    )
                }
            }
        }
    }
}

@Composable
private fun EmptyHostCard() {
    StateMessage(icon = Icons.Default.Dns, title = stringResource(R.string.patchmon_no_hosts))
}

@Composable
private fun PatchmonHostCard(
    host: PatchmonHost,
    accent: Color,
    index: Int,
    onClick: () -> Unit,
) {
    val interactionSource = remember { MutableInteractionSource() }
    val pressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (pressed) 0.985f else 1f,
        animationSpec =
            spring(
                dampingRatio = Spring.DampingRatioNoBouncy,
                stiffness = Spring.StiffnessMediumLow,
            ),
        label = "patchmon_host_scale",
    )
    val animDelay = (index.coerceAtMost(8) * 14)
    val isActive = host.status.equals("active", ignoreCase = true)

    AnimatedVisibility(
        visible = true,
        enter =
            androidx.compose.animation.fadeIn(
                animationSpec =
                    androidx.compose.animation.core
                        .tween(durationMillis = 240, delayMillis = animDelay),
            ),
    ) {
        Surface(
            shape = PanelShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
            border = panelBorder(),
            modifier =
                Modifier
                    .fillMaxWidth()
                    .scale(scale)
                    .clip(FieldShape)
                    .clickable(
                        interactionSource = interactionSource,
                        indication = null,
                        onClick = onClick,
                    ),
        ) {
            Column(
                modifier = Modifier.padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IconTile(Icons.Default.Widgets, tint = accent, size = 48.dp)

                    Spacer(modifier = Modifier.width(12.dp))

                    Column(
                        modifier = Modifier.weight(1f),
                        verticalArrangement = Arrangement.spacedBy(3.dp),
                    ) {
                        Text(
                            text = host.friendlyName.ifBlank { host.hostname.ifBlank { host.id } },
                            style = MaterialTheme.typography.titleMedium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Text(
                            text = hostSummary(host),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }

                    StatusMark(if (isActive) StatusTone.Ok else StatusTone.Unknown, hostStatusLabel(host.status))
                    Icon(
                        imageVector = Icons.AutoMirrored.Filled.ArrowForward,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(start = 8.dp).size(18.dp),
                    )
                }

                HorizontalDivider(
                    color = MaterialTheme.colorScheme.outlineVariant,
                )

                HostMetricBar(
                    icon = Icons.Default.Security,
                    iconColor = StatusTone.Error.color,
                    label = stringResource(R.string.patchmon_security_updates),
                    valueText = host.securityUpdatesCount.toString(),
                    progress = (host.securityUpdatesCount.toFloat() / host.totalPackages.coerceAtLeast(1).toFloat()).coerceIn(0f, 1f),
                    barColor = StatusTone.Error.color,
                )

                HostMetricBar(
                    icon = Icons.Default.Update,
                    iconColor = StatusTone.Warning.color,
                    label = stringResource(R.string.patchmon_packages_outdated),
                    valueText = host.updatesCount.toString(),
                    progress = (host.updatesCount.toFloat() / host.totalPackages.coerceAtLeast(1).toFloat()).coerceIn(0f, 1f),
                    barColor = StatusTone.Warning.color,
                )

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "${host.totalPackages} ${stringResource(R.string.patchmon_packages_total)}",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )

                    if (host.needsReboot) {
                        StatusBadge(StatusTone.Warning, stringResource(R.string.patchmon_reboot_badge))
                    }
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = stringResource(R.string.patchmon_open_details),
                        style = MaterialTheme.typography.labelLarge,
                        color = accent,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    val lastUpdate = formatRelativeTime(host.lastUpdate)
                    if (lastUpdate.isNotBlank()) {
                        Spacer(modifier = Modifier.width(12.dp))
                        Text(
                            text = lastUpdate,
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
}

@Composable
private fun HostMetricBar(
    icon: ImageVector,
    iconColor: Color,
    label: String,
    valueText: String,
    progress: Float,
    barColor: Color,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconTile(icon, tint = iconColor, size = 24.dp)
            Spacer(modifier = Modifier.width(8.dp))
            Text(
                text = label,
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = valueText,
                style = MaterialTheme.typography.labelLarge,
            )
        }

        Meter(progress, barColor, height = 6.dp)
    }
}

private fun hostSummary(host: PatchmonHost): String {
    val os = listOf(host.osType, host.osVersion).filter { it.isNotBlank() }.joinToString(" ")
    return listOf(host.ip, os).filter { it.isNotBlank() }.joinToString(" • ")
}

@Composable
private fun hostStatusLabel(raw: String): String {
    val cleaned = raw.trim()
    return when (cleaned.lowercase()) {
        "active" -> stringResource(R.string.patchmon_hosts_active)
        else -> cleaned.ifBlank { stringResource(R.string.not_available) }
    }
}

@Composable
private fun formatRelativeTime(lastUpdate: String?): String {
    val raw = lastUpdate?.trim().orEmpty()
    if (raw.isEmpty()) return ""

    val deltaSeconds =
        runCatching {
            val updated = OffsetDateTime.parse(raw)
            Duration.between(updated, OffsetDateTime.now()).seconds.coerceAtLeast(0)
        }.getOrNull()

    return if (deltaSeconds == null) {
        stringResource(R.string.patchmon_updated_raw, raw)
    } else {
        when {
            deltaSeconds < 60 -> stringResource(R.string.patchmon_updated_now)
            deltaSeconds < 3600 -> stringResource(R.string.patchmon_updated_minutes_ago, deltaSeconds / 60)
            deltaSeconds < 86400 -> stringResource(R.string.patchmon_updated_hours_ago, deltaSeconds / 3600)
            else -> stringResource(R.string.patchmon_updated_days_ago, deltaSeconds / 86400)
        }
    }
}
