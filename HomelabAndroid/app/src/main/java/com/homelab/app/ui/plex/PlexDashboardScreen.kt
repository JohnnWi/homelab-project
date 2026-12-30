package com.homelab.app.ui.plex

import androidx.compose.animation.animateContentSize
import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.LocalMovies
import androidx.compose.material.icons.filled.MusicNote
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.People
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.Tv
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.plex.PlexDashboardData
import com.homelab.app.data.remote.dto.plex.PlexHistoryItem
import com.homelab.app.data.remote.dto.plex.PlexLibrary
import com.homelab.app.data.remote.dto.plex.PlexRecentItem
import com.homelab.app.data.remote.dto.plex.PlexSession
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.Meter
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceIcon
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.StatusDot
import com.homelab.app.ui.components.Tag
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.StatusBlue
import com.homelab.app.ui.theme.StatusOrange
import com.homelab.app.ui.theme.StatusPurple
import com.homelab.app.ui.theme.StatusTone
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState

@Composable
@OptIn(ExperimentalMaterial3Api::class)
fun PlexDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    viewModel: PlexViewModel = hiltViewModel(),
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val isRefreshing by viewModel.isRefreshing.collectAsStateWithLifecycle()

    val accent = ServiceType.PLEX.primaryColor

    ServicePage(
        ServiceType.PLEX,
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        text = stringResource(R.string.service_plex),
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
                    IconButton(onClick = { viewModel.fetchDashboard(forceLoading = false) }) {
                        Icon(Icons.Default.Refresh, contentDescription = stringResource(R.string.refresh))
                    }
                },
                colors =
                    TopAppBarDefaults.topAppBarColors(
                        containerColor = Color.Transparent,
                        titleContentColor = MaterialTheme.colorScheme.onBackground,
                        navigationIconContentColor = MaterialTheme.colorScheme.onBackground,
                        actionIconContentColor = MaterialTheme.colorScheme.onBackground,
                    ),
            )
        },
    ) { paddingValues ->
        Box(
            modifier = Modifier.fillMaxSize(),
        ) {
            when (val state = uiState) {
                is UiState.Loading, UiState.Idle -> {
                    LoadingScreen(Modifier.padding(paddingValues))
                }

                is UiState.Error -> {
                    ErrorScreen(
                        message = state.message,
                        onRetry = { state.retryAction?.invoke() ?: viewModel.fetchDashboard(forceLoading = true) },
                        modifier = Modifier.padding(paddingValues),
                    )
                }

                is UiState.Offline -> {
                    ErrorScreen(
                        message = "",
                        onRetry = { viewModel.fetchDashboard(forceLoading = true) },
                        isOffline = true,
                        modifier = Modifier.padding(paddingValues),
                    )
                }

                is UiState.Success -> {
                    val data = state.data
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
                                    label = stringResource(R.string.service_instance_label),
                                )
                            }
                        }

                        item {
                            PlexHeroCard(
                                data = data,
                                isRefreshing = isRefreshing,
                                accent = accent,
                            )
                        }

                        item {
                            StatsGrid(data = data)
                        }

                        if (data.libraries.isNotEmpty()) {
                            item {
                                LibrariesSection(
                                    libraries = data.libraries,
                                    accent = accent,
                                )
                            }
                        }

                        if (data.activeSessions.isNotEmpty()) {
                            item {
                                ActiveSessionsSection(
                                    sessions = data.activeSessions,
                                    accent = accent,
                                )
                            }
                        }

                        if (data.recentlyAdded.isNotEmpty()) {
                            item {
                                RecentlyAddedSection(data.recentlyAdded)
                            }
                        }

                        if (data.watchHistory.isNotEmpty()) {
                            item {
                                WatchHistorySection(data.watchHistory)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PlexHeroCard(
    data: PlexDashboardData,
    isRefreshing: Boolean,
    accent: Color,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier =
                Modifier
                    .animateContentSize()
                    .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                ServiceIcon(
                    type = ServiceType.PLEX,
                    size = 52.dp,
                    iconSize = 34.dp,
                    cornerRadius = 14.dp,
                )

                Spacer(modifier = Modifier.width(12.dp))

                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = stringResource(R.string.service_plex),
                        style = MaterialTheme.typography.titleLarge,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = stringResource(R.string.plex_overview_subtitle),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                if (data.activeSessions.isNotEmpty()) {
                    Tag("${data.activeSessions.size} ${stringResource(R.string.plex_active_sessions)}", color = accent)
                }
            }

            Surface(
                color = MaterialTheme.colorScheme.surfaceContainer,
                shape = TileShape,
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 10.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Icon(
                            imageVector = Icons.Default.Storage,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(14.dp),
                        )
                        Text(
                            text = data.serverInfo.name,
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurface,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(
                            text = data.serverInfo.platform,
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Text(
                            text = "·",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Text(
                            text = "v" + data.serverInfo.version,
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
            }

            if (isRefreshing) {
                LinearProgressIndicator(color = accent, modifier = Modifier.fillMaxWidth())
            }
        }
    }
}

@Composable
private fun StatsGrid(data: PlexDashboardData) {
    val formatter = java.text.NumberFormat.getInstance()
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionHeader(title = stringResource(R.string.plex_total_items), count = formatter.format(data.stats.totalItems))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            MetricTile(
                label = stringResource(R.string.plex_movies),
                value = formatter.format(data.stats.totalMovies),
                icon = Icons.Default.LocalMovies,
                tint = colorForLibType("movie"),
                modifier = Modifier.weight(1f),
            )
            MetricTile(
                label = stringResource(R.string.plex_shows),
                value = formatter.format(data.stats.totalShows),
                icon = Icons.Default.Tv,
                tint = colorForLibType("show"),
                modifier = Modifier.weight(1f),
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            MetricTile(
                label = stringResource(R.string.plex_episodes),
                value = formatter.format(data.stats.totalEpisodes),
                icon = Icons.Default.Tv,
                tint = colorForLibType("episode"),
                modifier = Modifier.weight(1f),
            )
            MetricTile(
                label = stringResource(R.string.plex_music),
                value = formatter.format(data.stats.totalMusic),
                icon = Icons.Default.MusicNote,
                tint = colorForLibType("track"),
                modifier = Modifier.weight(1f),
            )
        }
    }
}

/** Media types are categories: the colour groups them and never carries a status. */
@Composable
private fun colorForLibType(type: String): Color =
    when (type) {
        "movie" -> ServiceType.PLEX.primaryColor
        "show", "episode" -> StatusBlue
        "artist", "album", "track" -> StatusPurple
        else -> MaterialTheme.colorScheme.onSurfaceVariant
    }

@Composable
private fun LibrariesSection(
    libraries: List<PlexLibrary>,
    accent: Color,
) {
    val total = (libraries.sumOf { it.itemCount }).coerceAtLeast(1)

    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Default.Storage,
                    contentDescription = null,
                    tint = ServiceType.PLEX.primaryColor,
                    modifier = Modifier.size(20.dp),
                )
                Spacer(modifier = Modifier.width(8.dp))
                Text(
                    text = stringResource(R.string.plex_libraries),
                    style = MaterialTheme.typography.titleMedium,
                )
                Spacer(modifier = Modifier.weight(1f))
                Tag("${libraries.size}")
            }

            libraries.forEach { lib ->
                val ratio = lib.itemCount.toDouble() / total.toDouble()
                val tint = colorForLibType(lib.type)
                Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        val icon =
                            when (lib.type) {
                                "movie" -> Icons.Default.LocalMovies
                                "show", "episode" -> Icons.Default.Tv
                                "artist", "album", "track" -> Icons.Default.MusicNote
                                else -> Icons.Default.Storage
                            }
                        Icon(
                            icon,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(14.dp),
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            text = lib.title,
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurface,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        Spacer(modifier = Modifier.weight(1f))
                        Column(horizontalAlignment = Alignment.End) {
                            Text(
                                text =
                                    java.text.NumberFormat
                                        .getInstance()
                                        .format(lib.itemCount),
                                style = MaterialTheme.typography.labelMedium,
                            )
                            if (lib.type == "show" && lib.episodeCount > 0) {
                                Text(
                                    text = "${java.text.NumberFormat.getInstance().format(lib.episodeCount)} ep.",
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }
                    }

                    Meter(ratio.toFloat(), tint)
                }
            }
        }
    }
}

