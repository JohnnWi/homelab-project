package com.homelab.app.ui.gitea

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.CallMerge
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.hilt.navigation.compose.hiltViewModel
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.homelab.app.R
import com.homelab.app.data.remote.dto.gitea.*
import com.homelab.app.ui.common.ErrorScreen
import com.homelab.app.ui.common.LoadingScreen
import com.homelab.app.ui.common.StateMessage
import com.homelab.app.ui.components.IconTile
import com.homelab.app.ui.components.MetricTile
import com.homelab.app.ui.components.SectionHeader
import com.homelab.app.ui.components.ServiceInstancePicker
import com.homelab.app.ui.components.ServicePage
import com.homelab.app.ui.components.panelBorder
import com.homelab.app.ui.theme.ChipShape
import com.homelab.app.ui.theme.FieldShape
import com.homelab.app.ui.theme.PanelShape
import com.homelab.app.ui.theme.TileShape
import com.homelab.app.ui.theme.color
import com.homelab.app.ui.theme.containerColor
import com.homelab.app.ui.theme.isThemeDark
import com.homelab.app.ui.theme.primaryColor
import com.homelab.app.ui.theme.trackColor
import com.homelab.app.util.ServiceType
import com.homelab.app.util.UiState
import java.time.OffsetDateTime
import java.util.*
import kotlin.math.max

val langColors =
    mapOf(
        "Go" to Color(0xFF00ADD8),
        "JavaScript" to Color(0xFFF7DF1E),
        "TypeScript" to Color(0xFF3178C6),
        "Python" to Color(0xFF3776AB),
        "Rust" to Color(0xFFDEA584),
        "Java" to Color(0xFFB07219),
        "C#" to Color(0xFF178600),
        "C++" to Color(0xFFF34B7D),
        "Ruby" to Color(0xFFCC342D),
        "PHP" to Color(0xFF777BB4),
        "Shell" to Color(0xFF89E051),
        "Dockerfile" to Color(0xFF384D54),
        "HTML" to Color(0xFFE34C26),
        "CSS" to Color(0xFF563D7C),
        "Dart" to Color(0xFF00B4AB),
        "Swift" to Color(0xFFF05138),
        "Kotlin" to Color(0xFFA97BFF),
    )

