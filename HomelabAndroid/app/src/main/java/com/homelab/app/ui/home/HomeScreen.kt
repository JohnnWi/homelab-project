package com.homelab.app.ui.home

import android.content.ActivityNotFoundException
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Security
import androidx.compose.material.icons.filled.SwapVert
import androidx.compose.material.icons.filled.Visibility
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import coil3.compose.SubcomposeAsyncImage
import com.homelab.app.R
import com.homelab.app.domain.model.ServiceInstance
import com.homelab.app.ui.common.PlaceholderBar
import com.homelab.app.ui.components.HomelabPanel
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceIcon
import com.homelab.app.ui.components.StatusBadge
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.StatusRail
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.Radius
import com.homelab.app.ui.theme.Spacing
import com.homelab.app.ui.theme.StatusGreen
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.selfhstIcon
import com.homelab.app.util.ServiceType
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.isActive

@OptIn(ExperimentalMaterial3Api::class, kotlinx.coroutines.FlowPreview::class)
@Composable
fun HomeScreen(
    viewModel: HomeViewModel = hiltViewModel(),
    onNavigateToService: (ServiceType, String) -> Unit,
    onNavigateToLogin: (ServiceType, String?) -> Unit,
) {
    val reachability by viewModel.reachability.collectAsStateWithLifecycle()
    val pinging by viewModel.pinging.collectAsStateWithLifecycle()
    val connectedCount by viewModel.connectedCount.collectAsStateWithLifecycle()
    val isTailscaleConnected by viewModel.isTailscaleConnected.collectAsStateWithLifecycle()
    val hiddenServices by viewModel.hiddenServices.collectAsStateWithLifecycle()
    val serviceOrder by viewModel.serviceOrder.collectAsStateWithLifecycle()
    val instancesByType by viewModel.instancesByType.collectAsStateWithLifecycle()
    val preferredInstanceIds by viewModel.preferredInstanceIdByType.collectAsStateWithLifecycle()
    val instanceSummaries by viewModel.instanceSummaries.collectAsStateWithLifecycle()
    val summaryLoadingIds by viewModel.summaryLoadingIds.collectAsStateWithLifecycle()

    var showReorderDialog by rememberSaveable { mutableStateOf(false) }

    val lifecycleOwner = LocalLifecycleOwner.current
    LaunchedEffect(Unit) {
        lifecycleOwner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (isActive) {
                viewModel.refreshHome()
                delay(300_000L)
            }
        }
    }

    LaunchedEffect(Unit) {
        snapshotFlow {
            // Construct refresh key INSIDE snapshotFlow so Compose tracks all dependencies
            serviceOrder
                .map { type ->
                    val id = preferredInstanceIds[type]
                    "${type.name}:$id"
                }.joinToString("|")
        }.distinctUntilChanged()
            .debounce(1500L)
            .drop(1)
            .collect {
                viewModel.fetchSummaryData()
            }
    }

    val visibleTypes = serviceOrder.filter { it.isHomeService && !hiddenServices.contains(it.name) }
    val hasConfiguredPangolin = instancesByType[ServiceType.PANGOLIN].orEmpty().isNotEmpty()
    val hasUnreachableInstance =
        visibleTypes
            .flatMap { instancesByType[it].orEmpty() }
            .any { instance ->
                reachability[instance.id] == false
            }
    val configuredTypes = visibleTypes.filter { instancesByType[it].orEmpty().isNotEmpty() }
    val unconfiguredTypes = visibleTypes.filter { instancesByType[it].orEmpty().isEmpty() }
    val tones =
        configuredTypes.flatMap { instancesByType[it].orEmpty() }.map { instance ->
            toneOf(isInstanceOnline(reachability[instance.id], instanceSummaries[instance.id]))
        }
    val showVpnShortcut =
        (isTailscaleConnected || hasUnreachableInstance) &&
            !(hasConfiguredPangolin && isTailscaleConnected)

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        contentWindowInsets = WindowInsets.systemBars,
    ) { paddingValues ->
        LazyVerticalGrid(
            columns = GridCells.Adaptive(minSize = 150.dp),
            modifier =
                Modifier
                    .fillMaxSize()
                    .padding(paddingValues)
                    .padding(horizontal = Spacing.l),
            horizontalArrangement = Arrangement.spacedBy(Spacing.m),
            verticalArrangement = Arrangement.spacedBy(Spacing.m),
            contentPadding = PaddingValues(bottom = Spacing.xxl, top = Spacing.l),
        ) {
            item(key = "header", span = { GridItemSpan(maxLineSpan) }) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = stringResource(R.string.app_name),
                        style = MaterialTheme.typography.headlineLarge,
                        color = MaterialTheme.colorScheme.onBackground,
                        modifier = Modifier.weight(1f).semantics { heading() },
                    )
                    IconButton(onClick = { showReorderDialog = true }) {
                        Icon(
                            imageVector = Icons.Default.SwapVert,
                            contentDescription = stringResource(R.string.home_reorder_services),
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }

            if (tones.isNotEmpty()) {
                item(key = "overview", span = { GridItemSpan(maxLineSpan) }) {
                    OverviewPanel(tones = tones)
                }
            }

            if (showVpnShortcut) {
                item(span = { GridItemSpan(maxLineSpan) }) {
                    TailscaleCard(isConnected = isTailscaleConnected)
                }
            }

            configuredTypes.forEach { type ->
                items(instancesByType[type].orEmpty(), key = { it.id }, contentType = { "instance" }) { instance ->
                    InstanceCard(
                        type = type,
                        instance = instance,
                        isReachable = reachability[instance.id],
                        isPinging = pinging[instance.id] == true,
                        summary = instanceSummaries[instance.id],
                        isSummaryLoading = instance.id in summaryLoadingIds,
                        onOpen = { onNavigateToService(type, instance.id) },
                        onRefresh = { viewModel.checkReachability(instance.id, force = true) },
                    )
                }
            }

            if (unconfiguredTypes.isNotEmpty()) {
                item(key = "unconfigured", span = { GridItemSpan(maxLineSpan) }) {
                    SectionHeader(title = stringResource(R.string.home_status_unconfigured))
                }
                items(unconfiguredTypes, key = { it.name }, contentType = { "connect" }) { type ->
                    ConnectInstanceCard(type = type, onClick = { onNavigateToLogin(type, null) })
                }
            }

            item(span = { GridItemSpan(maxLineSpan) }) {
                Text(
                    text = stringResource(R.string.home_summary_count).format(connectedCount),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.fillMaxWidth(),
                    textAlign = TextAlign.Center,
                )
            }
        }
    }

    if (showReorderDialog) {
        ServiceOrderDialog(
            serviceOrder = serviceOrder.filter { it.isHomeService },
            hiddenServices = hiddenServices,
            onMoveUp = { type -> viewModel.moveService(type, -1) },
            onMoveDown = { type -> viewModel.moveService(type, 1) },
            onToggleVisibility = { type -> viewModel.toggleServiceVisibility(type) },
            onDismiss = { showReorderDialog = false },
        )
    }
}