@Composable
private fun ActiveSessionsSection(
    sessions: List<PlexSession>,
    accent: Color,
) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    Icons.Default.PlayArrow,
                    contentDescription = null,
                    tint = ServiceType.PLEX.primaryColor,
                    modifier = Modifier.size(20.dp),
                )
                Spacer(modifier = Modifier.width(8.dp))
                Text(
                    text = stringResource(R.string.plex_active_sessions),
                    style = MaterialTheme.typography.titleMedium,
                )
                Spacer(modifier = Modifier.weight(1f))
                Tag("${sessions.size}")
            }

            sessions.forEach { session ->
                val isPlaying = session.playerState == "playing"

                Surface(
                    shape = TileShape,
                    color = MaterialTheme.colorScheme.surfaceContainer,
                    border = panelBorder(),
                ) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            IconTile(
                                if (isPlaying) Icons.Default.PlayArrow else Icons.Default.Pause,
                                tint = if (isPlaying) accent else MaterialTheme.colorScheme.onSurfaceVariant,
                                size = 32.dp,
                            )
                            Spacer(modifier = Modifier.width(10.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = session.displayTitle,
                                    style = MaterialTheme.typography.labelMedium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                if (session.displaySubtitle.isNotEmpty()) {
                                    Text(
                                        text = session.displaySubtitle,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        style = MaterialTheme.typography.bodySmall,
                                    )
                                }
                            }
                            Spacer(modifier = Modifier.width(8.dp))
                            Column(horizontalAlignment = Alignment.End) {
                                Text(
                                    text = session.username,
                                    style = MaterialTheme.typography.labelSmall,
                                    maxLines = 1,
                                )
                                Text(
                                    text = session.playerPlatform.replaceFirstChar { it.uppercase() },
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 1,
                                    style = MaterialTheme.typography.bodySmall,
                                )
                            }
                        }

                        Meter(session.progressRatio.toFloat(), accent, height = 6.dp)

                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            if (session.resolutionLabel.isNotEmpty()) {
                                Tag(session.resolutionLabel)
                            }
                            if (session.isTranscoding) {
                                Tag("Transcode", color = StatusOrange)
                            } else {
                                Tag("Direct")
                            }
                            if (session.bandwidth > 0) {
                                val mbps = String.format(java.util.Locale.US, "%.1f Mbps", session.bandwidthMbps)
                                Tag(mbps)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun PlexListCard(
    title: String,
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    count: Int,
    content: @Composable () -> Unit,
) {
    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
    ) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(icon, contentDescription = null, tint = ServiceType.PLEX.primaryColor, modifier = Modifier.size(20.dp))
                Spacer(modifier = Modifier.width(8.dp))
                Text(
                    text = title,
                    style = MaterialTheme.typography.titleMedium,
                )
                Spacer(modifier = Modifier.weight(1f))
                Tag("$count")
            }
            content()
        }
    }
}