val HeatmapColors: List<Color>
    @Composable
    get() {
        val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f
        val empty = trackColor(isThemeDark())
        val base = ServiceType.GITEA.primaryColor
        return listOf(
            empty,
            base.copy(alpha = 0.25f),
            base.copy(alpha = 0.45f),
            base.copy(alpha = 0.65f),
            base.copy(alpha = 0.85f),
        )
    }

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GiteaDashboardScreen(
    onNavigateBack: () -> Unit,
    onNavigateToInstance: (String) -> Unit,
    onNavigateToRepo: (owner: String, repo: String) -> Unit,
    viewModel: GiteaViewModel = hiltViewModel(),
) {
    val user by viewModel.user.collectAsStateWithLifecycle()
    val orgs by viewModel.orgs.collectAsStateWithLifecycle()
    val heatmap by viewModel.heatmap.collectAsStateWithLifecycle()
    val totalBranches by viewModel.totalBranches.collectAsStateWithLifecycle()
    val sortOrder by viewModel.sortOrder.collectAsStateWithLifecycle()
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()

    val repos by viewModel.repos.collectAsStateWithLifecycle()
    val instances by viewModel.instances.collectAsStateWithLifecycle()
    val accent = ServiceType.GITEA.primaryColor
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.45f

    val sortedRepos =
        remember(repos, sortOrder) {
            when (sortOrder) {
                RepoSortOrder.RECENT -> repos.sortedByDescending { it.updated_at }
                RepoSortOrder.ALPHA -> repos.sortedWith(compareBy(giteaNameCollator()) { it.name })
            }
        }

    val repoStats =
        remember(repos) {
            Pair(repos.size, repos.sumOf { it.stars_count })
        }

    LaunchedEffect(Unit) {
        viewModel.fetchAll()
    }

    ServicePage(
        ServiceType.GITEA,
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.service_gitea)) },
                navigationIcon = {
                    IconButton(onClick = onNavigateBack) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = stringResource(R.string.back))
                    }
                },
                actions = {
                    val haptic = LocalHapticFeedback.current
                    IconButton(onClick = {
                        haptic.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove)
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

                        user?.let { u ->
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                UserOverviewCard(
                                    user = u,
                                    repos = repoStats.first,
                                    stars = repoStats.second,
                                    branches = totalBranches,
                                )
                            }
                        } ?: run {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                                ) {
                                    MetricTile(
                                        label = stringResource(R.string.gitea_repos),
                                        value = "${repoStats.first}",
                                        icon = Icons.Default.Folder,
                                        tint = ServiceType.GITEA.primaryColor,
                                        modifier = Modifier.weight(1f),
                                    )
                                    MetricTile(
                                        label = stringResource(R.string.gitea_stars),
                                        value = "${repoStats.second}",
                                        icon = Icons.Default.Star,
                                        tint = ServiceType.GITEA.primaryColor,
                                        modifier = Modifier.weight(1f),
                                    )
                                    MetricTile(
                                        label = stringResource(R.string.gitea_branches),
                                        value = "$totalBranches",
                                        icon = Icons.AutoMirrored.Filled.CallMerge,
                                        tint = ServiceType.GITEA.primaryColor,
                                        modifier = Modifier.weight(1f),
                                    )
                                }
                            }
                        }

                        if (heatmap.isNotEmpty()) {
                            item(span = { GridItemSpan(maxLineSpan) }) { HeatmapSection(heatmap = heatmap) }
                        }

                        if (orgs.isNotEmpty()) {
                            item(span = { GridItemSpan(maxLineSpan) }) { OrgsSection(orgs = orgs) }
                        }

                        item(span = { GridItemSpan(maxLineSpan) }) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                SectionHeader(
                                    stringResource(R.string.gitea_repos),
                                    modifier = Modifier.weight(1f),
                                    count = "${repoStats.first}",
                                )
                                Spacer(modifier = Modifier.width(12.dp))
                                val haptic = LocalHapticFeedback.current
                                Surface(
                                    shape = ChipShape,
                                    color = MaterialTheme.colorScheme.surfaceContainer,
                                    border = panelBorder(),
                                    modifier =
                                        Modifier.clickable {
                                            haptic.performHapticFeedback(
                                                androidx.compose.ui.hapticfeedback.HapticFeedbackType.TextHandleMove,
                                            )
                                            viewModel.toggleSortOrder()
                                        },
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Icon(
                                            if (sortOrder == RepoSortOrder.RECENT) Icons.Default.AccessTime else Icons.Default.SortByAlpha,
                                            contentDescription =
                                                if (sortOrder ==
                                                    RepoSortOrder.RECENT
                                                ) {
                                                    stringResource(R.string.gitea_sort_recent)
                                                } else {
                                                    stringResource(R.string.gitea_sort_alpha)
                                                },
                                            modifier = Modifier.size(12.dp),
                                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                        Text(
                                            if (sortOrder ==
                                                RepoSortOrder.RECENT
                                            ) {
                                                stringResource(R.string.gitea_sort_recent)
                                            } else {
                                                stringResource(R.string.gitea_sort_alpha)
                                            },
                                            style = MaterialTheme.typography.labelSmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        )
                                    }
                                }
                            }
                        }

                        if (sortedRepos.isEmpty()) {
                            item(span = { GridItemSpan(maxLineSpan) }) {
                                StateMessage(icon = Icons.Default.Folder, title = stringResource(R.string.gitea_no_repos))
                            }
                        } else {
                            items(
                                items = sortedRepos,
                                key = { it.id },
                                span = { GridItemSpan(maxLineSpan) },
                            ) { repo ->
                                RepoCard(repo = repo, onClick = { onNavigateToRepo(repo.owner.login, repo.name) })
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun UserOverviewCard(
    user: GiteaUser,
    repos: Int,
    stars: Int,
    branches: Int,
) {
    Surface(
        shape = PanelShape,
        color = MaterialTheme.colorScheme.surfaceContainerLow,
        border = panelBorder(),
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                IconTile(
                    Icons.Default.Person,
                    tint = ServiceType.GITEA.primaryColor,
                    size = 44.dp,
                    contentDescription = stringResource(R.string.service_gitea),
                )
                Column {
                    Text(user.full_name.ifEmpty { user.login }, style = MaterialTheme.typography.titleMedium)
                    Text("@${user.login}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                MetricTile(
                    label = stringResource(R.string.gitea_repos),
                    value = "$repos",
                    icon = Icons.Default.Folder,
                    tint = ServiceType.GITEA.primaryColor,
                    modifier = Modifier.weight(1f),
                )
                MetricTile(
                    label = stringResource(R.string.gitea_stars),
                    value = "$stars",
                    icon = Icons.Default.Star,
                    tint = ServiceType.GITEA.primaryColor,
                    modifier = Modifier.weight(1f),
                )
                MetricTile(
                    label = stringResource(R.string.gitea_branches),
                    value = "$branches",
                    icon = Icons.AutoMirrored.Filled.CallMerge,
                    tint = ServiceType.GITEA.primaryColor,
                    modifier = Modifier.weight(1f),
                )
            }
        }
    }
}

@Composable
private fun OrgsSection(orgs: List<GiteaOrg>) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionHeader(stringResource(R.string.gitea_orgs).lowercase().replaceFirstChar { it.uppercase() })
        Row(modifier = Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            orgs.forEach { org ->
                Surface(
                    shape = TileShape,
                    color = MaterialTheme.colorScheme.surfaceContainerLow,
                    border = panelBorder(),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(
                            Icons.Default.CorporateFare,
                            contentDescription = stringResource(R.string.gitea_orgs),
                            tint = ServiceType.GITEA.primaryColor,
                            modifier = Modifier.size(16.dp),
                        )
                        Text(org.username, style = MaterialTheme.typography.titleSmall)
                    }
                }
            }
        }
    }
}