/** A failed check always wins over a summary that is still on screen. Null: not known yet. */
private fun isInstanceOnline(
    isReachable: Boolean?,
    summary: HomeViewModel.InstanceSummary?,
): Boolean? =
    when {
        isReachable == false -> false
        summary != null || isReachable == true -> true
        else -> null
    }

private fun toneOf(online: Boolean?): StatusTone =
    when (online) {
        true -> StatusTone.Ok
        false -> StatusTone.Error
        null -> StatusTone.Unknown
    }

@Composable
private fun OverviewPanel(tones: List<StatusTone>) {
    val online = tones.count { it == StatusTone.Ok }
    val offline = tones.count { it == StatusTone.Error }
    val pending = tones.count { it == StatusTone.Unknown }
    val onlineLabel = stringResource(R.string.home_status_online)
    val offlineLabel = "$offline ${stringResource(R.string.home_status_offline)}"
    val pendingLabel = "$pending ${stringResource(R.string.home_verifying)}"

    HomelabPanel(contentSpacing = Spacing.m) {
        Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.fillMaxWidth()) {
            Text(text = "$online", style = MaterialTheme.typography.displaySmall, modifier = Modifier.alignByBaseline())
            Text(
                text = " / ${tones.size}",
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.alignByBaseline(),
            )
            Text(
                text = onlineLabel,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(start = Spacing.s).weight(1f).alignByBaseline(),
            )
        }
        StatusRail(
            tones = tones,
            description =
                listOfNotNull(
                    "$online $onlineLabel",
                    offlineLabel.takeIf { offline > 0 },
                    pendingLabel.takeIf { pending > 0 },
                ).joinToString(", "),
        )
        if (offline > 0 || pending > 0) {
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s)) {
                if (offline > 0) StatusBadge(StatusTone.Error, offlineLabel)
                if (pending > 0) StatusBadge(StatusTone.Unknown, pendingLabel)
            }
        }
    }
}