@Composable
private fun WatchHistorySection(items: List<PlexHistoryItem>) {
    PlexListCard(
        title = stringResource(R.string.plex_watch_history),
        icon = Icons.Default.History,
        count = items.size,
    ) {
        items.take(10).forEach { item ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.size(8.dp).background(colorForLibType(item.type), CircleShape))
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = item.displayTitle,
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (item.displayTitle != item.title) {
                        Text(
                            text = item.title,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
                if (item.viewedAt > 0) {
                    Text(
                        text =
                            android.text.format.DateUtils
                                .getRelativeTimeSpanString(item.viewedAt)
                                .toString(),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        style = MaterialTheme.typography.bodySmall,
                    )
                }
            }
        }
    }
}

@Composable
private fun RecentlyAddedSection(items: List<PlexRecentItem>) {
    PlexListCard(
        title = stringResource(R.string.plex_recently_added),
        icon = Icons.Default.Storage,
        count = items.size,
    ) {
        items.filter { it.displayTitle.isNotBlank() }.take(10).forEach { item ->
            val tint = colorForLibType(item.type)
            val icon =
                when (item.type) {
                    "movie" -> Icons.Default.LocalMovies
                    "show", "episode" -> Icons.Default.Tv
                    "artist", "album", "track" -> Icons.Default.MusicNote
                    else -> Icons.Default.Storage
                }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                IconTile(icon, tint = tint, size = 26.dp)
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = item.displayTitle,
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (item.year != null) {
                        Text(
                            text = "${item.year}",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall,
                        )
                    }
                }
                val dateStr =
                    if (item.addedAt > 0) {
                        android.text.format.DateUtils
                            .getRelativeTimeSpanString(item.addedAt)
                            .toString()
                    } else {
                        ""
                    }
                Text(
                    text = dateStr,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                )
            }
        }
    }
}