@Composable
private fun RepoCard(
    repo: GiteaRepo,
    onClick: () -> Unit,
) {
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(
        targetValue = if (isPressed) 0.98f else 1f,
        animationSpec = spring(dampingRatio = Spring.DampingRatioNoBouncy, stiffness = Spring.StiffnessLow),
        label = "BouncyScale",
    )
    val haptic = LocalHapticFeedback.current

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
        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            // Header
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    if (repo.isPrivate) Icons.Default.Lock else Icons.Default.LockOpen,
                    contentDescription = stringResource(if (repo.isPrivate) R.string.gitea_private else R.string.gitea_public),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.size(14.dp),
                )
                Spacer(modifier = Modifier.width(6.dp))
                Text(
                    repo.name,
                    style = MaterialTheme.typography.titleMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
                if (repo.fork) {
                    Surface(
                        shape = ChipShape,
                        color = MaterialTheme.colorScheme.surfaceContainer,
                        border = panelBorder(),
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Icon(
                                Icons.AutoMirrored.Filled.CallMerge,
                                contentDescription = stringResource(R.string.gitea_fork),
                                modifier = Modifier.size(10.dp),
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            Text(
                                stringResource(R.string.gitea_fork),
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                    Spacer(modifier = Modifier.width(6.dp))
                }
                Icon(
                    Icons.Default.ChevronRight,
                    contentDescription = stringResource(R.string.home_open),
                    modifier = Modifier.size(14.dp),
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            // Description
            if (repo.description.isNotEmpty()) {
                Text(
                    repo.description,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            // Footer
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                if (repo.language?.isNotEmpty() == true) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Box(
                            Modifier
                                .size(
                                    8.dp,
                                ).background(langColors[repo.language!!] ?: MaterialTheme.colorScheme.onSurfaceVariant, CircleShape),
                        )
                        Text(
                            repo.language!!,
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(
                        Icons.Default.Star,
                        contentDescription = stringResource(R.string.gitea_stars),
                        modifier = Modifier.size(12.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Text(
                        "${repo.stars_count}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Icon(
                        Icons.AutoMirrored.Filled.CallMerge,
                        contentDescription = stringResource(R.string.gitea_forks),
                        modifier = Modifier.size(12.dp),
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Text(
                        "${repo.forks_count}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
                Spacer(modifier = Modifier.weight(1f))
                val context = androidx.compose.ui.platform.LocalContext.current
                Text(
                    formatRelativeDate(repo.updated_at, context),
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

// ----- HEATMAP BUILDER -----

@Composable
private fun HeatmapSection(heatmap: List<GiteaHeatmapItem>) {
    val grid = buildHeatmapGrid(heatmap)

    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        SectionHeader(stringResource(R.string.gitea_contributions))

        Surface(
            shape = PanelShape,
            color = MaterialTheme.colorScheme.surfaceContainerLow,
            border = panelBorder(),
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Row(modifier = Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    grid.forEach { week ->
                        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            week.forEach { level ->
                                Box(Modifier.size(8.dp).background(HeatmapColors[level], CircleShape))
                            }
                        }
                    }
                }

                // Legend
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Spacer(modifier = Modifier.weight(1f))
                    Text(
                        stringResource(R.string.gitea_heatmap_less),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    HeatmapColors.forEach { color ->
                        Box(Modifier.size(8.dp).background(color, CircleShape))
                    }
                    Text(
                        stringResource(R.string.gitea_heatmap_more),
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}

private fun buildHeatmapGrid(heatmap: List<GiteaHeatmapItem>): List<List<Int>> {
    val contributionMap = mutableMapOf<String, Int>()
    val cal = Calendar.getInstance()
    heatmap.forEach { item ->
        cal.timeInMillis = item.timestamp * 1000L
        val key = "${cal.get(Calendar.YEAR)}-${cal.get(Calendar.MONTH)}-${cal.get(Calendar.DAY_OF_MONTH)}"
        contributionMap[key] = (contributionMap[key] ?: 0) + item.contributions
    }

    val maxContrib = max(1, contributionMap.values.maxOrNull() ?: 1)

    val today = Calendar.getInstance()
    val dayOfWeek = today.get(Calendar.DAY_OF_WEEK) - 1 // 0=Sunday
    val weeksToShow = 20
    val totalDays = weeksToShow * 7 + dayOfWeek + 1

    val startDate = today.clone() as Calendar
    startDate.add(Calendar.DAY_OF_YEAR, -(totalDays - 1))

    val weeks = mutableListOf<List<Int>>()
    var currentWeek = mutableListOf<Int>()

    for (i in 0 until totalDays) {
        val d = startDate.clone() as Calendar
        d.add(Calendar.DAY_OF_YEAR, i)
        val key = "${d.get(Calendar.YEAR)}-${d.get(Calendar.MONTH)}-${d.get(Calendar.DAY_OF_MONTH)}"
        val count = contributionMap[key] ?: 0

        val level =
            when {
                count == 0 -> 0
                count == 1 -> 1
                count in 2..3 -> 2
                count in 4..6 -> 3
                else -> 4
            }

        currentWeek.add(level)
        if (currentWeek.size == 7) {
            weeks.add(currentWeek.toList())
            currentWeek.clear()
        }
    }
    if (currentWeek.isNotEmpty()) {
        weeks.add(currentWeek.toList())
    }
    return weeks
}

internal fun formatRelativeDate(
    dateString: String?,
    context: android.content.Context,
): String {
    val safeDate = dateString ?: return ""
    val instant =
        try {
            OffsetDateTime.parse(safeDate).toInstant()
        } catch (_: java.time.format.DateTimeParseException) {
            return safeDate
        }
    val hours = (System.currentTimeMillis() - instant.toEpochMilli()).coerceAtLeast(0) / 3_600_000
    val days = hours / 24
    return when {
        hours == 0L -> context.getString(R.string.gitea_date_today)
        days == 0L -> context.getString(R.string.gitea_date_hours_ago, hours)
        days < 30 -> context.getString(R.string.gitea_date_days_ago, days)
        else -> context.getString(R.string.gitea_date_months_ago, days / 30)
    }
}

internal fun giteaNameCollator() =
    java.text.Collator.getInstance().apply {
        strength = java.text.Collator.SECONDARY
    }