/** Localised caption lines under the main figure of a card. */
@Composable
private fun summaryCaption(
    type: ServiceType,
    summary: HomeViewModel.InstanceSummary,
): String =
    when (type) {
        ServiceType.UNRAID -> summary.subValue.orEmpty() + "\n" + stringResource(R.string.unraid_running, summary.label)
        ServiceType.HOME_ASSISTANT -> summary.subValue.orEmpty() + "\n" + stringResource(R.string.ha_count, summary.label)
        ServiceType.IMMICH ->
            stringResource(R.string.immich_photos_count, summary.subValue.orEmpty()) + "\n" +
                stringResource(R.string.immich_videos_count, summary.label)
        ServiceType.NAVIDROME -> stringResource(R.string.navidrome_summary, summary.subValue.orEmpty(), summary.label)
        ServiceType.MINIFLUX -> stringResource(R.string.miniflux_summary, summary.subValue.orEmpty(), summary.label)
        ServiceType.CHANGEDETECTION -> stringResource(R.string.changedetection_summary, summary.subValue.orEmpty(), summary.label)
        ServiceType.VIKUNJA ->
            if (summary.subValue == null) {
                stringResource(R.string.vikunja_permissions)
            } else {
                stringResource(R.string.vikunja_summary, summary.subValue, summary.label)
            }
        ServiceType.LINKDING -> stringResource(R.string.linkding_summary, summary.subValue.orEmpty(), summary.label)
        ServiceType.GOTIFY -> stringResource(R.string.gotify_summary, summary.subValue.orEmpty(), summary.label)
        ServiceType.MEALIE -> stringResource(R.string.mealie_summary, summary.label) + summary.subValue?.let { " · $it" }.orEmpty()
        ServiceType.AUDIOBOOKSHELF -> stringResource(R.string.audiobookshelf_summary, summary.subValue.orEmpty(), summary.label)
        ServiceType.JELLYFIN ->
            stringResource(R.string.jellyfin_movies_count, summary.subValue.orEmpty()) + "\n" +
                stringResource(R.string.jellyfin_series_episodes, summary.label)
        // Paperless leaves the label empty when the inbox has no documents.
        ServiceType.PAPERLESS ->
            stringResource(R.string.paperless_documents) +
                if (summary.label.isEmpty()) "" else "\n" + stringResource(R.string.paperless_inbox_count, summary.label)
        else -> summaryLabel(summary)
    }

@Composable
private fun summaryLabel(summary: HomeViewModel.InstanceSummary): String {
    val label = summary.label
    if (label.startsWith("proxmox_partial_inventory:")) {
        return stringResource(R.string.proxmox_partial_inventory, label.removePrefix("proxmox_partial_inventory:"))
    }
    return when (label) {
        "containers" -> stringResource(R.string.portainer_containers)
        "total_queries" -> stringResource(R.string.pihole_total_queries)
        "adguard_total_queries" -> stringResource(R.string.adguard_total_queries)
        "systems_online" -> stringResource(R.string.beszel_systems_online)
        "repos" -> stringResource(R.string.gitea_repos)
        "linux_update_systems_up_to_date" -> stringResource(R.string.linux_update_widget_label)
        "technitium_blocked_queries" -> stringResource(R.string.technitium_blocked_queries)
        "dockhand_running_containers" -> stringResource(R.string.dockhand_running_containers)
        "dockhand_containers" -> stringResource(R.string.dockhand_containers)
        "dockmon_containers" -> stringResource(R.string.dockmon_containers)
        "komodo_containers" -> stringResource(R.string.komodo_containers)
        "maltrail_findings" -> stringResource(R.string.maltrail_findings)
        "uptime_kuma_monitors" -> stringResource(R.string.uptime_kuma_monitors)
        "crafty_running_servers" -> stringResource(R.string.crafty_running_servers)
        "proxy_hosts" -> stringResource(R.string.npm_proxy_hosts)
        "pangolin_sites_clients" -> stringResource(R.string.pangolin_sites_clients)
        "checks" -> stringResource(R.string.healthchecks_checks)
        "jellystat_watch_time" -> stringResource(R.string.jellystat_watch_time)
        "hosts" -> stringResource(R.string.patchmon_hosts)
        "plex_total_items" -> stringResource(R.string.plex_total_items)
        "coded_today" -> stringResource(R.string.wakapi_coded_today)
        "proxmox_inventory_unavailable" -> stringResource(R.string.proxmox_inventory_unavailable)
        "proxmox_guests_running" -> stringResource(R.string.proxmox_guests_running)
        "pterodactyl_running_servers" -> stringResource(R.string.pterodactyl_running_servers)
        "calagopus_running_servers" -> stringResource(R.string.calagopus_running_servers)
        "truenas_healthy_pools" -> stringResource(R.string.truenas_healthy_pools)
        else -> label.lowercase()
    }
}

/** Services whose main value is a name or a version rather than a figure. */
private val textSummaryTypes =
    setOf(
        ServiceType.UNRAID,
        ServiceType.HOME_ASSISTANT,
        ServiceType.IMMICH,
        ServiceType.NAVIDROME,
        ServiceType.MINIFLUX,
        ServiceType.CHANGEDETECTION,
        ServiceType.VIKUNJA,
        ServiceType.LINKDING,
        ServiceType.GOTIFY,
        ServiceType.MEALIE,
        ServiceType.AUDIOBOOKSHELF,
        ServiceType.JELLYFIN,
    )

@Composable
private fun InstanceCard(
    type: ServiceType,
    instance: ServiceInstance,
    isReachable: Boolean?,
    isPinging: Boolean,
    summary: HomeViewModel.InstanceSummary?,
    isSummaryLoading: Boolean,
    onOpen: () -> Unit,
    onRefresh: () -> Unit,
) {
    val online = isInstanceOnline(isReachable, summary)
    val border = if (online == false) StatusTone.Error.color.copy(alpha = 0.45f) else MaterialTheme.colorScheme.outlineVariant

    Surface(
        onClick = onOpen,
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(border),
    ) {
        Column(modifier = Modifier.padding(Spacing.m)) {
            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                ServiceIcon(type = type, size = 40.dp, iconSize = 26.dp)
                Spacer(modifier = Modifier.weight(1f))
                // Healthy is the expected state, so it stays quiet: words are kept for problems.
                when (online) {
                    true ->
                        StatusDot(
                            tone = StatusTone.Ok,
                            label = stringResource(R.string.home_status_online),
                            modifier = Modifier.padding(end = Spacing.xs),
                        )
                    false -> RefreshButton(isPinging = isPinging, onRefresh = onRefresh)
                    null -> {
                        val verifying = stringResource(R.string.home_verifying)
                        CircularProgressIndicator(
                            modifier = Modifier.size(18.dp).semantics { contentDescription = verifying },
                            strokeWidth = 2.dp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }

            Text(
                text = instance.label.ifBlank { type.displayName },
                style = MaterialTheme.typography.titleSmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(top = Spacing.m),
            )

            // Same height in every state: cards do not jump when their data arrives.
            Column(modifier = Modifier.heightIn(min = 60.dp).padding(top = Spacing.xs)) {
                when {
                    online == false ->
                        StatusBadge(
                            tone = StatusTone.Error,
                            label = stringResource(R.string.home_status_offline),
                            modifier = Modifier.padding(top = Spacing.xs),
                        )
                    summary != null -> InstanceSummaryText(type, summary)
                    // Reachable, but the service gave no figure to show.
                    online == true && !isSummaryLoading ->
                        StatusBadge(
                            tone = StatusTone.Ok,
                            label = stringResource(R.string.home_status_online),
                            modifier = Modifier.padding(top = Spacing.xs),
                        )
                    else -> {
                        PlaceholderBar(Modifier.padding(top = Spacing.xs).width(64.dp), height = 20.dp)
                        PlaceholderBar(Modifier.padding(top = Spacing.s).width(96.dp), height = 12.dp)
                    }
                }
            }
        }
    }
}

@Composable
private fun InstanceSummaryText(
    type: ServiceType,
    summary: HomeViewModel.InstanceSummary,
) {
    val isText = type in textSummaryTypes
    Row {
        Text(
            text = summary.value,
            style = if (isText) MaterialTheme.typography.titleMedium else MaterialTheme.typography.headlineSmall,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false).alignByBaseline(),
        )
        if (!isText && type != ServiceType.PAPERLESS && summary.subValue != null) {
            Text(
                text = " ${summary.subValue}",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                modifier = Modifier.alignByBaseline(),
            )
        }
    }
    Text(
        text = summaryCaption(type, summary),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        maxLines = 2,
        overflow = TextOverflow.Ellipsis,
    )
}

@Composable
private fun RefreshButton(
    isPinging: Boolean,
    onRefresh: () -> Unit,
) {
    IconButton(onClick = onRefresh, enabled = !isPinging, modifier = Modifier.height(40.dp)) {
        if (isPinging) {
            CircularProgressIndicator(
                modifier = Modifier.size(18.dp),
                strokeWidth = 2.dp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        } else {
            Icon(
                imageVector = Icons.Default.Refresh,
                contentDescription = stringResource(R.string.refresh),
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun ConnectInstanceCard(
    type: ServiceType,
    onClick: () -> Unit,
) {
    Surface(
        onClick = onClick,
        shape = FieldShape,
        color = Color.Transparent,
        border = panelBorder(),
    ) {
        Row(
            modifier = Modifier.padding(horizontal = Spacing.m, vertical = Spacing.m),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s),
        ) {
            ServiceIcon(type = type, size = 32.dp, iconSize = 20.dp, cornerRadius = Radius.chip)
            Text(
                text = stringResource(R.string.home_connect_service, type.displayName),
                style = MaterialTheme.typography.labelLarge,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Icon(
                imageVector = Icons.Default.Add,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(18.dp),
            )
        }
    }
}

@Composable
fun TailscaleCard(isConnected: Boolean) {
    val context = LocalContext.current

    Surface(
        modifier = Modifier.fillMaxWidth(),
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        shape = PanelShape,
    ) {
        Row(
            modifier = Modifier.padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Surface(
                shape = TileShape,
                color = MaterialTheme.colorScheme.surfaceContainerHigh,
                modifier = Modifier.size(40.dp),
            ) {
                Box(contentAlignment = Alignment.Center) {
                    SubcomposeAsyncImage(
                        model = selfhstIcon("tailscale", isThemeDark()),
                        contentDescription = stringResource(R.string.tailscale_open),
                        modifier = Modifier.size(26.dp),
                        contentScale = ContentScale.Fit,
                        loading = {
                            CircularProgressIndicator(
                                modifier = Modifier.size(14.dp),
                                strokeWidth = 1.8.dp,
                                color = MaterialTheme.colorScheme.primary,
                            )
                        },
                        error = {
                            Icon(
                                Icons.Default.Security,
                                contentDescription = stringResource(R.string.tailscale_open),
                                tint = if (isConnected) StatusGreen else MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(20.dp),
                            )
                        },
                    )
                }
            }

            Column(
                modifier =
                    Modifier
                        .weight(1f)
                        .clickable {
                            val launchIntent =
                                context.packageManager.getLaunchIntentForPackage("com.tailscale.ipn")
                                    ?: context.packageManager.getLaunchIntentForPackage("com.tailscale.ipn.beta")
                            if (launchIntent != null) {
                                context.startActivity(launchIntent.apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) })
                            } else {
                                try {
                                    context.startActivity(Intent(Intent.ACTION_VIEW, "tailscale://app".toUri()))
                                } catch (_: ActivityNotFoundException) {
                                    try {
                                        context.startActivity(Intent(Intent.ACTION_VIEW, "market://details?id=com.tailscale.ipn".toUri()))
                                    } catch (_: ActivityNotFoundException) {
                                        context.startActivity(
                                            Intent(
                                                Intent.ACTION_VIEW,
                                                "https://play.google.com/store/apps/details?id=com.tailscale.ipn".toUri(),
                                            ),
                                        )
                                    }
                                }
                            }
                        },
            ) {
                Text(
                    text = stringResource(R.string.tailscale_open),
                    style = MaterialTheme.typography.titleSmall,
                )
                Text(
                    text = stringResource(R.string.tailscale_tap_to_open),
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            StatusBadge(
                tone = if (isConnected) StatusTone.Ok else StatusTone.Unknown,
                label = stringResource(if (isConnected) R.string.tailscale_connected else R.string.tailscale_not_connected),
            )
        }
    }
}

@Composable
private fun ServiceOrderDialog(
    serviceOrder: List<ServiceType>,
    hiddenServices: Set<String>,
    onMoveUp: (ServiceType) -> Unit,
    onMoveDown: (ServiceType) -> Unit,
    onToggleVisibility: (ServiceType) -> Unit,
    onDismiss: () -> Unit,
) {
    androidx.compose.material3.AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.home_reorder_services)) },
        text = {
            Column(
                modifier =
                    Modifier
                        .fillMaxWidth()
                        .heightIn(max = 420.dp)
                        .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(Spacing.xs),
            ) {
                serviceOrder.forEachIndexed { index, type ->
                    val isHidden = hiddenServices.contains(type.name)
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        ServiceIcon(
                            type = type,
                            size = 32.dp,
                            iconSize = 20.dp,
                            cornerRadius = Radius.chip,
                            modifier = Modifier.alpha(if (isHidden) 0.4f else 1f),
                        )
                        Column(modifier = Modifier.weight(1f).padding(start = Spacing.s)) {
                            Text(
                                text = type.displayName,
                                style = MaterialTheme.typography.titleSmall,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (isHidden) {
                                Text(
                                    text = stringResource(R.string.settings_hidden_badge),
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        }
                        IconButton(onClick = { onToggleVisibility(type) }) {
                            Icon(
                                imageVector = if (isHidden) Icons.Default.VisibilityOff else Icons.Default.Visibility,
                                contentDescription =
                                    stringResource(
                                        if (isHidden) R.string.settings_show_service_generic else R.string.settings_hide_service_generic,
                                    ),
                            )
                        }
                        IconButton(
                            onClick = { onMoveUp(type) },
                            enabled = index > 0,
                        ) {
                            Icon(
                                imageVector = Icons.Default.KeyboardArrowUp,
                                contentDescription = stringResource(R.string.settings_move_up),
                            )
                        }
                        IconButton(
                            onClick = { onMoveDown(type) },
                            enabled = index < serviceOrder.lastIndex,
                        ) {
                            Icon(
                                imageVector = Icons.Default.KeyboardArrowDown,
                                contentDescription = stringResource(R.string.settings_move_down),
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            androidx.compose.material3.TextButton(onClick = onDismiss) {
                Text(stringResource(R.string.close))
            }
        },
    )
}
